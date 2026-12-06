import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../data/crew/crew_controller.dart';
import '../../data/gps/live_recorder.dart';
import '../../data/health/health_save.dart';
import '../../data/providers.dart';
import '../../data/settings/app_settings.dart';
import '../../data/settings/your_genres.dart';
import '../../logic/gps_math.dart';
import '../../logic/show_math.dart';
import '../../logic/spoken.dart';
import '../../logic/sport_format.dart';
import '../../logic/tour_logging.dart';
import '../../models/enums.dart';
import '../../models/gear.dart';
import '../../models/gps_track.dart';
import '../../models/saved_mix.dart';
import '../../models/show.dart';
import '../../models/song.dart';
import '../../models/sport.dart';
import '../../models/tour.dart';
import '../../models/track.dart';
import '../../models/venue_details.dart';
import '../../theme/app_theme.dart';
import '../backstage/gear_dialog.dart';
import '../song_picker/song_picker_sheet.dart';
import '../widgets/album_art.dart';
import '../live_show/route_poster.dart';
import '../widgets/clip_player.dart';
import '../widgets/genre_chips.dart';
import '../widgets/stage_widgets.dart';
import '../widgets/track_editor.dart';

/// "Book a Show": logs a new Show or edits an existing one.
class ShowFormScreen extends ConsumerStatefulWidget {
  const ShowFormScreen({
    super.key,
    this.showId,
    this.plannedShowId,
    this.fromRecording = false,
  });

  /// Null for a new Show.
  final String? showId;

  /// A new Show logged for this Planned Show on The Tour. The form starts
  /// filled in from the plan.
  final String? plannedShowId;

  /// A new Live Show from the run just recorded On Stage. The form starts
  /// filled in from the GPS.
  final bool fromRecording;

  @override
  ConsumerState<ShowFormScreen> createState() => _ShowFormScreenState();
}

