/// The Tour builder for every Genre but running: Walk, Hike, Ride, Swim,
/// Row, Triathlon and the Residencies (Strength, HIIT, Yoga). Rules only, no
/// Flutter, covered by test/tour_genres_test.dart.
///
/// It keeps the running builder's shape (lib/logic/tour_builder.dart):
/// Rehearsals, On the Road, Headline Leg and Soundcheck; a Rest Stop every
/// 4th week; weekly volume up at most 10% a week; mostly easy, with one
/// quality session a week once the base is built; the top Headliner a set
/// number of weeks before Opening Night, then a taper. Running Tours never
/// come through here.
///
/// Every distance is miles, like the rest of the app; swims and rows are
/// rounded to whole 50 yd and 500 m.
library;

import 'dart:math' as math;

import '../models/enums.dart';
import '../models/sport.dart';
import '../models/tour.dart';
import '../models/track.dart';
import 'show_math.dart';
import 'sport_format.dart';
import 'tour_builder.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

const double _metersPerMile = kMetersPerMile;
double _m(double meters) => meters / _metersPerMile;
double _yd(double yards) => yards / kYardsPerMile;

// ---------------------------------------------------------------------------
// Rules
// ---------------------------------------------------------------------------

/// The plan rules for one Tour type and event. Volumes are in the Tour's
/// units: miles for distance Genres (swims too), minutes for a triathlon
/// or a Residency.
class GenreRules {
  const GenreRules({
    required this.minWeeks,
    required this.shortWeeks,
    required this.idealMinWeeks,
    required this.maxWeeks,
    required this.suggestWeeks,
    required this.peakGap,
    this.headlinerShare = 1,
  });

  /// Shortest Tour the builder makes at all.
  final int minWeeks;

  /// Under this, warn that Opening Night is too soon.
  final int shortWeeks;
  final int idealMinWeeks;
  final int maxWeeks;
  final int suggestWeeks;

  /// Weeks from the top Headliner to the last week.
  final int peakGap;

  /// The top Headliner as a share of the event (the long piece for swims
  /// and rows).
  final double headlinerShare;

  int taperWeeks(int weeks) => peakGap >= 3 ? (weeks >= 18 ? 3 : 2) : peakGap;
}

GenreRules genreRulesFor(TourSport sport, TourEvent? event) {
  if (sport.isResidency) {
    return const GenreRules(
      minWeeks: 4,
      shortWeeks: 4,
      idealMinWeeks: 4,
      maxWeeks: 12,
      suggestWeeks: 8,
      peakGap: 1,
    );
  }
  final e = event ?? sport.events.first;
  if (e.raceDistance != null) {
    // Walks share running's lengths and timing.
    final r = rulesFor(e.raceDistance!);
    return GenreRules(
      minWeeks: r.minWeeks,
      shortWeeks: r.shortWeeks,
      idealMinWeeks: r.idealMinWeeks,
      maxWeeks: r.maxWeeks,
      suggestWeeks: r.suggestWeeks,
      peakGap: r.peakGap,
    );
  }
  return switch (e) {
    TourEvent.bigHike => const GenreRules(
      minWeeks: 4,
      shortWeeks: 6,
      idealMinWeeks: 8,
      maxWeeks: 16,
      suggestWeeks: 12,
      peakGap: 3,
      headlinerShare: 0.75,
    ),
    TourEvent.ride25 => const GenreRules(
      minWeeks: 4,
      shortWeeks: 6,
      idealMinWeeks: 8,
      maxWeeks: 12,
      suggestWeeks: 10,
      peakGap: 2,
      headlinerShare: 0.8,
    ),
    TourEvent.halfCentury => const GenreRules(
      minWeeks: 5,
      shortWeeks: 7,
      idealMinWeeks: 8,
      maxWeeks: 14,
      suggestWeeks: 12,
      peakGap: 2,
      headlinerShare: 0.8,
    ),
    TourEvent.metricCentury => const GenreRules(
      minWeeks: 6,
      shortWeeks: 8,
      idealMinWeeks: 10,
      maxWeeks: 16,
      suggestWeeks: 12,
      peakGap: 2,
      headlinerShare: 0.8,
    ),
    TourEvent.century => const GenreRules(
      minWeeks: 6,
      shortWeeks: 10,
      idealMinWeeks: 12,
      maxWeeks: 16,
      suggestWeeks: 14,
      peakGap: 3,
      headlinerShare: 0.75,
    ),
    TourEvent.swim500 => const GenreRules(
      minWeeks: 4,
      shortWeeks: 6,
      idealMinWeeks: 8,
      maxWeeks: 10,
      suggestWeeks: 8,
      peakGap: 1,
    ),
    TourEvent.swimMile => const GenreRules(
      minWeeks: 5,
      shortWeeks: 7,
      idealMinWeeks: 8,
      maxWeeks: 12,
      suggestWeeks: 10,
      peakGap: 1,
    ),
    TourEvent.swimOpenWater => const GenreRules(
      minWeeks: 6,
      shortWeeks: 8,
      idealMinWeeks: 10,
      maxWeeks: 14,
      suggestWeeks: 12,
      peakGap: 2,
      headlinerShare: 0.9,
    ),
    TourEvent.row2k => const GenreRules(
      minWeeks: 4,
      shortWeeks: 6,
      idealMinWeeks: 8,
      maxWeeks: 10,
      suggestWeeks: 8,
      peakGap: 1,
      headlinerShare: 1.1,
    ),
    TourEvent.row5k => const GenreRules(
      minWeeks: 4,
      shortWeeks: 6,
      idealMinWeeks: 8,
      maxWeeks: 12,
      suggestWeeks: 10,
      peakGap: 1,
      headlinerShare: 1.1,
    ),
    TourEvent.rowHalf => const GenreRules(
      minWeeks: 6,
      shortWeeks: 8,
      idealMinWeeks: 10,
      maxWeeks: 14,
      suggestWeeks: 12,
      peakGap: 2,
    ),
    TourEvent.triSprint => const GenreRules(
      minWeeks: 6,
      shortWeeks: 8,
      idealMinWeeks: 12,
      maxWeeks: 16,
      suggestWeeks: 12,
      peakGap: 2,
    ),
    TourEvent.triOlympic => const GenreRules(
      minWeeks: 8,
      shortWeeks: 10,
      idealMinWeeks: 12,
      maxWeeks: 20,
      suggestWeeks: 16,
      peakGap: 2,
    ),
    TourEvent.tri703 => const GenreRules(
      minWeeks: 10,
      shortWeeks: 14,
      idealMinWeeks: 16,
      maxWeeks: 24,
      suggestWeeks: 20,
      peakGap: 3,
    ),
    _ => const GenreRules(
      minWeeks: 14,
      shortWeeks: 20,
      idealMinWeeks: 24,
      maxWeeks: 30,
      suggestWeeks: 26,
      peakGap: 3,
    ),
  };
}

/// Swims and rows wrap the Headliner's long piece in a warm-up and a
/// cool-down: 200 + 100 yd in the pool, 1,000 + 500 m on the rower.
double headlinerWrapMiles(Sport s) => switch (s) {
  Sport.swim => _yd(300),
  Sport.row => _m(1500),
  _ => 0,
};

/// Shortest session worth planning, in the Tour's units.
double _minSession(Sport s, {bool minutes = false}) {
  if (minutes) {
    return switch (s) {
      Sport.ride => 30,
      _ => 20,
    };
  }
  return switch (s) {
    Sport.walk => 1.5,
    Sport.hike => 2,
    Sport.ride => 8,
    Sport.swim => _yd(600),
    Sport.row => _m(3000),
    _ => 2,
  };
}

/// Rounds a distance to what each Genre plans in: half miles on foot,
/// whole miles on a bike, 50 yd in the water, 500 m on the rower.
double roundFor(Sport s, double miles) => switch (s) {
  Sport.ride => miles.roundToDouble(),
  Sport.swim => _yd((yardsFromMiles(miles) / 50).round() * 50.0),
  Sport.row => _m((miles * _metersPerMile / 500).round() * 500.0),
  _ => (miles * 2).round() / 2,
};

double _round5(double minutes) => (minutes / 5).round() * 5.0;

