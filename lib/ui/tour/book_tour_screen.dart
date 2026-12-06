import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/crew/crew_controller.dart';
import '../../data/crew/tour_invites_controller.dart';
import '../../data/providers.dart';
import '../../data/settings/app_settings.dart';
import '../../logic/genre_tour_builder.dart';
import '../../logic/show_math.dart';
import '../../logic/spoken.dart';
import '../../logic/sport_format.dart';
import '../../logic/tour_builder.dart';
import '../../logic/tour_format.dart';
import '../../models/crew.dart';
import '../../models/enums.dart';
import '../../models/sport.dart';
import '../../models/tour.dart';
import '../../theme/app_theme.dart';
import '../crew/tour_invite_picker.dart';
import '../widgets/sport_glyph.dart';
import '../widgets/stage_widgets.dart';
import 'tour_widgets.dart';

/// "Book The Tour": pick a Genre, then that Genre's questions (9 for a
/// run), then a preview to confirm.
///
/// With [featuring], the race (Genre, event and date) comes from a Crew
/// friend's Tour, so the two Tours are co-headlined.
class BookTourScreen extends ConsumerStatefulWidget {
  const BookTourScreen({super.key, this.featuring});

  final TourFeaturing? featuring;

  @override
  ConsumerState<BookTourScreen> createState() => _BookTourScreenState();
}

/// Recent race distances offered as chips.
const _raceDistances = [
  ('5K', 3.10686),
  ('10K', 6.21371),
  ('Half', 13.1094),
  ('Marathon', 26.2188),
];

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// The quiz's steps. Which ones a Genre asks comes from [_steps].
enum _Q {
  genre,
  event,
  date,
  goal,
  weekly,
  longest,
  pace,
  days,
  headliner,
  venue,
}

class _BookTourScreenState extends ConsumerState<BookTourScreen> {
  int _step = 0;

  /// The Tour type. Run is the default and keeps the quiz it always had.
  TourSport _sport = TourSport.run;

  /// Opening Night for other Genres.
  TourEvent? _event;
  final _hikeMiles = TextEditingController();
  final _hikeClimb = TextEditingController();
  final _swimTest = TextEditingController();
  final _rideMph = TextEditingController();
  final _rowTime = TextEditingController();

  /// Row: the time is a 2K time (true) or a usual split per 500 m.
  bool _rowIs2k = true;

  /// The steps this Genre asks, in order. The Genre step is first and has
  /// no question number.
  List<_Q> get _steps {
    final s = _sport;
    if (s.isRun) {
      return const [
        _Q.genre,
        _Q.event,
        _Q.date,
        _Q.goal,
        _Q.weekly,
        _Q.longest,
        _Q.pace,
        _Q.days,
        _Q.headliner,
        _Q.venue,
      ];
    }
    final hasVenue = s.isTriathlon || (s.sport!.hasStudio && s.sport!.hasLive);
    return [
      _Q.genre,
      if (!s.isResidency) _Q.event,
      _Q.date,
      _Q.weekly,
      _Q.longest,
      if (!s.isResidency) _Q.pace,
      _Q.days,
      _Q.headliner,
      if (hasVenue) _Q.venue,
    ];
  }

  _Q get _q => _steps[_step.clamp(0, _steps.length - 1)];
  int get _questions => _steps.length;
  bool _saving = false;

  /// Booking from a friend's page skips the race questions until the runner
  /// taps "Change race".
  bool _changingRace = false;

  /// Opening Night's distance.
  RaceDistance? _distance;
  DateTime? _raceDate;
  bool _suggested = false;
  TourGoal? _goal;
  final _goalTime = TextEditingController();
  final _weekly = TextEditingController();
  final _longest = TextEditingController();
  double? _raceDistance;
  bool _noRace = false;
  final _raceTime = TextEditingController();
  final _easyPace = TextEditingController();
  int _days = 4;
  int _headlinerDay = DateTime.sunday;
  VenuePreference? _venue;

  /// Crew mates ticked under "Bring your Crew", invited once it's booked.
  final _invite = <String>{};

  @override
  void initState() {
    super.initState();
    final defaults = ref.read(tourQuizDefaultsProvider);
    _headlinerDay = defaults.headlinerWeekday;
    _venue = defaults.venue;
    final f = widget.featuring;
    if (f != null) {
      _sport = f.sport;
      _event = f.event;
      _distance = f.raceDistance;
      _raceDate = f.raceDate;
      _step = _firstStep;
    }
    for (final c in _controllers) {
      c.addListener(() => setState(() {}));
    }
  }