class _ShowFormScreenState extends ConsumerState<ShowFormScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _loading = true;
  bool _saving = false;
  Show? _existing;
  String? _plannedShowId;

  // The Basics
  /// The Genre. New Shows start on the last one logged (Runs for a runner).
  Sport _sport = Sport.run;

  /// The name of an Other Genre, e.g. "Pickleball".
  final _sportName = TextEditingController();
  Venue? _venue;
  DateTime _date = DateTime.now();
  WorkoutType _workout = WorkoutType.easy;

  // Studio Session
  final _gym = TextEditingController();
  final _treadmill = TextEditingController();
  final _incline = TextEditingController();
  List<Track> _tracks = [];
  bool _useTrackTotals = true;
  String? _savedMixId;

  // Live Show
  final _route = TextEditingController();
  Surface _surface = Surface.road;
  final _elevation = TextEditingController();
  final _temp = TextEditingController();
  final _wind = TextEditingController();
  Conditions? _conditions;

  /// The recorded run this Show comes from, and its route.
  LiveRecording? _recording;
  GpsTrack? _gps;

  // The Numbers
  /// Miles, or yards for a swim. Empty for time-only Genres.
  final _distance = TextEditingController();
  final _duration = TextEditingController();

  /// What the distance field said when an existing Show was opened, so an
  /// edit that doesn't touch it keeps the exact miles saved.
  String? _loadedDistanceText;

  // The Genre's own numbers (ShowExtras).
  final _watts = TextEditingController();
  final _cadence = TextEditingController();
  final _laps = TextEditingController();
  final _poolLength = TextEditingController();
  final _strokeRate = TextEditingController();
  SwimStroke? _stroke;
  StrengthFocus? _focus;

  // How It Felt
  int _effort = 5;
  Feel _feel = Feel.good;
  final _notes = TextEditingController();

  String? _gearId;

  /// "Keep off the Crew".
  bool _crewPrivate = false;

  // Song of the Show
  /// Picked from the song search (or typed in). The note is separate.
  SongOfTheShow? _pickedSong;
  final _songNote = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Pace preview updates as you type.
    _distance.addListener(_refresh);
    _duration.addListener(_refresh);
    _load();
  }

  void _refresh() => setState(() {});

  Future<void> _load() async {
    final id = widget.showId;
    if (id == null && ref.read(crewControllerProvider).profile != null) {
      _crewPrivate = ref.read(appSettingsProvider).newShowsOffCrew;
    }
    if (id != null) {
      final show = await ref.read(showRepositoryProvider).getById(id);
      if (show != null) _fill(show);
    } else if (widget.fromRecording) {
      final rec = await _endedRecording();
      if (rec != null) _fillFromRecording(rec);
    } else if (widget.plannedShowId != null) {
      final tour = await ref.read(activeTourProvider.future);
      final plan = tour?.showById(widget.plannedShowId!);
      if (plan != null) _fillFromPlan(plan);
    } else {
      // A blank Show starts on the Genre logged last.
      final shows = await ref.read(showsProvider.future);
      final genres = orderYourGenres(
        ref.read(appSettingsProvider).genres,
        shows,
      );
      _sport = genres.first;
      _venue = onlyVenue(_sport);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _fill(Show s) {
    _existing = s;
    _sport = s.sport;
    _sportName.text = s.sportName ?? '';
    _venue = s.venue;
    _date = s.date;
    _workout = s.workoutType;
    _distance.text = _distanceText(s.distanceMiles);
    _loadedDistanceText = _distance.text;
    _duration.text = formatDuration(s.durationSeconds);
    final x = s.extras;
    if (x != null) {
      _watts.text = _intText(x.avgWatts);
      _cadence.text = _intText(x.cadence);
      _laps.text = _intText(x.laps);
      _poolLength.text = _intText(x.poolLengthYd);
      _strokeRate.text = _intText(x.strokeRate);
      _stroke = x.stroke;
      _focus = x.strengthFocus;
    }
    _effort = s.effort;
    _feel = s.feel;
    _notes.text = s.notes ?? '';
    _gearId = s.gearId;
    _crewPrivate = s.crewPrivate;
    _pickedSong = s.song;
    _songNote.text = s.song?.note ?? '';
    final st = s.studio;
    if (st != null) {
      _gym.text = st.gymName ?? '';
      _treadmill.text = st.treadmillName ?? '';
      _incline.text = _numText(st.inclinePercent);
      _tracks = [...st.tracks];
      _useTrackTotals = st.useTrackTotals;
      _savedMixId = st.savedMixId;
    }
    final lv = s.live;
    if (lv != null) {
      _route.text = lv.routeName ?? '';
      _surface = lv.surface;
      _elevation.text = _numText(lv.elevationGainFt);
      _temp.text = _numText(lv.weather?.tempF);
      _wind.text = _numText(lv.weather?.windMph);
      _conditions = lv.weather?.conditions;
      _gps = lv.gps;
    }
  }

  Future<LiveRecording?> _endedRecording() async {
    final live = ref.read(liveRecorderProvider).recording;
    if (live != null && live.isEnded) return live;
    final saved = await ref.read(recordingStoreProvider).load();
    return saved != null && saved.isEnded ? saved : null;
  }

  /// Starts a new Live Show from the GPS: start time, moving time, miles,
  /// elevation gain and the route.
  void _fillFromRecording(LiveRecording rec) {
    _recording = rec;
    _gps = rec.toTrack();
    _sport = rec.sport;
    _venue = Venue.live;
    _date = rec.startedAt.toLocal();
    final end = rec.endedAt ?? DateTime.now();
    _distance.text = formatMiles(rec.distanceMiles, withUnit: false);
    _duration.text = formatDuration(rec.movingSecondsAt(end).round());
    if (rec.elevationGainM > 0) {
      _elevation.text = '${rec.elevationGainFt.round()}';
    }
  }

  /// Starts a new Show from the Tour's plan, as if it went exactly to plan.
  void _fillFromPlan(PlannedShow p) {
    final planned = showFromPlan(p, id: '', now: DateTime.now());
    _plannedShowId = p.id;
    _sport = planned.sport;
    _venue = genreHasVenue(planned.sport, planned.venue)
        ? planned.venue
        : onlyVenue(planned.sport) ?? planned.venue;
    _date = planned.date;
    _workout = planned.workoutType;
    _distance.text = _distanceText(planned.distanceMiles);
    if (planned.durationSeconds > 0) {
      _duration.text = formatDuration(planned.durationSeconds);
    }
    _effort = planned.effort;
    final st = planned.studio;
    if (st != null) {
      _tracks = [...st.tracks];
      _useTrackTotals = st.useTrackTotals;
    }
  }

  String _numText(double? v) =>
      v == null ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');

  String _intText(int? v) => v == null ? '' : '$v';

  /// What the distance field shows for [miles]: miles, or whole yards for a
  /// swim. Empty for time-only Genres and no distance.
  String _distanceText(double miles, [Sport? sport]) {
    final s = sport ?? _sport;
    if (!s.hasDistance || miles <= 0) return '';
    return s.unit == DistanceUnit.yards
        ? '${yardsFromMiles(miles)}'
        : formatMiles(miles, withUnit: false);
  }

  /// Switches the Genre. Venues it doesn't have, and numbers that belong to
  /// the old Genre (Tracks, incline, watts, laps...), are let go; nothing
  /// changes on a Show until it's saved.
  void _setSport(Sport g) {
    if (g == _sport) return;
    final miles = _distanceValue;
    setState(() {
      final old = _sport;
      _sport = g;
      final only = onlyVenue(g);
      if (only != null) _venue = only;
      if (old.unit != g.unit) {
        _distance.text = miles == null ? '' : _distanceText(miles, g);
        _loadedDistanceText = null;
      }
      if (!g.hasTracks || (old == Sport.ride) != (g == Sport.ride)) {
        _tracks = g.hasTracks
            ? [
                for (final t in _tracks)
                  g.hasIncline ? t : t.copyWith(inclinePercent: 0),
              ]
            : [];
        _savedMixId = null;
      }
      if (!g.hasIncline) _incline.clear();
      if (g != Sport.ride) {
        _watts.clear();
        _cadence.clear();
      }
      if (g != Sport.swim) {
        _laps.clear();
        _poolLength.clear();
        _stroke = null;
      }
      if (g != Sport.row) _strokeRate.clear();
      if (g != Sport.strength) _focus = null;
    });
  }

  /// A pool swim with laps and a pool length: distance is laps × length.
  bool get _poolAuto =>
      _sport == Sport.swim &&
      _venue == Venue.studio &&
      (int.tryParse(_laps.text.trim()) ?? 0) > 0 &&
      (int.tryParse(_poolLength.text.trim()) ?? 0) > 0;

  void _syncPoolDistance() {
    setState(() {
      if (!_poolAuto) return;
      final yd =
          int.parse(_laps.text.trim()) * int.parse(_poolLength.text.trim());
      _distance.text = '$yd';
    });
  }

  @override
  void dispose() {
    for (final c in [
      _sportName,
      _watts,
      _cadence,
      _laps,
      _poolLength,
      _strokeRate,
      _gym,
      _treadmill,
      _incline,
      _route,
      _elevation,
      _temp,
      _wind,
      _distance,
      _duration,
      _notes,
      _songNote,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// True when distance and duration come from the Tracks.
  bool get _autoTotals =>
      _venue == Venue.studio &&
      _sport.hasTracks &&
      _useTrackTotals &&
      _tracks.isNotEmpty;

  /// The Show's distance in miles, whatever unit the field is in. 0 for
  /// time-only Genres (and an Other with no distance); null when it can't be
  /// read.
  double? get _distanceValue {
    if (_autoTotals) return TrackTotals.of(_tracks).distanceMiles;
    if (!_sport.hasDistance) return 0;
    final text = _distance.text.trim();
    final existing = _existing;
    // Untouched: keep the exact miles saved (the field rounds them).
    if (existing != null &&
        text == _loadedDistanceText &&
        existing.sport.unit == _sport.unit) {
      return existing.distanceMiles;
    }
    if (text.isEmpty && _sport == Sport.other) return 0;
    final n = double.tryParse(text);
    if (n == null) return null;
    return _sport.unit == DistanceUnit.yards ? milesFromYards(n) : n;
  }

  int? get _durationValue => _autoTotals
      ? TrackTotals.of(_tracks).durationSeconds
      : parseDuration(_duration.text);

  void _setTracks(List<Track> tracks) {
    setState(() {
      _tracks = tracks;
      if (!_useTrackTotals || tracks.isEmpty) return;
      final t = TrackTotals.of(tracks);
      _distance.text = formatMiles(t.distanceMiles, withUnit: false);
      _duration.text = formatDuration(t.durationSeconds);
    });
  }

  void _applyMix(SavedMix mix) {
    setState(() {
      _savedMixId = mix.id;
      if (mix.gymName != null) _gym.text = mix.gymName!;
      if (mix.treadmillName != null) _treadmill.text = mix.treadmillName!;
      _useTrackTotals = true;
    });
    _setTracks([...mix.tracks]);
  }

  Future<void> _saveAsMix() async {
    final name = await showNameDialog(
      context,
      title: 'Save as a Mix',
      label: 'Mix name',
      initial: _gym.text,
    );
    if (name == null || name.isEmpty) return;
    final now = DateTime.now();
    final mix = SavedMix(
      id: const Uuid().v4(),
      name: name,
      gymName: _blankToNull(_gym.text),
      treadmillName: _blankToNull(_treadmill.text),
      tracks: [..._tracks],
      sport: _sport,
      createdAt: now,
      updatedAt: now,
    );
    await ref.read(savedMixRepositoryProvider).save(mix);
    if (!mounted) return;
    setState(() => _savedMixId = mix.id);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Saved Mix "$name" is ready.')));
  }

  Future<void> _addGear() async {
    final gear = await showGearDialog(
      context,
      genres: ref.read(yourGenresProvider),
      initialSports: [_sport],
    );
    if (gear == null) return;
    await ref.read(gearRepositoryProvider).save(gear);
    if (mounted) setState(() => _gearId = gear.id);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(
      () => _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      ),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (picked == null) return;
    setState(
      () => _date = DateTime(
        _date.year,
        _date.month,
        _date.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  String? _blankToNull(String s) => s.trim().isEmpty ? null : s.trim();
  double? _num(TextEditingController c) => double.tryParse(c.text.trim());
  int? _int(TextEditingController c) => int.tryParse(c.text.trim());

  Future<void> _save() async {
    final venue = _venue;
    if (venue == null) return;
    if (!_formKey.currentState!.validate()) return;
    if (venue == Venue.studio &&
        _sport.hasTracks &&
        _tracks.any((t) => t.durationSeconds == 0)) {
      _snack('One of the Tracks ends before it starts. Fix it to save.');
      return;
    }
    final distance = _distanceValue;
    final duration = _durationValue;
    // Time-only Genres (and an Other with no distance) need just the time.
    final needsDistance = _sport.hasDistance && _sport != Sport.other;
    if (distance == null ||
        (needsDistance && distance <= 0) ||
        duration == null ||
        duration <= 0) {
      _snack(
        needsDistance ? 'Add a distance and a duration.' : 'Add a duration.',
      );
      return;
    }
    setState(() => _saving = true);

    final now = DateTime.now();
    final picked = _pickedSong;
    final weather = Weather(
      tempF: _num(_temp),
      windMph: _num(_wind),
      conditions: _conditions,
    );
    final extras = ShowExtras(
      avgWatts: _int(_watts),
      cadence: _int(_cadence),
      laps: _int(_laps),
      poolLengthYd: _int(_poolLength),
      stroke: _stroke,
      strokeRate: _int(_strokeRate),
      strengthFocus: _focus,
    );

    final show = Show(
      id: _existing?.id ?? const Uuid().v4(),
      date: _date,
      venue: venue,
      workoutType: _workout,
      distanceMiles: distance,
      durationSeconds: duration,
      effort: _effort,
      feel: _feel,
      notes: _blankToNull(_notes.text),
      gearId: _gearId,
      song: picked == null
          ? null
          : SongOfTheShow(
              title: picked.title,
              artist: picked.artist,
              note: _blankToNull(_songNote.text),
              albumArtUrl: picked.albumArtUrl,
              spotifyUrl: picked.spotifyUrl,
              appleMusicUrl: picked.appleMusicUrl,
              previewUrl: picked.previewUrl,
              clipStartSeconds: picked.clipStartSeconds,
              clipLengthSeconds: picked.clipLengthSeconds,
            ),
      studio: venue == Venue.studio
          ? StudioDetails(
              gymName: _blankToNull(_gym.text),
              treadmillName: _blankToNull(_treadmill.text),
              savedMixId: _savedMixId,
              tracks: _tracks,
              useTrackTotals: _useTrackTotals,
              // With Tracks, each Track keeps its own incline.
              inclinePercent: _tracks.isEmpty ? _num(_incline) : null,
            )
          : null,
      live: venue == Venue.live
          ? LiveDetails(
              routeName: _blankToNull(_route.text),
              surface: _surface,
              elevationGainFt: _num(_elevation),
              weather: weather.isEmpty ? null : weather,
              gpxFileId: _existing?.live?.gpxFileId,
              gps: _gps,
            )
          : null,
      plannedShowId: _plannedShowId ?? _existing?.plannedShowId,
      healthWorkoutId: _existing?.healthWorkoutId,
      crewPrivate: _crewPrivate,
      sport: _sport,
      sportName: _sport == Sport.other ? _blankToNull(_sportName.text) : null,
      extras: extras.isEmpty ? null : extras,
      // Fields from a newer build go back as they came.
      unknownFields: _existing?.unknownFields ?? const {},
      createdAt: _existing?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      final repo = ref.read(showRepositoryProvider);
      await repo.save(show);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack('Could not save the Show: $e');
      }
      return;
    }
    if (_existing == null) {
      // Off the screen's lifetime: the form closes right away.
      final route = [
        for (final p in _recording?.points ?? <RecordedPoint>[]) p.fix,
      ];
      unawaited(ref.read(healthSaverProvider).save(show, route: route));
      if (_recording != null) {
        unawaited(ref.read(liveRecorderProvider.notifier).clear());
      }
    }
    if (!mounted) return;
    _snack(_existing == null ? 'Show booked.' : 'Show updated.');
    leaveScreen(context);
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
  );

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.showId != null;
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (isEdit && _existing == null) {
      return Scaffold(
        appBar: AppBar(leading: backButtonFor(context)),
        body: const Center(
          child: Text('That Show is no longer on the Setlist.'),
        ),
      );
    }
    final venue = _venue;
    // Your Genres, plus this Show's own when it's not one of them.
    final yours = ref.watch(yourGenresProvider);
    final genres = yours.contains(_sport) ? yours : [_sport, ...yours];
    return Scaffold(
      appBar: AppBar(
        leading: backButtonFor(context),
        title: Text(isEdit ? 'EDIT SHOW' : 'BOOK A SHOW'),
        actions: [
          if (venue != null)
            TextButton(
              onPressed: _saving ? null : _save,
              child: const Text(
                'Save',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
      body: venue == null
          ? _VenuePicker(
              sport: _sport,
              genres: genres,
              onGenre: _setSport,
              onPicked: (v) => setState(() => _venue = v),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  MaxWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _basics(venue, isEdit, genres),
                        const SizedBox(height: 12),
                        if (venue == Venue.studio) _studio() else _live(),
                        const SizedBox(height: 12),
                        _numbers(),
                        const SizedBox(height: 12),
                        _felt(),
                        const SizedBox(height: 12),
                        _gear(),
                        const SizedBox(height: 12),
                        _song(),
                        ?_crew(),
                        const SizedBox(height: 24),
                        Center(
                          child: StageButton(
                            label: isEdit ? 'Save changes' : 'Book it',
                            icon: Icons.mic,
                            onPressed: _saving ? null : _save,
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _basics(Venue venue, bool isEdit, List<Sport> genres) {
    return SectionCard(
      title: 'The Basics',
      // A Genre with one venue (a Hike, a Strength session) has no choice.
      trailing: isEdit || onlyVenue(_sport) != null
          ? VenueBadge(venue)
          : ActionChip(
              avatar: Icon(iconFor(venue), size: 16),
              label: Text(venue.label),
              onPressed: () => setState(() => _venue = null),
              tooltip: 'Change type',
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Runners with only Runs never see the Genre row.
          if (genres.length > 1) ...[
            const _Label('Genre'),
            GenreChips(genres: genres, selected: _sport, onSelected: _setSport),
            const SizedBox(height: 16),
          ],
          if (_sport == Sport.other) ...[
            TextFormField(
              controller: _sportName,
              decoration: const InputDecoration(
                labelText: 'What was it?',
                hintText: 'e.g. Pickleball',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 16),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text(formatShowDay(_date)),
              ),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(TimeOfDay.fromDateTime(_date).format(context)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _Label('Workout type'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in WorkoutType.values)
                ChoiceChip(
                  label: Text(w.label),
                  selected: _workout == w,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _workout = w),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// A Saved Mix fits a Show of its kind: treadmill Mixes for runs and
  /// walks, trainer Mixes for rides.
  bool _mixFits(SavedMix m) =>
      (m.sport == Sport.ride) == (_sport == Sport.ride);

  /// "Gym", or what the place is called for this Genre.
  String get _placeLabel => switch (_sport) {
    Sport.swim => 'Pool',
    Sport.yoga => 'Studio',
    _ => 'Gym',
  };

  /// The machine field: treadmill, trainer or rowing machine. Null when the
  /// Genre has none.
  String? get _machineLabel => switch (_sport) {
    Sport.run ||
    Sport.walk ||
    Sport.ride ||
    Sport.row => venueName(_sport, Venue.studio),
    _ => null,
  };

  Widget _studio() {
    final tracks = _sport.hasTracks;
    final mixes = tracks
        ? (ref.watch(savedMixesProvider).value ?? const <SavedMix>[])
              .where(_mixFits)
              .toList()
        : const <SavedMix>[];
    final machine = _machineLabel;
    final place = TextFormField(
      controller: _gym,
      decoration: InputDecoration(labelText: _placeLabel),
      textCapitalization: TextCapitalization.words,
    );
    return SectionCard(
      title: 'Studio Session',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mixes.isNotEmpty) ...[
            const _Label('Start from a Saved Mix'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in mixes)
                  ActionChip(
                    avatar: Icon(
                      _savedMixId == m.id ? Icons.check_circle : Icons.album,
                      size: 18,
                      color: StageColors.cyan,
                    ),
                    label: Text(m.name),
                    onPressed: () => _applyMix(m),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          if (machine == null)
            place
          else
            Row(
              children: [
                Expanded(child: place),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _treadmill,
                    decoration: InputDecoration(labelText: machine),
                    textCapitalization: TextCapitalization.words,
                  ),
                ),
              ],
            ),
          if (_sport.hasIncline && _tracks.isEmpty) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _incline,
              decoration: const InputDecoration(
                labelText: 'Incline',
                suffixText: '%',
                helperText: 'Changed it mid-run? Add Tracks below instead.',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return null;
                final n = double.tryParse(t);
                return n == null || n < 0 || n > StudioDetails.maxInclinePercent
                    ? '0 to 15%, e.g. 4.5'
                    : null;
              },
            ),
          ],
          if (tracks) ...[
            const SizedBox(height: 16),
            const _Label('Tracks'),
            TrackEditor(tracks: _tracks, onChanged: _setTracks, sport: _sport),
          ],
          if (tracks && _tracks.isNotEmpty) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _useTrackTotals,
              onChanged: (v) {
                setState(() => _useTrackTotals = v);
                if (v) _setTracks(_tracks);
              },
              title: const Text('Use Track totals for distance and time'),
              subtitle: Text(
                'Turn off to type what the '
                '${(machine ?? 'treadmill').toLowerCase()} screen said.',
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saveAsMix,
                icon: const Icon(Icons.library_add),
                label: const Text('Save these Tracks as a Mix'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Surface and elevation gain: on foot and on a bike.
  bool get _hasTerrain => switch (_sport) {
    Sport.run || Sport.walk || Sport.hike || Sport.ride => true,
    _ => false,
  };

  Widget _live() {
    final decimal = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))];
    final onWater = _sport == Sport.swim || _sport == Sport.row;
    return SectionCard(
      title: 'Live Show',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_gps != null && !_gps!.isEmpty) ...[
            RouteView(segments: trackSegments(_gps!), aspect: 16 / 9),
            const SizedBox(height: 12),
          ],
          TextFormField(
            controller: _route,
            decoration: InputDecoration(
              labelText: onWater ? 'Where' : 'Route',
              hintText: onWater ? 'e.g. Cedar Lake' : 'e.g. River Loop',
            ),
            textCapitalization: TextCapitalization.words,
          ),
          if (_hasTerrain) ...[
            const SizedBox(height: 12),
            const _Label('Surface'),
            SegmentedButton<Surface>(
              segments: [
                for (final s in Surface.values)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {_surface},
              onSelectionChanged: (v) => setState(() => _surface = v.first),
              showSelectedIcon: false,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _elevation,
              decoration: const InputDecoration(
                labelText: 'Elevation gain',
                suffixText: 'ft',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: decimal,
            ),
          ],
          const SizedBox(height: 16),
          const _Label('Weather'),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _temp,
                  decoration: const InputDecoration(
                    labelText: 'Temperature',
                    suffixText: '°F',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  inputFormatters: decimal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _wind,
                  decoration: const InputDecoration(
                    labelText: 'Wind',
                    suffixText: 'mph',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: decimal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in Conditions.values)
                ChoiceChip(
                  avatar: Icon(iconForConditions(c), size: 18),
                  label: Text(c.label),
                  selected: _conditions == c,
                  showCheckmark: false,
                  onSelected: (sel) =>
                      setState(() => _conditions = sel ? c : null),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _numbers() {
    final auto = _autoTotals;
    final pool = _poolAuto;
    final sport = _sport;
    final unit = sportDistanceUnit(sport);
    final miles = _distanceValue ?? 0;
    final seconds = _durationValue ?? 0;
    final numeric = [FilteringTextInputFormatter.digitsOnly];
    final duration = TextFormField(
      controller: _duration,
      enabled: !auto,
      decoration: const InputDecoration(
        labelText: 'Duration',
        hintText: 'h:mm:ss or mm:ss',
      ),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9:]'))],
      validator: (v) {
        if (auto) return null;
        final n = parseDuration(v ?? '');
        return n == null || n <= 0 ? 'e.g. 52:30' : null;
      },
    );
    Widget intField(
      TextEditingController c,
      String label, {
      String? suffix,
      ValueChanged<String>? onChanged,
    }) => TextFormField(
      controller: c,
      decoration: InputDecoration(labelText: label, suffixText: suffix),
      keyboardType: TextInputType.number,
      inputFormatters: numeric,
      onChanged: onChanged,
    );
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ],
    );
    final paceLabel = switch (sport.pace) {
      PaceStyle.mph => 'Speed',
      PaceStyle.per500Meters => 'Split',
      _ => 'Pace',
    };
    return SectionCard(
      title: 'The Numbers',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A pool swim counts laps first: they fill in the distance.
          if (sport == Sport.swim && _venue == Venue.studio) ...[
            pair(
              intField(
                _poolLength,
                'Pool length',
                suffix: 'yd',
                onChanged: (_) => _syncPoolDistance(),
              ),
              intField(_laps, 'Laps', onChanged: (_) => _syncPoolDistance()),
            ),
            const SizedBox(height: 12),
          ],
          if (unit == null)
            duration
          else
            pair(
              TextFormField(
                controller: _distance,
                enabled: !auto && !pool,
                decoration: InputDecoration(
                  labelText: sport == Sport.other
                      ? 'Distance (optional)'
                      : 'Distance',
                  suffixText: unit,
                ),
                keyboardType: TextInputType.numberWithOptions(
                  decimal: sport.unit != DistanceUnit.yards,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(
                      sport.unit == DistanceUnit.yards ? r'[0-9]' : r'[0-9.]',
                    ),
                  ),
                ],
                validator: (v) {
                  if (auto || pool) return null;
                  final t = (v ?? '').trim();
                  if (sport == Sport.other && t.isEmpty) return null;
                  if (_existing != null && t == _loadedDistanceText) {
                    return null;
                  }
                  final n = double.tryParse(t);
                  if (n != null && n > 0) return null;
                  return sport.unit == DistanceUnit.yards
                      ? 'Yards, e.g. 1650'
                      : 'Miles, e.g. 6.2';
                },
              ),
              duration,
            ),
          if (auto || pool)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                auto ? 'Filled in from your Tracks.' : 'Laps × pool length.',
                style: const TextStyle(
                  color: StageColors.textMuted,
                  fontSize: 13,
                ),
              ),
            ),
          if (sport == Sport.ride) ...[
            const SizedBox(height: 12),
            pair(
              intField(_watts, 'Avg power', suffix: 'W'),
              intField(_cadence, 'Cadence', suffix: 'rpm'),
            ),
          ],
          if (sport == Sport.row) ...[
            const SizedBox(height: 12),
            intField(_strokeRate, 'Stroke rate', suffix: 'spm'),
          ],
          if (sport == Sport.swim) ...[
            const SizedBox(height: 16),
            const _Label('Stroke'),
            _choiceRow<SwimStroke>(
              SwimStroke.values,
              _stroke,
              (s) => s.label,
              (s) => setState(() => _stroke = s),
            ),
          ],
          if (sport == Sport.strength) ...[
            const SizedBox(height: 16),
            const _Label('Focus'),
            _choiceRow<StrengthFocus>(
              StrengthFocus.values,
              _focus,
              (s) => s.label,
              (s) => setState(() => _focus = s),
            ),
          ],
          if (sport.pace != PaceStyle.none) ...[
            const SizedBox(height: 12),
            StatTile(
              label: paceLabel,
              value: sportPaceText(sport, miles, seconds) ?? '–',
              spokenValue: sport == Sport.run
                  ? null
                  : spokenSportPace(sport, miles, seconds) ?? 'not yet',
            ),
          ],
        ],
      ),
    );
  }

  /// One pick from a short list, or none: tap the picked one to clear it.
  Widget _choiceRow<T>(
    List<T> values,
    T? selected,
    String Function(T) label,
    ValueChanged<T?> onChanged,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final v in values)
        ChoiceChip(
          label: Text(label(v)),
          selected: selected == v,
          showCheckmark: false,
          onSelected: (sel) => onChanged(sel ? v : null),
        ),
    ],
  );

  Widget _felt() {
    return SectionCard(
      title: 'How It Felt',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const _Label('Effort'),
              const Spacer(),
              Text(
                '$_effort / 10',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(color: StageColors.amber),
              ),
            ],
          ),
          Slider(
            value: _effort.toDouble(),
            min: 1,
            max: 10,
            divisions: 9,
            label: '$_effort',
            onChanged: (v) => setState(() => _effort = v.round()),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final f in Feel.values)
                Semantics(
                  button: true,
                  selected: _feel == f,
                  label: f.label,
                  excludeSemantics: true,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _feel = f),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _feel == f
                              ? StageColors.text
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: FeelFace(f, size: 44, dim: _feel != f),
                    ),
                  ),
                ),
            ],
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _feel.label,
                style: const TextStyle(color: StageColors.textMuted),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _notes,
            decoration: const InputDecoration(labelText: 'Notes'),
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ),
    );
  }

  Widget _gear() {
    final all = ref.watch(gearListProvider).value ?? const <Gear>[];
    // Only Gear for this Genre. Retired Gear (or Gear for another Genre)
    // stays visible only if this Show already uses it.
    final options = all
        .where((g) => g.id == _gearId || (!g.retired && g.fits(_sport)))
        .toList();
    final selected = options.any((g) => g.id == _gearId) ? _gearId : null;
    return SectionCard(
      title: 'Gear',
      trailing: TextButton.icon(
        onPressed: _addGear,
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      child: options.isEmpty
          ? Text(
              _sport == Sport.run
                  ? 'No Gear yet. Add your shoes to track their miles.'
                  : 'No Gear for ${_sport.plural.toLowerCase()} yet. Add '
                        'some to track its miles.',
              style: const TextStyle(color: StageColors.textMuted),
            )
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('None'),
                  selected: selected == null,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _gearId = null),
                ),
                for (final g in options)
                  ChoiceChip(
                    label: Text(g.displayName),
                    selected: selected == g.id,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _gearId = g.id),
                  ),
              ],
            ),
    );
  }

  /// The "Keep off the Crew" switch, for runners in a Crew (and on any Show
  /// already kept off it).
  Widget? _crew() {
    final crew = ref.watch(crewControllerProvider);
    if (!_crewPrivate && (!crew.signedIn || crew.profile == null)) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SectionCard(
        title: 'The Crew',
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _crewPrivate,
          onChanged: (v) => setState(() => _crewPrivate = v),
          // The off state must read on the card (3:1): a grey outline and
          // thumb. The on state keeps the theme's Magenta Deep.
          trackOutlineColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? null
                : StageColors.textMuted,
          ),
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? null
                : StageColors.textMuted,
          ),
          secondary: Icon(
            _crewPrivate
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            color: StageColors.textMuted,
          ),
          title: const Text(
            'Keep off the Crew',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            crew.allActivityPending
                ? 'Your Crew sees only the Shows you shared. Turn this on to '
                      'keep this one to yourself either way.'
                : 'Your Crew sees every Show you log. Turn this on to keep '
                      'this one to yourself.',
          ),
        ),
      ),
    );
  }

  Future<void> _pickSong() async {
    final picked = await showSongPicker(context);
    if (picked != null && mounted) setState(() => _pickedSong = picked);
  }

  Widget _song() {
    final song = _pickedSong;
    return SectionCard(
      title: 'Song of the Show',
      trailing: const Icon(Icons.music_note, color: StageColors.amber),
      child: song == null
          ? Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _pickSong,
                icon: const Icon(Icons.search),
                label: const Text('Pick a song'),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        AlbumArt(
                          url: song.albumArtUrl,
                          size: 64,
                          title: song.title,
                          artist: song.artist,
                          // Titled beside it; a play button may cover it.
                          printTitle: false,
                        ),
                        if (song.hasClip) ClipPlayButton(song: song, size: 36),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: StageColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Change song',
                      onPressed: _pickSong,
                      icon: const Icon(Icons.swap_horiz),
                    ),
                    IconButton(
                      tooltip: 'Remove song',
                      onPressed: () => setState(() => _pickedSong = null),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _songNote,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'e.g. mile 9 second wind',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
              ],
            ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
        color: StageColors.textMuted,
      ),
    ),
  );
}