// ---------------------------------------------------------------------------
// Paces (seconds per mile, whatever the Genre shows)
// ---------------------------------------------------------------------------

TourPaces _paces({
  required double easyFast,
  required double easySlow,
  required double tempo,
  required double interval,
  required double race,
  required double raceMiles,
  required String source,
}) => TourPaces(
  predictedMarathonSeconds: (race * raceMiles).round(),
  marathon: race,
  easySlow: easySlow,
  easyFast: easyFast,
  tempo: tempo,
  interval: interval,
  source: source,
  race: race,
  raceMiles: raceMiles,
);

/// Walk and Hike: from the usual pace.
TourPaces? footPaces(TourSport sport, double? pace, double eventMiles) {
  if (pace == null || pace <= 0) return null;
  final hike = sport == TourSport.hike;
  return _paces(
    easyFast: pace,
    easySlow: pace + 60,
    tempo: hike ? pace : pace - 60,
    interval: hike ? pace : pace - 90,
    race: hike ? pace + 30 : pace - (eventMiles > 10 ? 15 : 30),
    raceMiles: eventMiles,
    source: hike ? 'hikePace' : 'walkPace',
  );
}

/// Ride: from a recent average speed.
TourPaces? ridePaces(double? mph, double eventMiles) {
  if (mph == null || mph <= 0) return null;
  double p(double x) => 3600 / (mph * x);
  final raceShare = eventMiles >= 90
      ? 0.92
      : eventMiles >= 60
      ? 0.97
      : eventMiles >= 40
      ? 1.0
      : 1.05;
  return _paces(
    easyFast: p(0.95),
    easySlow: p(0.85),
    tempo: p(1.08),
    interval: p(1.2),
    race: p(raceShare),
    raceMiles: eventMiles,
    source: 'rideMph',
  );
}

/// Swim: from a 500 yd test, as seconds per 100 yd.
TourPaces? swimPaces(int? test500, double eventMiles) {
  if (test500 == null || test500 <= 0) return null;
  final per100 = test500 / 5;
  const k = kYardsPerMile / 100; // 100 yd lengths in a mile
  final raceAdd = eventMiles >= 2
      ? 8
      : eventMiles >= 0.9
      ? 4
      : 0;
  return _paces(
    easyFast: (per100 + 8) * k,
    easySlow: (per100 + 15) * k,
    tempo: (per100 + 2) * k,
    interval: (per100 - 2) * k,
    race: (per100 + raceAdd) * k,
    raceMiles: eventMiles,
    source: 'swimTest',
  );
}

/// Row: from the 2K split (seconds per 500 m). Longer races use Paul's law:
/// 5 seconds slower per 500 m each time the distance doubles.
TourPaces? rowPaces(double? split2k, double eventMiles) {
  if (split2k == null || split2k <= 0) return null;
  const k = kMetersPerMile / 500;
  final meters = eventMiles * _metersPerMile;
  final race = split2k + 5 * (math.log(meters / 2000) / math.ln2);
  return _paces(
    easyFast: (split2k + 18) * k,
    easySlow: (split2k + 24) * k,
    tempo: (split2k + 10) * k,
    interval: split2k * k,
    race: race * k,
    raceMiles: eventMiles,
    source: 'rowSplit',
  );
}

/// The run leg of a triathlon, from a recent race or the usual easy pace.
TourPaces? triRunPaces(TourSetup s, double runMiles) {
  final race = s.recentRace;
  if (race != null) {
    return pacesFromMarathon(
      predictMarathonSeconds(race),
      'recentRace',
      raceMiles: runMiles,
    );
  }
  final easy = s.easyPaceSecondsPerMile;
  if (easy != null && easy > 0) {
    return pacesFromMarathon(
      (math.max(easy - 75, 240.0) * kMarathonMiles).round(),
      'easyPace',
      raceMiles: runMiles,
    );
  }
  return null;
}

/// Every pace on a Genre Tour [share] quicker (0.03 = 3% faster).
TourPaces fasterGenrePaces(TourPaces p, double share) {
  final f = 1 - share;
  return TourPaces(
    predictedMarathonSeconds: (p.predictedMarathonSeconds * f).round(),
    marathon: p.marathon * f,
    easySlow: p.easySlow * f,
    easyFast: p.easyFast * f,
    tempo: p.tempo * f,
    interval: p.interval * f,
    source: p.source,
    race: p.race * f,
    raceMiles: p.raceMiles,
  );
}

/// Paces the builder falls back to for planning time when a triathlete
/// skipped a test: 2:30 /100 yd, 14 mph, 11:00 /mi.
double _defaultEasyPace(Sport s) => switch (s) {
  Sport.swim => 150 * kYardsPerMile / 100,
  Sport.ride => 3600 / 14,
  _ => 660,
};

// ---------------------------------------------------------------------------
// Sessions
// ---------------------------------------------------------------------------

enum _Effort { easy, jog, race, tempo, interval }

class _Seg {
  const _Seg(this.miles, this.effort);
  final double miles;
  final _Effort effort;
}

double _paceOf(_Effort e, TourPaces p) => switch (e) {
  _Effort.easy => p.easy,
  _Effort.jog => p.easySlow,
  _Effort.race => p.race,
  _Effort.tempo => p.tempo,
  _Effort.interval => p.interval,
};

String _amount(Sport s, double miles) {
  if (s == Sport.row) {
    return '${_thousands((miles * _metersPerMile / 100).round() * 100)} m';
  }
  if (s == Sport.swim) return '${_thousands(yardsFromMiles(miles))} yd';
  return formatMiles(miles);
}

String _yards(double miles) => _thousands(yardsFromMiles(miles));