  List<TextEditingController> get _controllers => [
    _goalTime,
    _weekly,
    _longest,
    _raceTime,
    _easyPace,
    _hikeMiles,
    _hikeClimb,
    _swimTest,
    _rideMph,
    _rowTime,
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  /// The friend's race is already filled in, so the quiz starts at the goal
  /// (or the first fitness question).
  bool get _skipRace => widget.featuring != null && !_changingRace;
  int get _firstStep => _skipRace ? _steps.indexOf(_Q.date) + 1 : 0;

  /// The Genre step isn't a numbered question.
  int get _numberFrom => _firstStep == 0 ? 1 : _firstStep;
  int get _questionCount => _questions - _numberFrom;

  void _changeRace() {
    FocusScope.of(context).unfocus();
    setState(() {
      _changingRace = true;
      _step = _sport.isResidency ? _steps.indexOf(_Q.date) : 1;
    });
  }

  bool get _shortRace =>
      _distance == RaceDistance.fiveK || _distance == RaceDistance.tenK;

  /// "3:45" means 3 h 45 min for a half or marathon goal; "24:30" means
  /// 24 min 30 s for a 5K or 10K.
  int? _goalTimeOf(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    final parts = t.split(':');
    if (parts.length == 2 && !_shortRace) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h == null || m == null || m >= 60) return null;
      return h * 3600 + m * 60;
    }
    return parseDuration(t);
  }

  /// Sensible finish times for each distance, in seconds.
  (int, int) get _goalRange => switch (_distance) {
    RaceDistance.fiveK => (12 * 60, 90 * 60),
    RaceDistance.tenK => (25 * 60, 150 * 60),
    RaceDistance.half => (60 * 60, 270 * 60),
    _ => (2 * 3600, 8 * 3600),
  };

  String get _goalRangeText => switch (_distance) {
    RaceDistance.fiveK => 'Use mm:ss, between 12:00 and 1:30:00',
    RaceDistance.tenK => 'Use mm:ss, between 25:00 and 2:30:00',
    RaceDistance.half => 'Use h:mm, between 1:00 and 4:30',
    _ => 'Use h:mm, between 2:00 and 8:00',
  };

  int? get _goalSeconds {
    final s = _goalTimeOf(_goalTime.text);
    final (lo, hi) = _goalRange;
    return s != null && s >= lo && s <= hi ? s : null;
  }

  /// Boston qualifiers are for marathons only.
  List<TourGoal> get _goals => _distance == RaceDistance.marathon
      ? TourGoal.values
      : [TourGoal.finish, TourGoal.targetTime];

  int? get _raceSeconds {
    final s = parseDuration(_raceTime.text);
    return s != null && s > 600 ? s : null;
  }

  double? get _easyPaceSeconds {
    final t = _easyPace.text.trim();
    if (t.isEmpty) return null;
    final s = parseDuration(t);
    return s != null && s >= 300 && s <= 1200 ? s.toDouble() : null;
  }

  bool get _stepValid => !_sport.isRun
      ? _genreStepValid
      : switch (_q) {
          _Q.genre => true,
          _Q.event => _distance != null,
          _Q.date => _raceDate != null,
          _Q.goal =>
            _goal == TourGoal.finish ||
                (_goal != null &&
                    _goals.contains(_goal) &&
                    _goalSeconds != null),
          _Q.weekly =>
            (_num(_weekly) ?? -1) >= 0 && (_num(_weekly) ?? 0) <= 150,
          _Q.longest =>
            (_num(_longest) ?? -1) >= 0 && (_num(_longest) ?? 0) <= 30,
          _Q.pace =>
            (_noRace &&
                    (_easyPace.text.trim().isEmpty ||
                        _easyPaceSeconds != null)) ||
                (_raceDistance != null && _raceSeconds != null),
          _Q.days || _Q.headliner => true,
          _Q.venue => _venue != null,
        };

  // ---- Other Genres ----

  /// Weekly volume: miles, yards, meters (rows) or hours.
  ({String label, String suffix, double max, double toMiles}) get _weeklyUnit =>
      switch (_sport) {
        TourSport.swim => (
          label: 'Yards per week',
          suffix: 'yd / week',
          max: 60000,
          toMiles: 1 / kYardsPerMile,
        ),
        TourSport.row => (
          label: 'Meters per week',
          suffix: 'm / week',
          max: 400000,
          toMiles: 1 / kMetersPerMile,
        ),
        TourSport.ride => (
          label: 'Miles per week',
          suffix: 'mi / week',
          max: 600,
          toMiles: 1,
        ),
        _ when _byTime => (
          label: 'Hours per week',
          suffix: 'h / week',
          max: 40,
          toMiles: 0,
        ),
        _ => (
          label: 'Miles per week',
          suffix: 'mi / week',
          max: 150,
          toMiles: 1,
        ),
      };

  ({String label, String suffix, double max, double toMiles})
  get _longestUnit => switch (_sport) {
    TourSport.swim => (
      label: 'Longest swim',
      suffix: 'yd',
      max: 12000,
      toMiles: 1 / kYardsPerMile,
    ),
    TourSport.row => (
      label: 'Longest row',
      suffix: 'm',
      max: 60000,
      toMiles: 1 / kMetersPerMile,
    ),
    TourSport.ride => (
      label: 'Longest ride',
      suffix: 'mi',
      max: 250,
      toMiles: 1,
    ),
    TourSport.hike => (
      label: 'Longest hike',
      suffix: 'mi',
      max: 50,
      toMiles: 1,
    ),
    TourSport.walk => (
      label: 'Longest walk',
      suffix: 'mi',
      max: 40,
      toMiles: 1,
    ),
    _ => (label: 'Longest session', suffix: 'min', max: 600, toMiles: 0),
  };

  /// Triathlons and Residencies are measured in time.
  bool get _byTime => _sport.isTriathlon || _sport.isResidency;

  bool _inRange(TextEditingController c, double max) {
    final v = _num(c);
    return v != null && v >= 0 && v <= max;
  }

  double? get _hikeMilesValue {
    final v = _num(_hikeMiles);
    return v != null && v >= 2 && v <= 60 ? v : null;
  }

  int? get _hikeClimbValue {
    final t = _hikeClimb.text.trim().replaceAll(',', '');
    if (t.isEmpty) return 0;
    final v = int.tryParse(t);
    return v != null && v >= 0 && v <= 25000 ? v : null;
  }

  /// Walk or hike pace, mm:ss per mile, or a triathlete's easy run pace.
  double? get _footPace {
    final t = _easyPace.text.trim();
    if (t.isEmpty) return null;
    final s = parseDuration(t);
    final (lo, hi) = _sport.isTriathlon ? (300, 1200) : (600, 2400);
    return s != null && s >= lo && s <= hi ? s.toDouble() : null;
  }

  int? get _swimTestSeconds {
    final t = _swimTest.text.trim();
    if (t.isEmpty) return null;
    final s = parseDuration(t);
    return s != null && s >= 4 * 60 && s <= 25 * 60 ? s : null;
  }

  double? get _rideMphValue {
    final v = _num(_rideMph);
    return v != null && v >= 5 && v <= 35 ? v : null;
  }

  /// The 2K split per 500 m, from a 2K time or a usual steady split (about
  /// 10 seconds slower than 2K pace).
  double? get _row2kSplit {
    final t = _rowTime.text.trim();
    if (t.isEmpty) return null;
    final s = parseDuration(t);
    if (s == null) return null;
    if (_rowIs2k) return s >= 5 * 60 + 30 && s <= 15 * 60 ? s / 4 : null;
    return s >= 80 && s <= 210 ? s - 10.0 : null;
  }

  /// A blank optional field is fine; a typed one must make sense.
  bool _okOrBlank(TextEditingController c, Object? value) =>
      c.text.trim().isEmpty || value != null;

  bool get _genreStepValid => switch (_q) {
    _Q.genre => true,
    _Q.event =>
      _sport == TourSport.hike
          ? _hikeMilesValue != null && _hikeClimbValue != null
          : _event != null,
    _Q.date => _raceDate != null,
    _Q.goal => true,
    _Q.weekly => _inRange(_weekly, _weeklyUnit.max),
    _Q.longest => _inRange(_longest, _longestUnit.max),
    _Q.pace => switch (_sport) {
      TourSport.ride => _okOrBlank(_rideMph, _rideMphValue),
      TourSport.swim => _okOrBlank(_swimTest, _swimTestSeconds),
      TourSport.row => _okOrBlank(_rowTime, _row2kSplit),
      TourSport.triathlon =>
        _okOrBlank(_swimTest, _swimTestSeconds) &&
            _okOrBlank(_rideMph, _rideMphValue) &&
            _okOrBlank(_easyPace, _footPace),
      _ => _okOrBlank(_easyPace, _footPace),
    },
    _Q.days || _Q.headliner => true,
    _Q.venue => _venue != null,
  };

  TourSetup get _genreSetup {
    final weekly = _num(_weekly) ?? 0;
    final longest = _num(_longest) ?? 0;
    final event = _sport == TourSport.hike ? TourEvent.bigHike : _event;
    return TourSetup(
      raceDate: _raceDate!,
      raceDistance: event?.raceDistance ?? RaceDistance.marathon,
      goal: TourGoal.finish,
      currentWeeklyMiles: _byTime ? 0 : weekly * _weeklyUnit.toMiles,
      longestRecentRunMiles: _byTime ? 0 : longest * _longestUnit.toMiles,
      weeklyMinutes: _byTime ? weekly * 60 : null,
      longestMinutes: _byTime ? longest : null,
      easyPaceSecondsPerMile:
          _sport == TourSport.walk ||
              _sport == TourSport.hike ||
              _sport.isTriathlon
          ? _footPace
          : null,
      swim500Seconds: _sport == TourSport.swim || _sport.isTriathlon
          ? _swimTestSeconds
          : null,
      rideMph: _sport == TourSport.ride || _sport.isTriathlon
          ? _rideMphValue
          : null,
      row500Seconds: _sport == TourSport.row ? _row2kSplit : null,
      eventMiles: _sport == TourSport.hike ? _hikeMilesValue : null,
      eventClimbFeet: _sport == TourSport.hike ? _hikeClimbValue : null,
      daysPerWeek: _days,
      headlinerWeekday: _headlinerDay,
      venuePreference: _steps.contains(_Q.venue)
          ? _venue ?? VenuePreference.live
          : (_sport.sport?.hasLive ?? true)
          ? VenuePreference.live
          : VenuePreference.studio,
      sport: _sport,
      event: event,
    );
  }

  TourSetup get _setup => !_sport.isRun
      ? _genreSetup
      : TourSetup(
          raceDate: _raceDate!,
          raceDistance: _distance!,
          goal: _goal!,
          goalTimeSeconds: _goal == TourGoal.finish ? null : _goalSeconds,
          currentWeeklyMiles: _num(_weekly) ?? 0,
          longestRecentRunMiles: _num(_longest) ?? 0,
          recentRace: _noRace || _raceDistance == null || _raceSeconds == null
              ? null
              : RaceResult(
                  distanceMiles: _raceDistance!,
                  timeSeconds: _raceSeconds!,
                ),
          easyPaceSecondsPerMile: _noRace ? _easyPaceSeconds : null,
          daysPerWeek: _days,
          headlinerWeekday: _headlinerDay,
          venuePreference: _venue!,
        );

  void _next() {
    if (!_stepValid) return;
    FocusScope.of(context).unfocus();
    setState(() => _step++);
  }

  void _back() {
    if (_step == _firstStep) {
      leaveScreen(context, fallback: '/tour');
    } else {
      setState(() => _step--);
    }
  }

  Future<void> _pickDate() async {
    final now = today();
    final last = DateTime(now.year + 2, now.month, now.day);
    // A friend's race can already be past (or the picker would assert).
    var initial = _raceDate ?? _suggestDate(now);
    if (initial.isBefore(now)) initial = now;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: last,
      helpText: _sport.finale,
    );
    if (picked != null) {
      setState(() {
        _raceDate = picked;
        _suggested = false;
      });
    }
  }

  /// The "Help me pick" date for this Genre and event.
  DateTime _suggestDate(DateTime now) => _sport.isRun
      ? suggestedRaceDate(now, _distance!)
      : suggestedGenreDate(now, _sport, _eventForRules);

  /// The event whose rules set the date and length.
  TourEvent? get _eventForRules =>
      _sport == TourSport.hike ? TourEvent.bigHike : _event;

  int get _suggestWeeks => _sport.isRun
      ? rulesFor(_distance!).suggestWeeks
      : genreRulesFor(_sport, _eventForRules).suggestWeeks;

  /// Still the friend's race? Changing the Genre, event or date books a
  /// solo Tour instead.
  bool get _stillFeaturing {
    final f = widget.featuring;
    return f != null &&
        _raceDate != null &&
        (_distance != null || !_sport.isRun) &&
        sameRace(
          f.raceDate,
          f.raceDistance,
          _raceDate!,
          _distance ?? f.raceDistance,
          aSport: f.sport,
          aEvent: f.event,
          bSport: _sport,
          bEvent: _eventForRules,
        );
  }

  Future<void> _book(Tour built) async {
    final f = widget.featuring;
    final tour = _stillFeaturing
        ? Tour(
            id: built.id,
            name: f!.tourName?.trim().isNotEmpty == true
                ? f.tourName!
                : built.name,
            setup: built.setup,
            paces: built.paces,
            weeks: built.weeks,
            warnings: built.warnings,
            featuring: (userId: f.userId, stageName: f.stageName),
            createdAt: built.createdAt,
            updatedAt: built.updatedAt,
            legPaces: built.legPaces,
          )
        : built;
    final invitees = _invitees(tour);
    setState(() => _saving = true);
    try {
      await ref.read(tourRepositoryProvider).save(tour);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not book The Tour: $e')));
      }
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final invites = ref.read(tourInvitesProvider.notifier);
    context.go('/tour');
    messenger.showSnackBar(SnackBar(content: Text('${tour.name} booked.')));
    if (invitees.isNotEmpty) {
      // Sent from the controller: this screen is gone by the time the new
      // Tour is backstage.
      unawaited(
        sendTourInvites(
          controller: invites,
          messenger: messenger,
          tourId: tour.id,
          mates: invitees,
        ),
      );
    }
  }

  /// The ticked Crew mates who can still be invited onto [tour].
  List<CrewMate> _invitees(Tour tour) {
    if (_invite.isEmpty || ref.read(crewServiceProvider) == null) {
      return const [];
    }
    final crew = ref.read(crewControllerProvider).crew;
    final unavailable = tourInviteUnavailable(
      crew,
      raceDate: tour.setup.raceDate,
      raceDistance: tour.setup.raceDistance,
      featuringId: tour.featuring?.userId,
      sport: tour.sport,
      event: tour.event,
    );
    return [
      for (final m in crew)
        if (_invite.contains(m.userId) && !unavailable.containsKey(m.userId)) m,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final preview = _step >= _questions;
    return PopScope(
      canPop: _step == _firstStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: _step == _firstStep ? 'Close' : 'Back',
            icon: Icon(_step == _firstStep ? Icons.close : Icons.arrow_back),
            onPressed: _back,
          ),
          title: Text(preview ? 'YOUR TOUR' : 'BOOK THE TOUR'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: preview
                  ? 1
                  : (_step - _numberFrom + 2) / (_questionCount + 2),
              minHeight: 4,
              color: StageColors.amber,
              backgroundColor: StageColors.surfaceHigh,
            ),
          ),
        ),
        body: SafeArea(
          child: MaxWidth(
            width: 640,
            child: preview ? _preview() : _question(),
          ),
        ),
      ),
    );
  }

  Widget _question() {
    final raceWord = switch (_distance) {
      RaceDistance.marathon || null => 'marathon',
      RaceDistance.half => RaceDistance.half.label.toLowerCase(),
      final d => d.label,
    };
    final (title, hint, body) = !_sport.isRun
        ? _genreQuestion()
        : switch (_q) {
            _Q.genre => _genreIntro(),
            _Q.event => (
              'What are you racing?',
              'Pick the distance. We build the Tour around it.',
              _distanceStep(),
            ),
            _Q.date => (
              'When is Opening Night?',
              'Your $raceWord date. Not signed up yet? We can pick one for '
                  'you.',
              _dateStep(),
            ),
            _Q.goal => ('What is the goal?', null, _goalStep()),
            _Q.weekly => (
              'How many miles a week right now?',
              'Your average over the last month.',
              _numberStep(_weekly, 'Miles per week', 'mi / week'),
            ),
            _Q.longest => (
              'Longest run in the past month?',
              'Your Headliners start from here.',
              _numberStep(_longest, 'Longest run', 'mi'),
            ),
            _Q.pace => (
              'Any recent race?',
              'A race from the last 3 months sets your paces most '
                  'accurately.',
              _raceStep(),
            ),
            _Q.days => (
              'How many days a week can you run?',
              'Light weeks may use fewer days.',
              _daysStep(),
            ),
            _Q.headliner => (
              'Which day is Headliner day?',
              'The long run, usually on a weekend.',
              _headlinerStep(),
            ),
            _Q.venue => ('Studio or Live?', null, _venueStep()),
          };
    final isGenreStep = _q == _Q.genre;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            key: ValueKey(_step),
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            children: [
              Text(
                isGenreStep
                    ? 'Pick a Genre'
                    : 'Question ${_step - _numberFrom + 1} of $_questionCount',
                style: const TextStyle(
                  color: StageColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                title.toUpperCase(),
                style: Theme.of(context).textTheme.displaySmall,
              ),
              if (hint != null) ...[
                const SizedBox(height: 8),
                Text(
                  hint,
                  style: const TextStyle(
                    color: StageColors.textMuted,
                    fontSize: 15,
                  ),
                ),
              ],
              const SizedBox(height: 28),
              if (widget.featuring != null &&
                  _skipRace &&
                  _step == _firstStep) ...[
                _FeaturingSummary(
                  featuring: widget.featuring!,
                  onChange: _changeRace,
                ),
                const SizedBox(height: 16),
              ],
              if (widget.featuring != null &&
                  !_skipRace &&
                  (_q == _Q.genre || _q == _Q.event || _q == _Q.date)) ...[
                _FeaturingNote(
                  featuring: widget.featuring!,
                  matches:
                      _stillFeaturing ||
                      (_q != _Q.date &&
                          _sport == widget.featuring!.sport &&
                          (_sport.isRun
                              ? _distance == widget.featuring!.raceDistance
                              : _eventForRules == widget.featuring!.event)),
                ),
                const SizedBox(height: 16),
              ],
              body,
              if (_step == _firstStep || isGenreStep) ...[
                const SizedBox(height: 36),
                const TourDisclaimer(),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            children: [
              if (_step > 0)
                TextButton(onPressed: _back, child: const Text('Back')),
              const Spacer(),
              // Wraps its label rather than overflowing on a narrow phone.
              Flexible(
                flex: 1000,
                child: StageButton(
                  label: _step == _questions - 1 ? 'See the Tour' : 'Next',
                  icon: _step == _questions - 1 ? Icons.auto_awesome : null,
                  onPressed: _stepValid ? _next : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- Genre steps ----

  /// The first screen: a card for each Tour type.
  (String, String?, Widget) _genreIntro() => (
    'What is this Tour for?',
    'Each Genre gets its own plan, from Rehearsals to the big night.',
    _GenreGrid(
      selected: _sport,
      onPick: (t) => setState(() {
        if (_sport == t) return;
        _sport = t;
        // Each Genre has its own events and units: ask again.
        _event = t.events.length == 1 ? t.events.first : null;
        _weekly.clear();
        _longest.clear();
        _easyPace.clear();
        if (_suggested) _raceDate = null;
        _suggested = false;
        // Strength has no outdoors; a Residency defaults to the studio.
        if (t.isResidency) _venue ??= VenuePreference.studio;
        if (_days < 2) _days = 2;
        if (!t.isResidency && _days < 3) _days = 3;
      }),
    ),
  );

  String get _word => switch (_sport) {
    TourSport.walk => 'walk',
    TourSport.hike => 'hike',
    TourSport.ride => 'ride',
    TourSport.swim => 'swim',
    TourSport.row => 'row',
    _ => 'train',
  };

  (String, String?, Widget) _genreQuestion() {
    final sport = _sport;
    final finale = sport.finale;
    return switch (_q) {
      _Q.genre => _genreIntro(),
      _Q.event => (
        sport == TourSport.hike
            ? 'What is the big hike?'
            : sport.isTriathlon
            ? 'Which triathlon?'
            : 'What is the big ${switch (sport) {
                TourSport.swim => 'swim',
                TourSport.ride => 'ride',
                TourSport.row => 'row',
                _ => 'walk',
              }}?',
        sport == TourSport.hike
            ? 'Its miles and elevation gain. Your Headliner hikes build to '
                  'three quarters of both.'
            : 'Pick the event. We build the Tour around it.',
        _genreEventStep(),
      ),
      _Q.date => (
        'When is $finale?',
        sport.isResidency
            ? 'The last night of your Residency: 4 to 12 weeks from now.'
            : 'Your event date. Not signed up yet? We can pick one for you.',
        _dateStep(),
      ),
      _Q.weekly => (
        _byTime
            ? 'How many hours a week right now?'
            : 'How many ${switch (sport) {
                TourSport.swim => 'yards',
                TourSport.row => 'meters',
                _ => 'miles',
              }} a week do you $_word now?',
        'Your average over the last month.',
        _numberStep(_weekly, _weeklyUnit.label, _weeklyUnit.suffix),
      ),
      _Q.longest => (
        _byTime
            ? 'Longest session in the past month?'
            : 'Longest $_word in the past month?',
        _byTime
            ? 'In minutes. Your Headliners start from here.'
            : 'Your Headliners start from here.',
        _numberStep(_longest, _longestUnit.label, _longestUnit.suffix),
      ),
      _Q.pace => (
        switch (sport) {
          TourSport.swim => 'Your 500 yard time?',
          TourSport.ride => 'Your average speed?',
          TourSport.row => 'Your 2K or split?',
          TourSport.triathlon => 'Your swim, ride and run?',
          _ => 'Your usual pace?',
        },
        switch (sport) {
          TourSport.swim =>
            'Swim 500 yd steady and hard. It sets your pace per 100 yd. '
                'Leave it blank to swim by feel.',
          TourSport.ride =>
            'Your average on a recent steady ride. Leave it blank to ride by '
                'feel.',
          TourSport.row =>
            'From a recent 2K, or the split you hold on a steady row. Leave it '
                'blank to row by feel.',
          TourSport.triathlon =>
            'One number for each. Leave any blank to go by feel.',
          _ =>
            'On a comfortable ${_word == 'hike' ? 'trail' : 'walk'}, per '
                'mile. Leave it blank to go by feel.',
        },
        _genrePaceStep(),
      ),
      _Q.days => (
        sport.isResidency
            ? 'How many days a week?'
            : 'How many days a week can you $_word?',
        sport.isTriathlon
            ? 'Some days hold two sessions, like a swim and a run.'
            : 'Light weeks may use fewer days.',
        _daysStep(),
      ),
      _Q.headliner => (
        sport.isTriathlon
            ? 'Which day is the long ride?'
            : 'Which day is Headliner day?',
        sport.isTriathlon
            ? 'The long run goes on another day.'
            : sport.isResidency
            ? 'Your longest session of the week.'
            : 'The long $_word, usually on a weekend.',
        _headlinerStep(),
      ),
      _Q.venue => (
        sport.isTriathlon
            ? 'Indoors or out?'
            : '${sport.sport!.studio} or ${sport.sport!.live!.toLowerCase()}?',
        null,
        _venueStep(),
      ),
      _Q.goal => ('', null, const SizedBox.shrink()),
    };
  }

  String _venueSubtitle(VenuePreference v) {
    final s = _sport.sport;
    final studio = _sport.isTriathlon
        ? 'Pool, trainer and treadmill'
        : s?.studio ?? 'Indoors';
    final live = _sport.isTriathlon
        ? 'Open water and the road'
        : s?.live ?? 'Outdoors';
    return switch (v) {
      VenuePreference.live => '$live whenever possible',
      VenuePreference.studio => '$studio for most Shows',
      VenuePreference.mix =>
        '$studio for workouts, '
            '${live.toLowerCase()} for Headliners',
    };
  }

  Widget _genreEventStep() {
    if (_sport == TourSport.hike) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _hikeMiles,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            style: Theme.of(context).textTheme.headlineMedium,
            decoration: InputDecoration(
              labelText: 'Distance',
              suffixText: 'mi',
              errorText: _hikeMiles.text.isNotEmpty && _hikeMilesValue == null
                  ? 'Between 2 and 60 miles'
                  : null,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _hikeClimb,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9,]')),
            ],
            style: Theme.of(context).textTheme.headlineMedium,
            decoration: InputDecoration(
              labelText: 'Elevation gain',
              suffixText: 'ft',
              helperText: 'Total climb. Leave blank for a flat hike.',
              errorText: _hikeClimbValue == null ? 'Up to 25,000 ft' : null,
            ),
            onSubmitted: (_) => _next(),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in _sport.events) ...[
          _ChoiceTile(
            lead: _EventNumber(e, selected: _event == e),
            title: e.label,
            subtitle: _eventSubtitle(e),
            selected: _event == e,
            onTap: () => setState(() {
              if (_event == e) return;
              _event = e;
              if (_suggested) _raceDate = _suggestDate(today());
            }),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  String _eventSubtitle(TourEvent e) {
    final r = genreRulesFor(e.tourSport, e);
    final weeks = '${r.idealMinWeeks} to ${r.maxWeeks} week Tour';
    final legs = e.legs;
    if (legs == null) return weeks;
    return '${sportDistanceText(Sport.swim, legs.swim)} swim · '
        '${formatMiles(legs.ride)} ride · ${formatMiles(legs.run)} run · '
        '$weeks';
  }

  Widget _timeField(
    TextEditingController c, {
    required String label,
    required String hint,
    String? suffix,
    String? helper,
    required bool bad,
    required String error,
    bool autofocus = false,
  }) => TextField(
    controller: c,
    autofocus: autofocus,
    keyboardType: TextInputType.datetime,
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9:]'))],
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      suffixText: suffix,
      helperText: helper,
      errorText: c.text.isNotEmpty && bad ? error : null,
    ),
    onSubmitted: (_) => _next(),
  );

  Widget _mphField({bool autofocus = false}) => TextField(
    controller: _rideMph,
    autofocus: autofocus,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
    decoration: InputDecoration(
      labelText: 'Average speed (optional)',
      hintText: '15.5',
      suffixText: 'mph',
      errorText: _rideMph.text.isNotEmpty && _rideMphValue == null
          ? 'Between 5 and 35 mph'
          : null,
    ),
    onSubmitted: (_) => _next(),
  );

  Widget _swimField({bool autofocus = false}) => _timeField(
    _swimTest,
    label: '500 yd time (optional)',
    hint: '9:30',
    helper: 'mm:ss',
    bad: _swimTestSeconds == null,
    error: 'Use mm:ss, between 4:00 and 25:00',
    autofocus: autofocus,
  );

  Widget _genrePaceStep() => switch (_sport) {
    TourSport.ride => _mphField(autofocus: true),
    TourSport.swim => _swimField(autofocus: true),
    TourSport.row => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('2K time'),
              selected: _rowIs2k,
              onSelected: (_) => setState(() => _rowIs2k = true),
            ),
            ChoiceChip(
              label: const Text('Usual split /500 m'),
              selected: !_rowIs2k,
              onSelected: (_) => setState(() => _rowIs2k = false),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _timeField(
          _rowTime,
          label: _rowIs2k ? '2K time (optional)' : 'Usual split (optional)',
          hint: _rowIs2k ? '8:10' : '2:15',
          suffix: _rowIs2k ? null : '/500 m',
          helper: 'mm:ss',
          bad: _row2kSplit == null,
          error: _rowIs2k
              ? 'Use mm:ss, between 5:30 and 15:00'
              : 'Use mm:ss, between 1:20 and 3:30',
        ),
      ],
    ),
    TourSport.triathlon => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _swimField(autofocus: true),
        const SizedBox(height: 16),
        _mphField(),
        const SizedBox(height: 16),
        _timeField(
          _easyPace,
          label: 'Easy run pace (optional)',
          hint: '10:30',
          suffix: '/ mi',
          bad: _footPace == null,
          error: 'Use mm:ss, like 10:30',
        ),
      ],
    ),
    _ => _timeField(
      _easyPace,
      label: 'Usual pace (optional)',
      hint: _sport == TourSport.hike ? '24:00' : '17:00',
      suffix: '/ mi',
      bad: _footPace == null,
      error: 'Use mm:ss, between 10:00 and 40:00',
      autofocus: true,
    ),
  };

  // ---- Steps ----

  Widget _distanceStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final d in RaceDistance.values) ...[
        _ChoiceTile(
          // The distance is the tile's identity, set as a poster number.
          lead: _DistanceNumber(d, selected: _distance == d),
          title: d.label,
          subtitle: () {
            final r = rulesFor(d);
            return '${r.idealMinWeeks} to ${r.maxWeeks} week Tour';
          }(),
          selected: _distance == d,
          onTap: () => setState(() {
            if (_distance == d) return;
            _distance = d;
            // A picked-for-you date follows the distance.
            if (_suggested) _raceDate = suggestedRaceDate(today(), d);
            // "3:45" means something else for a 5K: ask for the goal again.
            _goalTime.clear();
            if (!_goals.contains(_goal)) _goal = null;
          }),
        ),
        const SizedBox(height: 10),
      ],
    ],
  );

  Widget _dateStep() {
    final d = _raceDate;
    final weeks = d == null ? null : weeksUntil(today(), d);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChoiceTile(
          icon: Icons.event,
          title: d == null
              ? (_sport.isRun
                    ? 'Pick the race date'
                    : 'Pick the ${_sport.finale} date')
              : formatLongDate(d),
          subtitle: d == null
              ? 'Opens a calendar'
              : '$weeks weeks from now · tap to change',
          selected: d != null && !_suggested,
          onTap: _pickDate,
        ),
        // Picking a date for you would quietly move off the friend's race.
        if (!_stillFeaturing) ...[
          const SizedBox(height: 10),
          _ChoiceTile(
            icon: Icons.auto_awesome,
            title: 'Help me pick',
            subtitle: _suggested
                ? 'Picked ${formatLongDate(_raceDate!)}: '
                      '$_suggestWeeks weeks out, the sweet spot for a full '
                      '${_sport.isResidency ? 'Residency' : 'Tour'}.'
                      '${_sport.isResidency ? '' : ' Look for an event near it.'}'
                : 'Suggests a Sunday about $_suggestWeeks weeks out',
            selected: _suggested,
            onTap: () => setState(() {
              _raceDate = _suggestDate(today());
              _suggested = true;
            }),
          ),
        ],
      ],
    );
  }

  Widget _goalStep() {
    final needsTime = _goal == TourGoal.targetTime || _goal == TourGoal.bq;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in _goals) ...[
          _ChoiceTile(
            icon: switch (g) {
              TourGoal.finish => Icons.flag_outlined,
              TourGoal.targetTime => Icons.timer_outlined,
              TourGoal.bq => Icons.emoji_events_outlined,
            },
            title: g.label,
            subtitle: g.subtitle,
            selected: _goal == g,
            onTap: () => setState(() => _goal = g),
          ),
          const SizedBox(height: 10),
        ],
        if (needsTime) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _goalTime,
            autofocus: true,
            keyboardType: TextInputType.datetime,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
            ],
            decoration: InputDecoration(
              labelText: _goal == TourGoal.bq
                  ? 'Your BQ standard'
                  : 'Goal finish time',
              hintText: switch (_distance) {
                RaceDistance.fiveK => '24:30',
                RaceDistance.tenK => '52:00',
                RaceDistance.half => '1:55',
                _ => '3:45',
              },
              helperText: _goal == TourGoal.bq
                  ? 'The Boston qualifying time for your age group, as h:mm'
                  : _shortRace
                  ? 'Minutes and seconds, as mm:ss'
                  : 'Hours and minutes, as h:mm',
              errorText: _goalTime.text.isNotEmpty && _goalSeconds == null
                  ? _goalRangeText
                  : null,
            ),
            onSubmitted: (_) => _next(),
          ),
        ],
      ],
    );
  }

  Widget _numberStep(TextEditingController c, String label, String suffix) =>
      TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        style: Theme.of(context).textTheme.headlineMedium,
        decoration: InputDecoration(labelText: label, suffixText: suffix),
        onSubmitted: (_) => _next(),
      );

  Widget _raceStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, miles) in _raceDistances)
              ChoiceChip(
                label: Text(label),
                selected: !_noRace && _raceDistance == miles,
                onSelected: (_) => setState(() {
                  _raceDistance = miles;
                  _noRace = false;
                }),
              ),
            ChoiceChip(
              label: const Text('No recent race'),
              selected: _noRace,
              onSelected: (_) => setState(() {
                _noRace = true;
                _raceDistance = null;
              }),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (_raceDistance != null && !_noRace)
          TextField(
            controller: _raceTime,
            autofocus: true,
            keyboardType: TextInputType.datetime,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
            ],
            decoration: InputDecoration(
              labelText: 'Finish time',
              hintText: _raceDistance! > 10 ? '1:52:30' : '24:30',
              helperText: 'mm:ss or h:mm:ss',
              errorText: _raceTime.text.isNotEmpty && _raceSeconds == null
                  ? 'Use mm:ss or h:mm:ss'
                  : null,
            ),
            onSubmitted: (_) => _next(),
          ),
        if (_noRace && (_goal == TourGoal.finish))
          TextField(
            controller: _easyPace,
            keyboardType: TextInputType.datetime,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
            ],
            decoration: InputDecoration(
              labelText: 'Usual easy pace (optional)',
              hintText: '11:00',
              suffixText: '/ mi',
              helperText: 'Leave blank to run every Show by feel',
              errorText: _easyPace.text.isNotEmpty && _easyPaceSeconds == null
                  ? 'Use mm:ss, like 11:00'
                  : null,
            ),
          ),
        if (_noRace && _goal != TourGoal.finish)
          const Text(
            'No problem. Paces will come from your goal time.',
            style: TextStyle(color: StageColors.textMuted),
          ),
      ],
    );
  }

  Widget _daysStep() => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (final d in [if (_sport.isResidency) 2, 3, 4, 5, 6])
        _BigChoice(
          label: '$d',
          caption: 'days',
          selected: _days == d,
          onTap: () => setState(() => _days = d),
        ),
    ],
  );

  Widget _headlinerStep() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (var i = 0; i < 7; i++)
        ChoiceChip(
          label: Text(_weekdayNames[i]),
          selected: _headlinerDay == i + 1,
          onSelected: (_) => setState(() => _headlinerDay = i + 1),
        ),
    ],
  );

  Widget _venueStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final v in VenuePreference.values) ...[
        _ChoiceTile(
          icon: switch (v) {
            VenuePreference.live => Icons.landscape,
            VenuePreference.studio => Icons.graphic_eq,
            VenuePreference.mix => Icons.shuffle,
          },
          title: v.label,
          subtitle: _sport.isRun ? v.subtitle : _venueSubtitle(v),
          selected: _venue == v,
          onTap: () => setState(() => _venue = v),
        ),
        const SizedBox(height: 10),
      ],
    ],
  );

  // ---- Preview ----

  Widget _preview() {
    final build = TourBuilder().build(_setup, today: today());
    final tour = build.tour;
    final theme = Theme.of(context);
    final suggestion = build.suggestedDate;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            children: [
              if (tour != null) ...[
                PosterSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tour.name.toUpperCase(),
                        style: theme.textTheme.displayMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (!tour.sport.isRun) ...[
                        TourGenreGlyphs(sport: tour.sport, size: 20),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        '${tour.raceLabel} · '
                        '${tour.weeks.length} weeks · '
                        '${formatShortDate(tour.startDate)} to '
                        '${formatLongDate(tour.raceDate)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 28,
                        runSpacing: 12,
                        children: !tour.sport.isRun
                            ? _genreStats(tour)
                            : [
                                _WhiteStat(
                                  'Peak week',
                                  formatMiles(
                                    // Race week isn't a training week.
                                    tour.weeks
                                        .take(tour.weeks.length - 1)
                                        .map((w) => w.plannedMiles)
                                        .reduce((a, b) => a > b ? a : b)
                                        .roundToDouble(),
                                  ),
                                ),
                                _WhiteStat(
                                  'Top Headliner',
                                  formatMiles(
                                    tour.weeks
                                        .map(
                                          (w) =>
                                              w.headliner?.distanceMiles ?? 0,
                                        )
                                        .reduce((a, b) => a > b ? a : b),
                                  ),
                                ),
                                _WhiteStat(
                                  'Rest Stops',
                                  '${tour.weeks.where((w) => w.isRestStop).length}',
                                ),
                                if (tour.paces != null)
                                  _WhiteStat(
                                    'Predicted',
                                    formatDuration(
                                      tour.paces!.predictedRaceSeconds,
                                    ),
                                  ),
                              ],
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: StageColors.background.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: TourStrip(tour: tour),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _phaseSummary(tour),
                const SizedBox(height: 16),
                BringYourCrewSection(
                  raceDate: tour.setup.raceDate,
                  raceDistance: tour.setup.raceDistance,
                  sport: tour.sport,
                  event: tour.event,
                  featuringId: _stillFeaturing
                      ? widget.featuring?.userId
                      : null,
                  selected: _invite,
                  onChanged: (id, on) =>
                      setState(() => on ? _invite.add(id) : _invite.remove(id)),
                ),
              ],
              for (final c in build.checks) ...[
                const SizedBox(height: 10),
                TourCheckNote(
                  title: c.title,
                  message: c.message,
                  serious: c.serious,
                ),
              ],
              if (suggestion != null) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _raceDate = suggestion;
                      _suggested = true;
                    }),
                    icon: const Icon(Icons.event_repeat),
                    label: Text('Use ${formatLongDate(suggestion)} instead'),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              const TourDisclaimer(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            children: [
              TextButton(onPressed: _back, child: const Text('Back')),
              const Spacer(),
              Flexible(
                flex: 1000,
                child: StageButton(
                  label: _saving ? 'Booking…' : 'Book The Tour',
                  icon: Icons.confirmation_number_outlined,
                  onPressed: tour == null || _saving ? null : () => _book(tour),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Peak week, top Headliner (or longest session), Rest Stops and the
  /// prediction, in the Genre's units.
  List<Widget> _genreStats(Tour tour) {
    final training = tour.weeks.take(tour.weeks.length - 1).toList();
    TourWeek peakOf(double Function(TourWeek) v) =>
        training.reduce((a, b) => v(b) > v(a) ? b : a);
    final peak = tour.sport.volume == TourVolume.time
        ? peakOf((w) => w.plannedSeconds.toDouble())
        : peakOf((w) => w.plannedMiles);
    final heads = [
      for (final w in tour.weeks)
        for (final p in w.shows)
          if (p.workoutType == WorkoutType.long) p,
    ];
    final top = heads.isEmpty
        ? null
        : heads.reduce(
            (a, b) =>
                (b.plannedDurationSeconds ?? 0) + b.distanceMiles * 1000 >
                    (a.plannedDurationSeconds ?? 0) + a.distanceMiles * 1000
                ? b
                : a,
          );
    final paces = tour.paces;
    return [
      _WhiteStat(
        'Peak week',
        tourVolumeText(
          tour,
          miles: peak.plannedMiles,
          seconds: peak.plannedSeconds,
        ),
      ),
      if (top != null)
        _WhiteStat(
          tour.sport.isTriathlon ? 'Long ride' : 'Top Headliner',
          plannedAmountText(top.sportIn(tour), top),
        ),
      _WhiteStat(
        'Rest Stops',
        '${tour.weeks.where((w) => w.isRestStop).length}',
      ),
      if (paces != null && paces.raceMiles > 0)
        _WhiteStat('Predicted', formatDuration(paces.predictedRaceSeconds)),
    ];
  }

  Widget _phaseSummary(Tour tour) {
    final rows = <(TourPhase, int, DateTime)>[];
    for (final w in tour.weeks) {
      if (rows.isEmpty || rows.last.$1 != w.phase) {
        rows.add((w.phase, 1, w.startDate));
      } else {
        final last = rows.removeLast();
        rows.add((last.$1, last.$2 + 1, last.$3));
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Column(
          children: [
            for (final (phase, count, start) in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 5),
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: phaseColor(phase),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${phase.label} · $count '
                            '${count == 1 ? 'week' : 'weeks'} from '
                            '${formatShortDate(start)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: StageFonts.tabular,
                            ),
                          ),
                          Text(
                            phase.subtitle,
                            style: const TextStyle(
                              color: StageColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WhiteStat extends StatelessWidget {
  const _WhiteStat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label.toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
      Text(
        value,
        style: Theme.of(context).textTheme.headlineMedium
            ?.copyWith(color: Colors.white, fontFeatures: StageFonts.tabular),
      ),
    ],
  );
}

/// A selectable row with an icon, a title and one line of help.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    this.icon,
    this.lead,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData? icon;

  /// Shown in place of [icon], e.g. the distance on a race tile.
  final Widget? lead;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? StageColors.surfaceHigh : StageColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? StageColors.amber : StageColors.outline,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                lead ??
                    Icon(
                      icon,
                      color: selected
                          ? StageColors.amber
                          : StageColors.textMuted,
                    ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(color: StageColors.textMuted),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(Icons.check_circle, color: StageColors.amber),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A big square number choice (days per week).
class _BigChoice extends StatelessWidget {
  const _BigChoice({
    required this.label,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: '$label $caption',
    child: Material(
      color: selected ? StageColors.amber : StageColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? StageColors.amber : StageColors.outline,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        // Grows with large text rather than clipping the caption.
        child: ConstrainedBox(
          constraints: const BoxConstraints.tightFor(width: 76)
              .copyWith(minHeight: 84),
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    color: selected ? StageColors.goldInk : StageColors.text,
                  ),
                ),
                Text(
                  caption,
                  style: TextStyle(
                    color: selected
                        ? StageColors.goldInk
                        : StageColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// "13.1 MI" at the head of a race tile, in the poster face.
class _DistanceNumber extends StatelessWidget {
  const _DistanceNumber(this.distance, {required this.selected});
  final RaceDistance distance;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final miles = distance.miles.toStringAsFixed(1);
    return Semantics(
      label: spokenMiles(double.parse(miles)),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 52),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                miles,
                style: TextStyle(
                  fontFamily: StageFonts.display,
                  fontSize: 26,
                  height: 1.05,
                  fontFeatures: StageFonts.tabular,
                  color: selected ? StageColors.amber : StageColors.text,
                ),
              ),
              const Text(
                'MI',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: StageColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Booking from a friend's page: the race is theirs, in one row, with a way
/// to pick another.
class _FeaturingSummary extends StatelessWidget {
  const _FeaturingSummary({required this.featuring, required this.onChange});
  final TourFeaturing featuring;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final f = featuring;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: StageColors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StageColors.outline),
      ),
      child: Row(
        children: [
          const Icon(Icons.groups, color: StageColors.amber),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${f.raceLabel} · ${formatShowDay(f.raceDate)} · '
              'with ${f.stageName}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(onPressed: onChange, child: const Text('Change race')),
        ],
      ),
    );
  }
}

/// "Booking a Tour featuring Sam" above the race questions. A live region,
/// and it says so out loud when the Tour stops co-headlining.
class _FeaturingNote extends StatefulWidget {
  const _FeaturingNote({required this.featuring, required this.matches});

  final TourFeaturing featuring;

  /// False once the runner picks a different race.
  final bool matches;

  @override
  State<_FeaturingNote> createState() => _FeaturingNoteState();
}

class _FeaturingNoteState extends State<_FeaturingNote> {
  @override
  void didUpdateWidget(_FeaturingNote old) {
    super.didUpdateWidget(old);
    if (old.matches && !widget.matches) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        'No longer co-headlining with ${widget.featuring.stageName}',
        Directionality.of(context),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.featuring;
    final matches = widget.matches;
    final race = '${f.raceLabel} on ${formatLongDate(f.raceDate)}';
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: StageColors.surfaceHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: StageColors.outline),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              matches ? Icons.groups : Icons.info_outline,
              color: matches ? StageColors.amber : StageColors.textMuted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                matches
                    ? 'Booking a Tour featuring ${f.stageName}: $race. You '
                          'answer the fitness questions for your own plan.'
                    : '${f.stageName} is ${f.sport.isRun ? 'running' : 'on'} the '
                          '$race. Pick that ${f.sport.isRun ? 'race' : 'event'} '
                          'to co-headline, or keep going for a solo Tour.',
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A Genre card on the first step: its glyph (three for a triathlon), its
/// name and one line on what it builds to.
class _GenreGrid extends StatelessWidget {
  const _GenreGrid({required this.selected, required this.onPick});
  final TourSport selected;
  final ValueChanged<TourSport> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Two cards a row on a phone, even at 150% text; one when the names
      // would no longer fit (and three on wide screens).
      const gap = 10.0;
      final nameStyle = const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 16,
      );
      final widest = TourSport.values
          .map((t) => measureTextWidth(context, t.label, nameStyle))
          .fold(0.0, (a, b) => a > b ? a : b);
      final width = constraints.maxWidth;
      final columns = width >= 560
          ? 3
          : (width - gap) / 2 - 24 >= widest + 16
          ? 2
          : 1;
      const all = TourSport.values;
      // Rows of equal-height cards, so a row never looks ragged.
      return Column(
        children: [
          for (var i = 0; i < all.length; i += columns) ...[
            if (i > 0) const SizedBox(height: gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + columns; j++) ...[
                    if (j > i) const SizedBox(width: gap),
                    Expanded(
                      child: j < all.length
                          ? _GenreCard(
                              sport: all[j],
                              selected: selected == all[j],
                              onTap: () => onPick(all[j]),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _GenreCard extends StatelessWidget {
  const _GenreCard({
    required this.sport,
    required this.selected,
    required this.onTap,
  });

  final TourSport sport;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? StageColors.amber : StageColors.textMuted;
    final glyphs = [
      for (final s in sport.sports) Icon(sportIcon(s), size: 24, color: color),
    ];
    return Semantics(
      selected: selected,
      button: true,
      label: '${sport.label}. ${sport.subtitle}',
      excludeSemantics: true,
      child: Material(
        color: selected ? StageColors.surfaceHigh : StageColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? StageColors.amber : StageColors.outline,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 104),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      for (final g in glyphs) ...[g, const SizedBox(width: 4)],
                      const Spacer(),
                      if (selected)
                        const Icon(
                          Icons.check_circle,
                          color: StageColors.amber,
                          size: 20,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Plain Text: the grid sizes rows by intrinsic height.
                  // The grid already keeps a column wide enough for names.
                  Text(
                    sport.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sport.subtitle,
                    style: const TextStyle(
                      color: StageColors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "100 MI", "500 YD", "2K" at the head of an event tile, in the poster
/// face, like the running distances.
class _EventNumber extends StatelessWidget {
  const _EventNumber(this.event, {required this.selected});
  final TourEvent event;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final legs = event.legs;
    final (String number, String unit, String spoken) = switch (event) {
      _ when legs != null => (
        formatMiles(legs.swim + legs.ride + legs.run, withUnit: false),
        'MI',
        '${formatMiles(legs.swim + legs.ride + legs.run)} in all',
      ),
      TourEvent(tourSport: TourSport.swim) => () {
        final yd = sportDistanceText(Sport.swim, event.miles)!;
        return event.miles >= 1
            ? (
                formatMiles(event.miles, withUnit: false),
                'MI',
                spokenMiles(event.miles),
              )
            : (yd.replaceAll(' yd', ''), 'YD', yd.replaceAll('yd', 'yards'));
      }(),
      TourEvent(tourSport: TourSport.row) => (
        (event.miles * kMetersPerMile / 1000).toStringAsFixed(
          event == TourEvent.rowHalf ? 1 : 0,
        ),
        'KM',
        '${(event.miles * kMetersPerMile / 1000).toStringAsFixed(1)} kilometers',
      ),
      _ => (
        formatMiles(event.miles, withUnit: false),
        'MI',
        spokenMiles(event.miles),
      ),
    };
    return Semantics(
      label: spoken,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 52),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                number,
                style: TextStyle(
                  fontFamily: StageFonts.display,
                  fontSize: 26,
                  height: 1.05,
                  fontFeatures: StageFonts.tabular,
                  color: selected ? StageColors.amber : StageColors.text,
                ),
              ),
              Text(
                unit,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: StageColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