/// First step of a new Show: two big poster cards.
class _VenuePicker extends StatelessWidget {
  const _VenuePicker({
    required this.sport,
    required this.genres,
    required this.onGenre,
    required this.onPicked,
  });
  final Sport sport;
  final List<Sport> genres;
  final ValueChanged<Sport> onGenre;
  final ValueChanged<Venue> onPicked;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        MaxWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Runners with only Runs see the two cards, as before Genres.
              if (genres.length > 1) ...[
                GenreChips(
                  genres: genres,
                  selected: sport,
                  onSelected: onGenre,
                ),
                const SizedBox(height: 20),
              ],
              Text(
                "WHAT KIND OF SHOW?",
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 16),
              for (final v in Venue.values) ...[
                _VenueCard(
                  venue: v,
                  blurb: venueBlurb(sport, v),
                  onTap: () => onPicked(v),
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _VenueCard extends StatelessWidget {
  const _VenueCard({
    required this.venue,
    required this.blurb,
    required this.onTap,
  });
  final Venue venue;
  final String blurb;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // A flat poster with the venue mark down its edge and on its icon.
    return Material(
      color: StageColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: StageColors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        foregroundPainter: EdgeMarkPainter(markFor(venue)),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                Icon(iconFor(venue), size: 56, color: markFor(venue)),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        venue.label.toUpperCase(),
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        blurb,
                        style: const TextStyle(
                          color: StageColors.textMuted,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