String _thousands(int n) {
  final s = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

String _paceText(Sport s, double secondsPerMile) =>
    sportPaceText(s, 1, secondsPerMile.round()) ?? '';

/// A pool set list that adds up to [miles]: "Warm-up 200, 8 x 50,
/// cool-down 100".
String swimSetList(double miles, {String kind = 'easy', TourPaces? paces}) {
  final total = yardsFromMiles(miles);
  final warm = total >= 1500 ? 300 : 200;
  final cool = total >= 2500 ? 200 : 100;
  final main = math.max(0, total - warm - cool);
  final parts = <String>['Warm-up $warm'];
  if (kind == 'long') {
    parts.add('${_thousands(main)} continuous');
  } else {
    final rep = kind == 'threshold'
        ? 100
        : main <= 600
        ? 50
        : main <= 2000
        ? 100
        : 200;
    final n = main ~/ rep;
    final left = main - n * rep;
    final at = kind == 'threshold' && paces != null
        ? ' at ${_paceText(Sport.swim, paces.tempo)}, 15 s rest'
        : kind == 'threshold'
        ? ' hard, 15 s rest'
        : '';
    if (n > 0) parts.add('$n x $rep$at');
    if (left > 0) parts.add('$left easy');
  }
  parts.add('cool-down $cool');
  return parts.join(', ');
}

/// One planned session before it gets a date and an id.
class _Session {
  _Session(
    this.sport,
    this.type,
    this.title,
    this.segments,
    this.detail, {
    this.minutes,
    this.climbFeet,
    this.medley = false,
  });

  final Sport sport;
  final WorkoutType type;
  final String title;
  final List<_Seg> segments;
  final String? detail;

  /// Time-only sessions (Residencies).
  final double? minutes;
  final int? climbFeet;
  final bool medley;

  double get miles => segments.fold(0.0, (s, x) => s + x.miles);

  _Effort get mainEffort {
    if (segments.isEmpty) return _Effort.easy;
    var best = segments.first;
    for (final s in segments) {
      if (s.miles > best.miles) best = s;
    }
    return best.effort;
  }
}

/// What a Residency session is called and how it goes.
({String title, String detail}) _residencyWords(
  Sport s,
  WorkoutType type,
  bool closing,
) {
  if (closing) {
    return (
      title: 'Closing Night',
      detail: switch (s) {
        Sport.strength =>
          'Your best set of the Residency: the lifts you have built, at a '
              'weight that feels strong, not a max. Take a bow.',
        Sport.hiit =>
          'Your favorite circuit from the Residency, all out for the last '
              'round. Take a bow.',
        _ =>
          'Your favorite flow from the Residency, start to finish. Take a '
              'bow.',
      },
    );
  }
  return switch ((s, type)) {
    (Sport.strength, WorkoutType.long) => (
      title: 'Headliner',
      detail: 'Full body. Every main lift, steady rests, good form first.',
    ),
    (Sport.strength, WorkoutType.tempo || WorkoutType.intervals) => (
      title: 'Heavy set',
      detail:
          'Fewer reps at a heavier weight. Stop each set with 1 or 2 reps '
          'in the tank.',
    ),
    (Sport.strength, _) => (
      title: 'Strength',
      detail:
          'Moderate weights, smooth reps. Leave feeling better than you '
          'came in.',
    ),
    (Sport.hiit, WorkoutType.long) => (
      title: 'Headliner',
      detail:
          'A longer circuit: 40 s on, 20 s off, with a full minute '
          'between rounds.',
    ),
    (Sport.hiit, WorkoutType.tempo || WorkoutType.intervals) => (
      title: 'Hard intervals',
      detail: 'Short and sharp: 30 s all out, 30 s easy. Warm up well first.',
    ),
    (Sport.hiit, _) => (
      title: 'HIIT',
      detail:
          'Steady circuit, 30 s on and 30 s off. Should feel '
          'challenging, not frantic.',
    ),
    (_, WorkoutType.long) => (
      title: 'Headliner',
      detail: 'A long, unhurried flow with time in each pose.',
    ),
    (_, WorkoutType.tempo || WorkoutType.intervals) => (
      title: 'Power flow',
      detail: 'A stronger flow: longer holds and more standing work.',
    ),
    _ => (
      title: 'Yoga',
      detail: 'An easy flow. Breathe first, stretch second.',
    ),
  };
}

_Session _residencySession(
  Sport s,
  WorkoutType type,
  double minutes, {
  bool closing = false,
}) {
  final w = _residencyWords(s, type, closing);
  return _Session(
    s,
    closing ? WorkoutType.race : type,
    w.title,
    const [],
    w.detail,
    minutes: _round5(minutes),
  );
}

/// An easy (or recovery) session of [miles].
_Session _easy(Sport s, double miles, {String? detail, int? climb}) {
  final title = switch (s) {
    Sport.swim => 'Easy swim',
    Sport.ride => 'Easy ride',
    Sport.row => 'Steady row',
    Sport.hike => 'Hike',
    Sport.walk => 'Easy walk',
    _ => 'Easy',
  };
  return _Session(
    s,
    WorkoutType.easy,
    title,
    [_Seg(miles, _Effort.easy)],
    detail ??
        switch (s) {
          Sport.ride => 'Steady, chatty effort. Spin a light gear.',
          Sport.row => 'Long and easy at a low rate, around 18 to 20.',
          Sport.hike => 'Comfortable pace. Practice with your pack.',
          Sport.walk => 'Conversational effort, tall and relaxed.',
          Sport.swim => 'Relaxed, long strokes.',
          _ => 'Conversational effort.',
        },
    climbFeet: climb,
  );
}

/// The week's longest session. Swims and rows hold a long piece inside a
/// warm-up and cool-down.
_Session _headliner(Sport s, double miles, {int? climb}) {
  final wrap = headlinerWrapMiles(s);
  final piece = miles - wrap;
  return _Session(
    s,
    WorkoutType.long,
    'Headliner',
    [_Seg(miles, _Effort.easy)],
    switch (s) {
      Sport.swim =>
        'Warm-up 200, ${_yards(piece)} continuous, cool-down 100. '
            'Settle into your Opening Night rhythm.',
      Sport.row =>
        '1,000 m easy, ${_amount(s, piece)} steady at a rate of 20 to 22, '
            '500 m easy.',
      Sport.ride =>
        'Steady and easy the whole way. Eat and drink every 20 minutes.',
      Sport.hike =>
        'Your long hike. Carry what you will carry on the day, and practice '
            'eating on the move.',
      _ => 'Steady and easy the whole way. Practice your fueling.',
    },
    climbFeet: climb,
  );
}

_Session _quality(Sport s, WorkoutType q, double miles, TourPaces? p) {
  final tempo = q == WorkoutType.tempo;
  switch (s) {
    case Sport.swim:
      return _Session(s, q, 'Threshold set', [
        _Seg(miles, _Effort.tempo),
      ], swimSetList(miles, kind: 'threshold', paces: p));
    case Sport.row:
      final warm = _m(1500);
      final main = math.max(_m(1000), miles - warm);
      return _Session(
        s,
        q,
        tempo ? 'Tempo pieces' : 'Pieces at 2K pace',
        [
          _Seg(warm, _Effort.easy),
          _Seg(main, tempo ? _Effort.tempo : _Effort.interval),
        ],
        tempo
            ? '1,000 m easy, ${_amount(s, main)} as 3 pieces at tempo with '
                  '2 min easy between, 500 m easy.'
            : '1,000 m easy, ${_amount(s, main)} as 500 m pieces at 2K '
                  'pace with 2 min easy between, 500 m easy.',
      );
    case Sport.ride:
      final warm = miles * 0.25;
      final cool = miles * 0.15;
      final main = miles - warm - cool;
      return _Session(
        s,
        q,
        tempo ? 'Tempo ride' : 'Interval ride',
        [
          _Seg(warm, _Effort.easy),
          _Seg(main, tempo ? _Effort.tempo : _Effort.interval),
          _Seg(cool, _Effort.easy),
        ],
        tempo
            ? 'Warm up, then ${formatMiles(main)} at a strong, steady '
                  'effort you could hold for an hour. Spin easy to finish.'
            : 'Warm up, then 5 x 4 min hard with 3 min easy spinning '
                  'between. Spin easy to finish.',
      );
    case Sport.hike:
      return _Session(
        s,
        q,
        'Hill repeats',
        [_Seg(miles, _Effort.tempo)],
        'Find a steep hill or stairs: 6 x 3 min climbing strong, easy back '
            'down. Carry your pack.',
      );
    default:
      // Walk.
      if (tempo) {
        final main = math.max(0.5, miles - 1);
        return _Session(s, q, 'Brisk walk', [
          const _Seg(0.5, _Effort.easy),
          _Seg(main, _Effort.tempo),
          const _Seg(0.5, _Effort.easy),
        ], '0.5 mi easy, ${formatMiles(main)} brisk, 0.5 mi easy.');
      }
      final reps = ((miles - 1) / 0.5).floor().clamp(3, 8);
      return _Session(
        s,
        q,
        'Brisk intervals',
        [
          const _Seg(0.5, _Effort.easy),
          for (var i = 0; i < reps; i++) ...[
            const _Seg(0.25, _Effort.interval),
            const _Seg(0.25, _Effort.jog),
          ],
          const _Seg(0.5, _Effort.easy),
        ],
        '0.5 mi easy, $reps x 0.25 mi as brisk as you can walk with 0.25 mi '
            'easy between, 0.5 mi easy.',
      );
  }
}

_Session _openingNight(Sport s, TourEvent? event, double miles, {int? climb}) =>
    _Session(
      s,
      WorkoutType.race,
      'Opening Night',
      [_Seg(miles, _Effort.race)],
      switch (s) {
        Sport.swim =>
          'Start easy for the first 100 and find your rhythm. Enjoy the show.',
        Sport.row =>
          'Go out a touch under race pace, settle by 500 m, empty the tank '
              'in the last 500. Enjoy the show.',
        Sport.ride =>
          'Start easy, eat early and often, and save something for the last '
              'hour. Enjoy the show.',
        Sport.hike =>
          'Start early, go steady on the climbs and eat before you are '
              'hungry. Enjoy the show.',
        _ =>
          'Start a touch slower than goal pace and finish strong. Enjoy the '
              'show.',
      },
      climbFeet: climb,
    );

/// Trainer or treadmill program for a Studio Session, plus expected time.
({List<Track> tracks, int? seconds}) _program(
  _Session w,
  TourPaces? paces,
  Venue venue,
) {
  if (w.minutes != null) {
    return (tracks: const [], seconds: (w.minutes! * 60).round());
  }
  if (paces == null) return (tracks: const [], seconds: null);
  final machine = venue == Venue.studio && w.sport.hasTracks;
  final tracks = <Track>[];
  var clock = 0;
  for (final s in w.segments) {
    final pace = _paceOf(s.effort, paces);
    if (machine) {
      final mph = studioMphFor(pace);
      final secs = (s.miles / mph * 3600 / 5).round() * 5;
      if (tracks.isNotEmpty && tracks.last.speedMph == mph) {
        final last = tracks.removeLast();
        tracks.add(last.copyWith(endSeconds: last.endSeconds + secs));
      } else {
        tracks.add(
          Track(
            startSeconds: clock,
            endSeconds: clock + secs,
            speedMph: mph,
            // Treadmills get the 1% that makes up for no wind; a trainer
            // has no incline.
            inclinePercent: w.sport.hasIncline ? kStudioInclinePercent : 0,
          ),
        );
      }
      clock += secs;
    } else {
      clock += (s.miles * pace).round();
    }
  }
  // Naismith: half an hour for every 1,000 ft of climb.
  final climb = w.climbFeet;
  if (climb != null && climb > 0) clock += (climb / 1000 * 1800).round();
  return (tracks: tracks, seconds: clock);
}

// ---------------------------------------------------------------------------
// Week targets
// ---------------------------------------------------------------------------

/// One Genre's build-up on the Tour (one per triathlon leg).
class _Leg {
  _Leg({
    required this.sport,
    required this.startVol,
    required this.peakVol,
    required this.startLong,
    required this.peakLong,
  });

  final Sport sport;
  final double startVol;
  final double peakVol;
  final double startLong;
  final double peakLong;
}

class _LegTarget {
  _LegTarget(this.vol, this.long);
  final double vol;
  final double long;
}

class _GWeek {
  _GWeek(this.phase, this.rest, this.quality, this.legs);
  final TourPhase phase;
  final bool rest;
  final WorkoutType? quality;
  final Map<Sport, _LegTarget> legs;
}

/// Phases, volume, Headliners and Rest Stops for every week, the same way
/// the running builder does it. [maxRatio] is the weekly growth cap (1.10).
List<_GWeek> _targets({
  required int weeks,
  required GenreRules rules,
  required List<_Leg> legs,
  required double maxRatio,
  required List<TourCheck> checks,
  required String Function(double) volumeText,
  bool residency = false,
}) {
  final peakIdx = weeks - 1 - rules.peakGap;
  final taperWeeks = rules.taperWeeks(weeks);
  final buildCount = peakIdx + 1;
  final rehearsalsEnd = math.max(1, (buildCount * 0.3).round());
  final onTheRoadEnd = math.max(rehearsalsEnd + 1, (buildCount * 0.65).round());

  bool isRest(int i) => i > 0 && i < peakIdx && i % 4 == 3;
  final ramp = [
    for (var i = 0; i <= peakIdx; i++)
      if (!isRest(i)) i,
  ];
  final n = ramp.length;

  final ratios = <Sport, double>{};
  final steps = <Sport, double>{};
  for (final l in legs) {
    ratios[l.sport] = n <= 1
        ? 1.0
        : math
              .min(maxRatio, math.pow(l.peakVol / l.startVol, 1 / (n - 1)))
              .toDouble();
    // The Headliner grows evenly, at most 12% of its peak a week (a
    // Residency's no faster than its weekly cap).
    steps[l.sport] = n <= 1
        ? 0.0
        : math.min(
            residency ? l.startLong * (maxRatio - 1) : l.peakLong * 0.12,
            (l.peakLong - l.startLong) / (n - 1),
          );
  }
  final peaks = {
    for (final l in legs)
      l.sport: (
        vol: l.startVol * math.pow(ratios[l.sport]!, n - 1),
        long: l.startLong + steps[l.sport]! * (n - 1),
      ),
  };
  final main = legs.first;
  if (peaks[main.sport]!.long < main.peakLong * 0.95) {
    checks.add(
      TourCheck(
        'Shorter Headliners',
        'There is only time to build the Headliner to '
            '${volumeText(peaks[main.sport]!.long)} safely, not the usual '
            '${volumeText(main.peakLong)}.',
      ),
    );
  }
  final totalPeak = peaks.values.fold(0.0, (a, p) => a + p.vol);
  final totalGoal = legs.fold(0.0, (a, l) => a + l.peakVol);
  if (totalPeak < totalGoal * 0.9) {
    checks.add(
      TourCheck(
        residency ? 'A gentle build' : 'Lower peak volume',
        'Keeping increases to ${((maxRatio - 1) * 100).round()}% a week, '
        'weeks top out near ${volumeText(totalPeak)}.',
      ),
    );
  }

  final out = <_GWeek>[];
  final last = {
    for (final l in legs) l.sport: _LegTarget(l.startVol, l.startLong),
  };
  var k = 0;
  for (var i = 0; i < weeks; i++) {
    final fromEnd = weeks - 1 - i;
    if (i <= peakIdx) {
      final phase = i < rehearsalsEnd
          ? TourPhase.rehearsals
          : i < onTheRoadEnd
          ? TourPhase.onTheRoad
          : TourPhase.headlineLeg;
      if (isRest(i)) {
        out.add(
          _GWeek(phase, true, null, {
            for (final l in legs)
              l.sport: _LegTarget(
                last[l.sport]!.vol * 0.75,
                last[l.sport]!.long * 0.7,
              ),
          }),
        );
      } else {
        for (final l in legs) {
          last[l.sport] = _LegTarget(
            l.startVol * math.pow(ratios[l.sport]!, k),
            l.startLong + steps[l.sport]! * k,
          );
        }
        k++;
        out.add(
          _GWeek(phase, false, switch (phase) {
            TourPhase.rehearsals => null,
            TourPhase.onTheRoad => WorkoutType.tempo,
            _ => WorkoutType.intervals,
          }, Map.of(last)),
        );
      }
    } else if (fromEnd < taperWeeks) {
      final share = residency
          ? 0.8
          : fromEnd == 2
          ? 0.75
          : taperWeeks == 1
          ? 0.6
          : 0.55;
      final longShare = fromEnd == 2 ? 0.65 : 0.45;
      out.add(
        _GWeek(
          TourPhase.soundcheck,
          false,
          fromEnd == 0 ? null : WorkoutType.tempo,
          {
            for (final l in legs)
              l.sport: _LegTarget(
                peaks[l.sport]!.vol * share,
                peaks[l.sport]!.long * longShare,
              ),
          },
        ),
      );
    } else {
      out.add(
        _GWeek(TourPhase.headlineLeg, false, WorkoutType.intervals, {
          for (final l in legs)
            l.sport: _LegTarget(
              peaks[l.sport]!.vol * 0.85,
              peaks[l.sport]!.long * 0.7,
            ),
        }),
      );
    }
  }
  return out;
}

/// Days after the Headliner that each session lands on, by sessions a week.
const Map<int, List<int>> _dayOffsets = {
  1: [0],
  2: [0, 3],
  3: [0, 2, 4],
  4: [0, 2, 4, 5],
  5: [0, 2, 3, 4, 6],
  6: [0, 1, 2, 3, 4, 6],
};

/// Triathlon slots by days a week: (day after the long ride, slot).
/// Long ride and long run always land on different days.
const Map<int, List<(int, String)>> _triSlots = {
  3: [(0, 'longRide'), (2, 'swimA'), (2, 'longRun'), (4, 'swimB'), (4, 'ride')],
  4: [
    (0, 'longRide'),
    (1, 'longRun'),
    (3, 'swimA'),
    (3, 'run'),
    (5, 'swimB'),
    (5, 'ride'),
  ],
  5: [
    (0, 'longRide'),
    (1, 'longRun'),
    (2, 'swimA'),
    (3, 'run'),
    (5, 'swimB'),
    (5, 'ride'),
  ],
  6: [
    (0, 'longRide'),
    (1, 'longRun'),
    (2, 'swimA'),
    (3, 'run'),
    (4, 'swimB'),
    (5, 'ride'),
  ],
};

// ---------------------------------------------------------------------------
// The builder
// ---------------------------------------------------------------------------

class GenreTourBuilder {
  GenreTourBuilder(this._newId);
  final String Function() _newId;

  TourBuild build(TourSetup setup, {required DateTime today}) {
    final sport = setup.sport;
    final event = sport.isResidency
        ? null
        : (setup.event ?? sport.events.first);
    final rules = genreRulesFor(sport, event);
    final now = _day(today);
    final race = _day(setup.raceDate);
    final checks = <TourCheck>[];
    final available = weeksUntil(now, race);
    final suggestion = suggestedGenreDate(now, sport, event);
    final finale = sport.finale;

    if (available < rules.minWeeks) {
      return TourBuild(
        checks: [
          TourCheck(
            '$finale is too close',
            sport.isResidency
                ? 'There are only $available full weeks to go. A Residency '
                      'runs 4 to 12 weeks: pick a Closing Night at least 4 '
                      'weeks out.'
                : 'There are only $available full weeks to go, so there is '
                      'no room to build up and taper. Pick a date '
                      '${rules.idealMinWeeks} to ${rules.maxWeeks} weeks out.',
            serious: true,
          ),
        ],
        suggestedDate: suggestion,
      );
    }
    final weeks = math.min(available, rules.maxWeeks);
    if (available > rules.maxWeeks) {
      final start = _addDays(race, -7 * weeks + 1);
      checks.add(
        TourCheck(
          sport.isResidency
              ? 'The Residency starts later'
              : 'The Tour starts later',
          '${sport.isResidency ? 'The Residency begins' : 'Rehearsals begin'} '
          '${_dateText(start)}, ${rules.maxWeeks} weeks before $finale. '
          'Keep up your usual training until then.',
        ),
      );
    }
    if (!sport.isResidency) {
      if (weeks < rules.shortWeeks) {
        checks.add(
          TourCheck(
            'Event may be too soon',
            'Only $weeks weeks to go. Think about a later date '
                '(${_dateText(suggestion)} would give you '
                '${rules.suggestWeeks} weeks).',
            serious: true,
          ),
        );
      } else if (weeks < rules.idealMinWeeks) {
        checks.add(
          TourCheck(
            'Short Tour',
            '$weeks weeks is less than the usual ${rules.idealMinWeeks} to '
                '${rules.maxWeeks}, so volume climbs on a tighter schedule.',
          ),
        );
      }
    }

    final plan = sport.isTriathlon
        ? _triathlon(setup, event!, weeks, rules, checks)
        : sport.isResidency
        ? _residency(setup, weeks, rules, checks)
        : _single(setup, event!, weeks, rules, checks);

    final firstStart = _addDays(race, -7 * weeks + 1);
    final tourWeeks = <TourWeek>[
      for (var i = 0; i < weeks; i++)
        TourWeek(
          number: i + 1,
          startDate: _addDays(firstStart, 7 * i),
          phase: plan.targets[i].phase,
          isRestStop: plan.targets[i].rest,
          shows: plan.shows(i, _addDays(firstStart, 7 * i), race),
        ),
    ];
    final created = DateTime.now();
    return TourBuild(
      tour: Tour(
        id: _newId(),
        name: genreTourName(race, sport, event),
        setup: TourSetup(
          raceDate: setup.raceDate,
          // Walks keep the running distance they share rules with.
          raceDistance: event?.raceDistance ?? setup.raceDistance,
          goal: TourGoal.finish,
          currentWeeklyMiles: setup.currentWeeklyMiles,
          longestRecentRunMiles: setup.longestRecentRunMiles,
          recentRace: setup.recentRace,
          easyPaceSecondsPerMile: setup.easyPaceSecondsPerMile,
          daysPerWeek: setup.daysPerWeek,
          headlinerWeekday: setup.headlinerWeekday,
          venuePreference: setup.venuePreference,
          sport: sport,
          event: event,
          eventMiles: setup.eventMiles,
          eventClimbFeet: setup.eventClimbFeet,
          weeklyMinutes: setup.weeklyMinutes,
          longestMinutes: setup.longestMinutes,
          swim500Seconds: setup.swim500Seconds,
          rideMph: setup.rideMph,
          row500Seconds: setup.row500Seconds,
          unknownFields: setup.unknownFields,
        ),
        paces: plan.paces,
        legPaces: plan.legPaces,
        weeks: tourWeeks,
        warnings: [for (final c in checks) c.asLine],
        createdAt: created,
        updatedAt: created,
      ),
      checks: checks,
      suggestedDate: weeks < rules.idealMinWeeks ? suggestion : null,
    );
  }

  // ---- Venues ----

  Venue _venueFor(Sport s, VenuePreference pref, WorkoutType type) {
    if (!s.hasStudio) return Venue.live;
    if (!s.hasLive) return Venue.studio;
    return switch (pref) {
      VenuePreference.live => Venue.live,
      VenuePreference.studio => Venue.studio,
      // Walks and rides mix like runs: the machine for workouts, outside
      // for the rest. Everyone else trains indoors and takes the
      // Headliner outside (open water, the river, the park).
      VenuePreference.mix when s.hasTracks =>
        type == WorkoutType.tempo || type == WorkoutType.intervals
            ? Venue.studio
            : Venue.live,
      VenuePreference.mix =>
        type == WorkoutType.long ? Venue.live : Venue.studio,
    };
  }

  /// Where Opening Night happens.
  Venue _eventVenue(Sport s, TourEvent? e, VenuePreference pref) {
    if (e == TourEvent.swim500 || e == TourEvent.swimMile) return Venue.studio;
    if (s == Sport.row && pref != VenuePreference.live) return Venue.studio;
    if (s.isTimeOnly) return _venueFor(s, pref, WorkoutType.easy);
    return Venue.live;
  }

  PlannedShow _planned(
    _Session w,
    DateTime date,
    TourPaces? paces,
    Venue venue, {
    required bool setSport,
  }) {
    final program = _program(w, paces, venue);
    var detail = w.detail;
    // Pool days get a set list built from the session's yards.
    if (w.sport == Sport.swim &&
        venue == Venue.studio &&
        (w.type == WorkoutType.easy || w.type == WorkoutType.recovery)) {
      detail = swimSetList(w.miles);
    } else if (w.sport == Sport.swim &&
        venue == Venue.live &&
        w.type != WorkoutType.race) {
      detail =
          '${_yards(w.miles)} yd steady in open water, sighting every 6 to 8 '
          'strokes. Swim with a buddy or a guarded group.';
    }
    return PlannedShow(
      id: _newId(),
      date: date,
      workoutType: w.type,
      distanceMiles: w.miles,
      venue: venue,
      title: w.title,
      detail: detail,
      targetPaceSecondsPerMile: paces == null || w.minutes != null
          ? null
          : _paceOf(w.mainEffort, paces),
      plannedDurationSeconds: program.seconds,
      tracks: program.tracks,
      sport: setSport ? w.sport : null,
      climbFeet: w.climbFeet,
      medley: w.medley,
    );
  }

  // ---- One Genre with a distance (Walk, Hike, Ride, Swim, Row) ----

  _Plan _single(
    TourSetup setup,
    TourEvent event,
    int weeks,
    GenreRules rules,
    List<TourCheck> checks,
  ) {
    final sport = setup.sport;
    final s = sport.sport!;
    final eventMiles = setup.eventDistanceMiles;
    final paces = switch (sport) {
      TourSport.ride => ridePaces(setup.rideMph, eventMiles),
      TourSport.swim => swimPaces(setup.swim500Seconds, eventMiles),
      TourSport.row => rowPaces(setup.row500Seconds, eventMiles),
      _ => footPaces(sport, setup.easyPaceSecondsPerMile, eventMiles),
    };
    if (paces == null) {
      checks.add(
        TourCheck(
          'Go by feel',
          'With no ${switch (sport) {
            TourSport.ride => 'recent average speed',
            TourSport.swim => '500 yd test',
            TourSport.row => '2K split',
            _ => 'usual pace',
          }}, Shows are planned by distance and effort, without pace targets.',
        ),
      );
    }
    final walkRules = event.raceDistance == null
        ? null
        : rulesFor(event.raceDistance!);
    final wrap = headlinerWrapMiles(s);
    final peakLong = walkRules != null
        ? walkRules.peakLongFinish
        : eventMiles * rules.headlinerShare + wrap;
    final factor = switch (s) {
      Sport.ride => 2.0,
      Sport.swim => 3.0,
      Sport.row => 2.5,
      _ => 1.8,
    };
    final minS = _minSession(s);
    final startVol = math.max(setup.currentWeeklyMiles, minS * 3);
    final peakVol = math.max(
      walkRules != null
          ? math.max(walkRules.peakWeekMiles.$1, peakLong * 1.8)
          : peakLong * factor,
      startVol,
    );
    final startLong = setup.longestRecentRunMiles
        .clamp(minS, math.max(minS, startVol * 0.5))
        .clamp(minS, peakLong)
        .toDouble();

    // Light base for the event.
    final (lightVol, lightLong) = (peakVol * 0.3, peakLong * 0.3);
    if (setup.currentWeeklyMiles < lightVol ||
        setup.longestRecentRunMiles < lightLong) {
      checks.add(
        TourCheck(
          'Light starting base',
          'Starting from under ${_amount(s, lightVol)} a week (or no '
              '${s.label.toLowerCase()} over ${_amount(s, lightLong)}) makes '
              'the ${event.label.toLowerCase()} a big jump. Build slowly and '
              'listen to your body.',
          serious: weeks < rules.idealMinWeeks,
        ),
      );
    }
    final climbRatio = sport == TourSport.hike && eventMiles > 0
        ? (setup.eventClimbFeet ?? 0) / eventMiles
        : 0.0;
    int? climb(double miles, double share) => sport == TourSport.hike
        ? ((miles * climbRatio * share) / 50).round() * 50
        : null;

    final targets = _targets(
      weeks: weeks,
      rules: rules,
      legs: [
        _Leg(
          sport: s,
          startVol: startVol,
          peakVol: peakVol,
          startLong: startLong,
          peakLong: peakLong,
        ),
      ],
      maxRatio: 1.10,
      checks: checks,
      volumeText: (v) => _amount(s, roundFor(s, v)),
    );

    final pref = setup.venuePreference;
    final eventVenue = _eventVenue(s, event, pref);
    return _Plan(
      targets: targets,
      paces: paces,
      shows: (i, start, race) {
        final t = targets[i];
        final setSport = sport.sport != Sport.run;
        PlannedShow plan(_Session w, DateTime d, {Venue? venue}) => _planned(
          w,
          d,
          paces,
          venue ??
              // A pool event's Headliners stay in the pool on a mix.
              (pref == VenuePreference.mix &&
                      eventVenue == Venue.studio &&
                      w.type == WorkoutType.long
                  ? Venue.studio
                  : _venueFor(s, pref, w.type)),
          setSport: setSport,
        );
        if (i == weeks - 1) {
          final peak = targets.map((x) => x.legs[s]!.long).fold(0.0, math.max);
          final shake = [
            (6, 0.25),
            (4, 0.2),
            (2, 0.15),
          ].skip(setup.daysPerWeek >= 4 ? 0 : 1);
          return [
            for (final (before, share) in shake)
              () {
                final miles = roundFor(s, math.max(minS * 0.6, peak * share));
                return plan(
                  _easy(
                    s,
                    miles,
                    climb: climb(miles, 0.5),
                    detail: before == 2
                        ? 'Short and easy with a few quick bursts. Lay out '
                              'your kit.'
                        : null,
                  ),
                  _addDays(race, -before),
                );
              }(),
            plan(
              _openingNight(
                s,
                event,
                eventMiles,
                climb: sport == TourSport.hike ? setup.eventClimbFeet : null,
              ),
              race,
              venue: eventVenue,
            ),
          ];
        }
        final leg = t.legs[s]!;
        final long = roundFor(s, math.max(minS, leg.long));
        final wantsQuality = t.quality != null && setup.daysPerWeek >= 3;
        final qMiles = wantsQuality
            ? roundFor(s, math.max(minS, leg.vol * 0.18))
            : 0.0;
        final quality = wantsQuality
            ? _quality(s, t.quality!, qMiles, paces)
            : null;
        final left = leg.vol - long - (quality?.miles ?? 0);
        final maxEasy = setup.daysPerWeek - 1 - (quality == null ? 0 : 1);
        final easyCount = math.max(1, math.min(maxEasy, (left / minS).floor()));
        // Never longer than the Headliner.
        final easyEach = roundFor(
          s,
          math.min(long, math.max(minS, left / easyCount)),
        );
        final count = 1 + (quality == null ? 0 : 1) + easyCount;
        final offsets = _dayOffsets[count]!;
        final headlinerIdx = (setup.headlinerWeekday - start.weekday) % 7;
        DateTime dayAt(int off) => _addDays(start, (headlinerIdx + off) % 7);
        final qualityOffset = count == 2 ? 3 : 2;
        final sessions = <(int, _Session)>[
          (0, _headliner(s, long, climb: climb(long, 1))),
        ];
        var easyLeft = easyCount;
        for (final off in offsets.skip(1)) {
          if (quality != null && off == qualityOffset) {
            sessions.add((off, quality));
          } else if (easyLeft > 0) {
            sessions.add((
              off,
              _easy(s, easyEach, climb: climb(easyEach, 0.6)),
            ));
            easyLeft--;
          }
        }
        return [for (final (off, w) in sessions) plan(w, dayAt(off))]
          ..sort((a, b) => a.date.compareTo(b.date));
      },
    );
  }

  // ---- Residency (Strength, HIIT, Yoga) ----

  _Plan _residency(
    TourSetup setup,
    int weeks,
    GenreRules rules,
    List<TourCheck> checks,
  ) {
    final s = setup.sport.sport!;
    final days = setup.daysPerWeek;
    final startVol = math.max(setup.weeklyMinutes ?? 0, days * 20.0);
    final startLong = (setup.longestMinutes ?? 30)
        .clamp(20.0, math.max(20.0, startVol * 0.5))
        .toDouble();
    final targets = _targets(
      weeks: weeks,
      rules: rules,
      legs: [
        _Leg(
          sport: s,
          startVol: startVol,
          peakVol: startVol * 1.3,
          startLong: startLong,
          peakLong: math.max(startLong * 1.3, startLong + 10),
        ),
      ],
      // A Residency builds gently: 5% a week at most.
      maxRatio: 1.05,
      checks: checks,
      volumeText: (v) => formatMinutes(v),
      residency: true,
    );
    // One harder session every week but Rest Stops. The Headliner is the
    // longest session; when the week's time would make the others longer,
    // it takes an equal share instead.
    ({bool hard, double hardMin, int easyCount, double long}) shape(_GWeek t) {
      final leg = t.legs[s]!;
      final hard = !t.rest && days >= 2;
      final hardMin = hard ? math.max(20.0, leg.vol * 0.2) : 0.0;
      final easyCount = math.max(1, days - 1 - (hard ? 1 : 0));
      final long = math.max(
        20.0,
        math.max(leg.long, (leg.vol - hardMin) / (easyCount + 1)),
      );
      return (hard: hard, hardMin: hardMin, easyCount: easyCount, long: long);
    }

    final pref = setup.venuePreference;
    final closingVenue = _eventVenue(s, null, pref);
    return _Plan(
      targets: targets,
      paces: null,
      shows: (i, start, closing) {
        final t = targets[i];
        PlannedShow plan(_Session w, DateTime d, {Venue? venue}) => _planned(
          w,
          d,
          null,
          venue ?? _venueFor(s, pref, w.type),
          setSport: true,
        );
        final leg = t.legs[s]!;
        if (i == weeks - 1) {
          final peak = targets
              .take(weeks - 1)
              .map((x) => shape(x).long)
              .fold(0.0, math.max);
          final before = days >= 4 ? [6, 4, 2] : [4, 2];
          final each = math.max(20.0, (leg.vol - peak * 0.75) / before.length);
          return [
            for (final b in before)
              plan(
                _residencySession(s, WorkoutType.easy, each),
                _addDays(closing, -b),
              ),
            plan(
              _residencySession(
                s,
                WorkoutType.race,
                peak * 0.75,
                closing: true,
              ),
              closing,
              venue: closingVenue,
            ),
          ];
        }
        final (:hard, :hardMin, :easyCount, :long) = shape(t);
        final hardType = t.quality ?? WorkoutType.tempo;
        final count = days;
        final easyEach = math.min(
          long,
          math.max(20.0, (leg.vol - long - hardMin) / easyCount),
        );
        final offsets = _dayOffsets[count]!;
        final headlinerIdx = (setup.headlinerWeekday - start.weekday) % 7;
        DateTime dayAt(int off) => _addDays(start, (headlinerIdx + off) % 7);
        final qualityOffset = count == 2 ? 3 : 2;
        return [
          for (final off in offsets)
            plan(
              off == 0
                  ? _residencySession(s, WorkoutType.long, long)
                  : hard && off == qualityOffset
                  ? _residencySession(s, hardType, hardMin)
                  : _residencySession(s, WorkoutType.easy, easyEach),
              dayAt(off),
            ),
        ]..sort((a, b) => a.date.compareTo(b.date));
      },
    );
  }

  // ---- Triathlon ----

  _Plan _triathlon(
    TourSetup setup,
    TourEvent event,
    int weeks,
    GenreRules rules,
    List<TourCheck> checks,
  ) {
    final legs = event.legs!;
    final legPaces = <Sport, TourPaces>{
      Sport.swim: ?swimPaces(setup.swim500Seconds, legs.swim),
      Sport.ride: ?ridePaces(setup.rideMph, legs.ride),
      Sport.run: ?triRunPaces(setup, legs.run),
    };
    final missing = [
      for (final s in const [Sport.swim, Sport.ride, Sport.run])
        if (!legPaces.containsKey(s)) s.label.toLowerCase(),
    ];
    if (missing.isNotEmpty) {
      checks.add(
        TourCheck(
          'Go by feel',
          'With no test for the ${missing.join(' or ')}, those Shows are '
              'planned by time and effort, without pace targets.',
        ),
      );
    }
    double easyPace(Sport s) => legPaces[s]?.easy ?? _defaultEasyPace(s);
    double minutesFor(Sport s, double miles) => miles * easyPace(s) / 60;
    double milesFor(Sport s, double minutes) => minutes * 60 / easyPace(s);

    // Peak week time by event, and each Genre's share of the week.
    final peakTotal = switch (event) {
      TourEvent.triSprint => 360.0,
      TourEvent.triOlympic => 480.0,
      TourEvent.tri703 => 660.0,
      _ => 900.0,
    };
    const shares = {Sport.swim: 0.2, Sport.ride: 0.5, Sport.run: 0.3};
    final (longRideShare, longRunMiles, longSwimShare) = switch (event) {
      TourEvent.triSprint => (1.6, 5.0, 1.5),
      TourEvent.triOlympic => (1.4, 8.0, 1.3),
      TourEvent.tri703 => (1.0, 12.0, 1.2),
      _ => (0.9, 18.0, 1.0),
    };
    final startTotal = math.max(setup.weeklyMinutes ?? 0, 150.0);
    final longest = setup.longestMinutes ?? 45;
    final peakLong = {
      Sport.ride: minutesFor(Sport.ride, legs.ride * longRideShare),
      Sport.run: minutesFor(Sport.run, longRunMiles),
      Sport.swim: minutesFor(Sport.swim, legs.swim * longSwimShare),
    };
    final startLong = {
      Sport.ride: longest.clamp(30.0, peakLong[Sport.ride]!).toDouble(),
      Sport.run: (longest * 0.6).clamp(20.0, peakLong[Sport.run]!).toDouble(),
      Sport.swim: 20.0.clamp(0.0, peakLong[Sport.swim]!).toDouble(),
    };
    if ((setup.weeklyMinutes ?? 0) < peakTotal * 0.35) {
      checks.add(
        TourCheck(
          'Light starting base',
          'Starting from under ${formatMinutes(peakTotal * 0.35)} a week '
              'makes a ${event.label.toLowerCase()} a big jump. Build slowly '
              'and listen to your body.',
          serious: weeks < rules.idealMinWeeks,
        ),
      );
    }
    final targets = _targets(
      weeks: weeks,
      rules: rules,
      legs: [
        for (final s in const [Sport.ride, Sport.run, Sport.swim])
          _Leg(
            sport: s,
            startVol: startTotal * shares[s]!,
            peakVol: math.max(peakTotal, startTotal) * shares[s]!,
            startLong: startLong[s]!,
            peakLong: peakLong[s]!,
          ),
      ],
      maxRatio: 1.10,
      checks: checks,
      volumeText: formatMinutes,
    );
    final pref = setup.venuePreference;
    final slots = _triSlots[setup.daysPerWeek.clamp(3, 6)]!;

    _Session byTime(
      Sport s,
      double minutes,
      _Session Function(double miles) make,
    ) => make(roundFor(s, math.max(_minSessionMiles(s), milesFor(s, minutes))));

    return _Plan(
      targets: targets,
      paces: null,
      legPaces: legPaces,
      shows: (i, start, race) {
        final t = targets[i];
        PlannedShow plan(_Session w, DateTime d, {Venue? venue}) => _planned(
          w,
          d,
          legPaces[w.sport],
          venue ?? _venueFor(w.sport, pref, w.type),
          setSport: true,
        );
        if (i == weeks - 1) {
          return [
            plan(
              _easy(Sport.swim, _yd(800), detail: 'Short and easy.'),
              _addDays(race, -5),
            ),
            plan(
              _easy(
                Sport.ride,
                roundFor(Sport.ride, math.max(8, legs.ride * 0.25)),
                detail:
                    'Easy spin with three short race-pace bursts. Check '
                    'your bike.',
              ),
              _addDays(race, -4),
            ),
            plan(
              _easy(
                Sport.run,
                3,
                detail: 'Short shakeout with 4 strides. Lay out your race kit.',
              ),
              _addDays(race, -2),
            ),
            // Opening Night is the whole race: one Show per Genre.
            for (final (s, miles) in [
              (Sport.swim, legs.swim),
              (Sport.ride, legs.ride),
              (Sport.run, legs.run),
            ])
              plan(
                _Session(
                  s,
                  WorkoutType.race,
                  'Opening Night',
                  [_Seg(miles, _Effort.race)],
                  switch (s) {
                    Sport.swim =>
                      'The swim: start wide and easy, find feet, sight '
                          'often.',
                    Sport.ride =>
                      'The ride: hold back, eat and drink on schedule. The '
                          'run starts here.',
                    _ =>
                      'The run: easy first mile, then race it home. Enjoy '
                          'the show.',
                  },
                ),
                race,
                venue: Venue.live,
              ),
          ];
        }
        final base = t.quality != null && !t.rest;
        final ride = t.legs[Sport.ride]!;
        final run = t.legs[Sport.run]!;
        final swim = t.legs[Sport.swim]!;
        final longRideMin = math.min(ride.long, ride.vol * 0.7);
        final longRunMin = math.min(run.long, run.vol * 0.6);
        final medleyRunMin = base ? (run.vol * 0.15).clamp(10.0, 30.0) : 0.0;
        final sessions = <(int, _Session)>[];
        for (final (off, slot) in slots) {
          switch (slot) {
            case 'longRide':
              sessions.add((
                off,
                byTime(
                  Sport.ride,
                  longRideMin,
                  (m) => _headliner(Sport.ride, m),
                ),
              ));
            case 'longRun':
              sessions.add((
                off,
                byTime(
                  Sport.run,
                  longRunMin,
                  (m) => _Session(Sport.run, WorkoutType.long, 'Long run', [
                    _Seg(m, _Effort.easy),
                  ], 'Steady and easy the whole way. Practice your fueling.'),
                ),
              ));
            case 'swimA':
              sessions.add((
                off,
                byTime(Sport.swim, swim.vol / 2, (m) => _easy(Sport.swim, m)),
              ));
            case 'swimB':
              sessions.add((
                off,
                byTime(
                  Sport.swim,
                  swim.vol / 2,
                  (m) => base
                      ? _quality(
                          Sport.swim,
                          t.quality!,
                          m,
                          legPaces[Sport.swim],
                        )
                      : _easy(Sport.swim, m),
                ),
              ));
            case 'run':
              final mins = run.vol - longRunMin - medleyRunMin;
              sessions.add((
                off,
                byTime(
                  Sport.run,
                  mins,
                  (m) => base
                      ? _triRunQuality(t.quality!, m)
                      : _easy(Sport.run, m),
                ),
              ));
            case 'ride':
              final mins = math.max(30.0, ride.vol - longRideMin);
              if (base) {
                // The Medley: a ride straight into a run.
                final rideS = byTime(
                  Sport.ride,
                  mins,
                  (m) => _Session(
                    Sport.ride,
                    WorkoutType.tempo,
                    'Medley',
                    [_Seg(m * 0.3, _Effort.easy), _Seg(m * 0.7, _Effort.tempo)],
                    'Ride first: warm up, then hold a strong, steady effort. '
                        'Then straight into the run, no rest in between.',
                    medley: true,
                  ),
                );
                final runS = byTime(
                  Sport.run,
                  medleyRunMin,
                  (m) => _Session(
                    Sport.run,
                    WorkoutType.tempo,
                    'Medley',
                    [_Seg(m, _Effort.race)],
                    'Off the bike and straight out the door. Settle into '
                        'Opening Night pace; your legs will feel odd for a few '
                        'minutes, that is the point.',
                    medley: true,
                  ),
                );
                sessions
                  ..add((off, rideS))
                  ..add((off, runS));
              } else {
                sessions.add((
                  off,
                  byTime(Sport.ride, mins, (m) => _easy(Sport.ride, m)),
                ));
              }
          }
        }
        final headlinerIdx = (setup.headlinerWeekday - start.weekday) % 7;
        DateTime dayAt(int off) => _addDays(start, (headlinerIdx + off) % 7);
        final out = [for (final (off, w) in sessions) plan(w, dayAt(off))];
        // Stable: same-day sessions keep their order (ride before run).
        mergeSort(out, (a, b) => a.date.compareTo(b.date));
        return out;
      },
    );
  }

  _Session _triRunQuality(WorkoutType q, double miles) {
    final warm = math.min(1.0, miles * 0.25);
    final cool = math.min(1.0, miles * 0.2);
    final main = math.max(0.5, miles - warm - cool);
    final tempo = q == WorkoutType.tempo;
    return _Session(
      Sport.run,
      q,
      tempo ? 'Tempo' : 'Intervals',
      [
        _Seg(warm, _Effort.easy),
        _Seg(main, tempo ? _Effort.tempo : _Effort.interval),
        _Seg(cool, _Effort.easy),
      ],
      tempo
          ? '${formatMiles(warm)} easy, ${formatMiles(main)} at tempo, '
                '${formatMiles(cool)} easy.'
          : '${formatMiles(warm)} easy, then 3 min hard and 2 min easy for '
                '${formatMiles(main)}, ${formatMiles(cool)} easy.',
    );
  }
}

double _minSessionMiles(Sport s) => switch (s) {
  Sport.swim => _yd(600),
  Sport.ride => 8,
  _ => 2,
};

/// A stable insertion sort, so same-day sessions keep their order.
void mergeSort<T>(List<T> list, int Function(T, T) compare) {
  for (var i = 1; i < list.length; i++) {
    final x = list[i];
    var j = i - 1;
    while (j >= 0 && compare(list[j], x) > 0) {
      list[j + 1] = list[j];
      j--;
    }
    list[j + 1] = x;
  }
}

class _Plan {
  _Plan({
    required this.targets,
    required this.paces,
    required this.shows,
    this.legPaces = const {},
  });

  final List<_GWeek> targets;
  final TourPaces? paces;
  final Map<Sport, TourPaces> legPaces;

  /// The Shows of week [i], starting [start], with Opening Night on [race].
  final List<PlannedShow> Function(int i, DateTime start, DateTime race) shows;
}

extension on Sport {
  bool get isTimeOnly => !hasDistance;
}

// ---------------------------------------------------------------------------
// Names, dates and words
// ---------------------------------------------------------------------------

/// "1 h 30 min", "45 min".
String formatMinutes(double minutes) {
  final m = (minutes / 5).round() * 5;
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}

/// The "help me pick" date for a Genre Tour: a Sunday about
/// [GenreRules.suggestWeeks] weeks out.
DateTime suggestedGenreDate(DateTime today, TourSport sport, TourEvent? event) {
  if (sport.isRun) {
    return suggestedRaceDate(
      today,
      event?.raceDistance ?? RaceDistance.marathon,
    );
  }
  final d = _addDays(_day(today), genreRulesFor(sport, event).suggestWeeks * 7);
  return _addDays(d, (DateTime.sunday - d.weekday) % 7);
}

/// "Spring 2027 Century Tour", "Spring 2027 Olympic Tri Tour",
/// "Spring 2027 Yoga Residency".
String genreTourName(DateTime date, TourSport sport, TourEvent? event) {
  final base = tourNameFor(date); // "Spring 2027 Tour"
  final season = base.substring(0, base.length - ' Tour'.length);
  if (sport.isResidency) return '$season ${sport.label} Residency';
  final kind = switch (event) {
    null => sport.label,
    TourEvent.bigHike => 'Big Hike',
    TourEvent(raceDistance: final _?) => '${event.shortLabel} Walk',
    TourEvent(tourSport: TourSport.triathlon) => '${event.shortLabel} Tri',
    TourEvent(tourSport: TourSport.swim) => '${event.shortLabel} Swim',
    TourEvent(tourSport: TourSport.row) => '${event.shortLabel} Row',
    _ => event.label,
  };
  return '$season $kind Tour';
}

String _dateText(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}

// ---------------------------------------------------------------------------
// Replanning (Tour Manager)
// ---------------------------------------------------------------------------

/// A lighter version of [p] on a Genre Tour: [share] of its distance (or
/// time), an easy session in place of a workout. Headliners stay Headliners.
PlannedShow lighterGenreShow(Tour tour, PlannedShow p, double share) {
  final s = p.sportIn(tour);
  final paces = tour.pacesFor(s);
  final type = p.workoutType == WorkoutType.long
      ? WorkoutType.long
      : p.workoutType == WorkoutType.race
      ? WorkoutType.race
      : WorkoutType.easy;
  final _Session w;
  if (!s.hasDistance) {
    final mins = math.max(
      20.0,
      (p.plannedDurationSeconds ?? 1800) / 60 * share,
    );
    w = _residencySession(s, type, mins);
  } else {
    final miles = roundFor(
      s,
      math.max(_minSession(s), p.distanceMiles * share),
    );
    final climb = p.climbFeet == null ? null : (p.climbFeet! * share).round();
    w = type == WorkoutType.long
        ? _headliner(s, miles, climb: climb)
        : _easy(s, miles, climb: climb);
  }
  final built = GenreTourBuilder(() => p.id)
      ._planned(w, p.date, paces, p.venue, setSport: p.sport != null);
  return built.copyWith(rescheduledFrom: p.rescheduledFrom, skipped: p.skipped);
}

/// [p] with every pace [share] quicker (0.03 = 3%). Distances stay the
/// same; trainer and treadmill speeds re-round to a tenth of a mph.
PlannedShow speedUpGenreShow(PlannedShow p, double share) {
  final pace = p.targetPaceSecondsPerMile;
  if (pace == null) return p;
  final f = 1 - share;
  if (p.tracks.isEmpty) {
    final secs = p.plannedDurationSeconds;
    return p.copyWith(
      targetPaceSecondsPerMile: pace * f,
      plannedDurationSeconds: secs == null ? null : (secs * f).round(),
    );
  }
  final tracks = <Track>[];
  var clock = 0;
  for (final t in p.tracks) {
    final miles = t.distanceMiles;
    final old = paceFromMph(t.speedMph);
    if (old == null || miles <= 0) {
      final len = t.endSeconds - t.startSeconds;
      tracks.add(t.copyWith(startSeconds: clock, endSeconds: clock + len));
      clock += len;
      continue;
    }
    final mph = studioMphFor(old * f);
    final secs = (miles / mph * 3600 / 5).round() * 5;
    tracks.add(
      Track(
        startSeconds: clock,
        endSeconds: clock + secs,
        speedMph: mph,
        inclinePercent: t.inclinePercent,
      ),
    );
    clock += secs;
  }
  return p.copyWith(
    targetPaceSecondsPerMile: pace * f,
    plannedDurationSeconds: clock,
    tracks: tracks,
  );
}
