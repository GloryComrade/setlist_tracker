/// Gold Records: personal records worked out from the logged Shows.
///
/// Nothing here is saved. Records are recomputed whenever the Setlist changes,
/// so editing or deleting a Show can never leave a stale record behind, and
/// the future sync backend has nothing extra to store.
library;

import '../models/enums.dart';
import '../models/show.dart';
import '../models/sport.dart';
import 'show_math.dart';
import 'sport_format.dart';

/// Which Shows the records are drawn from.
enum RecordScope {
  all('All Shows'),
  live('Live Shows'),
  studio('Studio Sessions');

  const RecordScope(this.label);
  final String label;

  bool includes(Show s) => switch (this) {
    RecordScope.all => true,
    RecordScope.live => s.venue == Venue.live,
    RecordScope.studio => s.venue == Venue.studio,
  };
}

/// How a record is grouped on the Gold Records screen.
enum RecordGroup {
  distance('Distance'),
  speed('Speed'),
  climbs('Climbs');

  const RecordGroup(this.label);
  final String label;
}

/// Race distances in miles.
const kMiles5k = 3.10686;
const kMiles10k = 6.21371;
const kMilesHalf = 13.1094;
const kMilesFull = 26.2188;

/// Shows logged a hair short of a race distance (3.1 for a 5K) still count.
const _distanceSlack = 0.02;

enum RecordKind {
  longestShow(RecordGroup.distance, 'Longest Show', 'Log any Show.'),
  longestHeadliner(
    RecordGroup.distance,
    'Longest Headliner',
    'Log a Show as a Headliner (long run).',
  ),
  biggestWeek(RecordGroup.distance, 'Biggest week', 'Log any Show.'),
  biggestMonth(RecordGroup.distance, 'Biggest month', 'Log any Show.'),
  fastestPace(
    RecordGroup.speed,
    'Fastest average pace',
    'Log a Show of 1 mile or more.',
  ),
  fastest5k(RecordGroup.speed, 'Fastest 5K', 'Log a Show of 3.1 mi or more.'),
  fastest10k(RecordGroup.speed, 'Fastest 10K', 'Log a Show of 6.2 mi or more.'),
  fastestHalf(
    RecordGroup.speed,
    'Fastest half marathon',
    'Log a Show of 13.1 mi or more.',
  ),
  fastestFull(
    RecordGroup.speed,
    'Fastest marathon',
    'Your Opening Night time lands here.',
  ),
  mostClimbing(
    RecordGroup.climbs,
    'Most climbing',
    'Add elevation gain to a Live Show.',
  ),
  steepestStudio(
    RecordGroup.climbs,
    'Steepest Studio Session',
    'Log a Studio Session with Tracks.',
  );

  const RecordKind(this.group, this.title, this.howToSet);
  final RecordGroup group;
  final String title;

  /// Shown on an empty slot: what it takes to set this record.
  final String howToSet;

  /// Records that can't exist for a scope are left off its screen.
  bool appliesTo(RecordScope scope) => switch (this) {
    RecordKind.mostClimbing => scope != RecordScope.studio,
    RecordKind.steepestStudio => scope != RecordScope.live,
    _ => true,
  };

  /// Race-distance records are worked out from a Show's average pace.
  double? get raceMiles => switch (this) {
    RecordKind.fastest5k => kMiles5k,
    RecordKind.fastest10k => kMiles10k,
    RecordKind.fastestHalf => kMilesHalf,
    RecordKind.fastestFull => kMilesFull,
    _ => null,
  };
}

/// One record that has been set.
class GoldRecord {
  const GoldRecord({
    required this.kind,
    required this.value,
    required this.date,
    this.show,
    this.detail,
    this.periodShowCount,
  });

  final RecordKind kind;

  /// The headline number, e.g. "22:41" or "42.5 mi".
  final String value;

  /// When it was set: the Show's date, or the first day of the week / month.
  final DateTime date;

  /// The Show that set it. Null for week and month records.
  final Show? show;

  /// A second line, e.g. "7:18 /mi on a 6.2 mi Show".
  final String? detail;

  /// For week and month records: how many Shows made up the total.
  final int? periodShowCount;
}

/// Works out every Run record for [scope]. Kinds with no qualifying Show are
/// missing from the map (they show as empty slots).
///
/// Runs only: a ride or a swim never sets a running record (other Genres
/// have their own, [computeSportRecords]). A Show with no Genre is a Run.
Map<RecordKind, GoldRecord> computeGoldRecords(
  List<Show> allShows, {
  RecordScope scope = RecordScope.all,
}) {
  final shows = allShows.where(
    (s) => !s.isDeleted && s.sport == Sport.run && scope.includes(s),
  );
  final records = <RecordKind, GoldRecord>{};

  // Ties go to the earliest Show: the first one to reach a mark set it.
  final ordered = shows.toList()..sort((a, b) => a.date.compareTo(b.date));

  Show? best(Iterable<Show> pool, double Function(Show) score) {
    Show? top;
    double? topScore;
    for (final s in pool) {
      final v = score(s);
      if (topScore == null || v > topScore) {
        top = s;
        topScore = v;
      }
    }
    return top;
  }

  final withDistance = ordered.where((s) => s.distanceMiles > 0).toList();

  final longest = best(withDistance, (s) => s.distanceMiles);
  if (longest != null) {
    records[RecordKind.longestShow] = GoldRecord(
      kind: RecordKind.longestShow,
      value: formatMiles(longest.distanceMiles),
      date: longest.date,
      show: longest,
      detail: _paceAndTime(longest),
    );
  }

  final headliner = best(
    withDistance.where((s) => s.workoutType == WorkoutType.long),
    (s) => s.distanceMiles,
  );
  if (headliner != null) {
    records[RecordKind.longestHeadliner] = GoldRecord(
      kind: RecordKind.longestHeadliner,
      value: formatMiles(headliner.distanceMiles),
      date: headliner.date,
      show: headliner,
      detail: _paceAndTime(headliner),
    );
  }

  // Pace records. Faster pace = fewer seconds, so score by the negative.
  final timed = withDistance.where((s) => s.durationSeconds > 0).toList();
  final fastest = best(
    timed.where((s) => s.distanceMiles >= 1 - _distanceSlack),
    (s) => -s.paceSecondsPerMile!,
  );
  if (fastest != null) {
    records[RecordKind.fastestPace] = GoldRecord(
      kind: RecordKind.fastestPace,
      value: formatPace(fastest.paceSecondsPerMile),
      date: fastest.date,
      show: fastest,
      detail: 'over ${formatMiles(fastest.distanceMiles)}',
    );
  }

  for (final kind in RecordKind.values) {
    final miles = kind.raceMiles;
    if (miles == null) continue;
    final pick = best(
      timed.where((s) => s.distanceMiles >= miles - _distanceSlack),
      (s) => -s.paceSecondsPerMile!,
    );
    if (pick == null) continue;
    final pace = pick.paceSecondsPerMile!;
    records[kind] = GoldRecord(
      kind: kind,
      value: formatDuration((pace * miles).round()),
      date: pick.date,
      show: pick,
      detail:
          '${formatPace(pace)} average, '
          '${formatMiles(pick.distanceMiles)} Show',
    );
  }

  // Biggest week (Monday to Sunday) and month, by miles.
  GoldRecord? biggestPeriod(RecordKind kind, DateTime Function(Show) key) {
    final miles = <DateTime, double>{};
    final counts = <DateTime, int>{};
    for (final s in withDistance) {
      final k = key(s);
      miles[k] = (miles[k] ?? 0) + s.distanceMiles;
      counts[k] = (counts[k] ?? 0) + 1;
    }
    DateTime? top;
    for (final k in miles.keys) {
      // Keys come in date order, so ">" keeps the earliest on a tie.
      if (top == null || miles[k]! > miles[top]! + 1e-9) top = k;
    }
    if (top == null) return null;
    final n = counts[top]!;
    return GoldRecord(
      kind: kind,
      value: formatMiles(miles[top]!),
      date: top,
      periodShowCount: n,
      detail: n == 1 ? '1 Show' : '$n Shows',
    );
  }

  final week = biggestPeriod(RecordKind.biggestWeek, (s) => weekStart(s.date));
  if (week != null) records[RecordKind.biggestWeek] = week;
  final month = biggestPeriod(
    RecordKind.biggestMonth,
    (s) => DateTime(s.date.year, s.date.month),
  );
  if (month != null) records[RecordKind.biggestMonth] = month;

  if (RecordKind.mostClimbing.appliesTo(scope)) {
    final climb = best(
      ordered.where((s) => (s.live?.elevationGainFt ?? 0) > 0),
      (s) => s.live!.elevationGainFt!,
    );
    if (climb != null) {
      records[RecordKind.mostClimbing] = GoldRecord(
        kind: RecordKind.mostClimbing,
        value: '${_thousands(climb.live!.elevationGainFt!.round())} ft',
        date: climb.date,
        show: climb,
        detail: [
          climb.live?.routeName,
          formatMiles(climb.distanceMiles),
        ].whereType<String>().where((t) => t.isNotEmpty).join(' · '),
      );
    }
  }

  if (RecordKind.steepestStudio.appliesTo(scope)) {
    final steep = best(
      ordered.where((s) => (s.studio?.averageInclinePercent ?? 0) > 0),
      (s) => s.studio!.averageInclinePercent!,
    );
    if (steep != null) {
      final incline = steep.studio!.averageInclinePercent!;
      records[RecordKind.steepestStudio] = GoldRecord(
        kind: RecordKind.steepestStudio,
        value: '${incline.toStringAsFixed(1)}%',
        date: steep.date,
        show: steep,
        detail: 'average incline over ${formatMiles(steep.distanceMiles)}',
      );
    }
  }

  return records;
}

String? _paceAndTime(Show s) {
  if (s.durationSeconds <= 0) return null;
  return '${formatDuration(s.durationSeconds)} · '
      '${formatPace(s.paceSecondsPerMile)}';
}

String _thousands(int n) {
  final digits = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

// ---------------------------------------------------------------------------
// Genres
// ---------------------------------------------------------------------------

/// The Genres that get a Gold Records section, in [Sport] order: every Genre
/// with a Show on the Setlist. With no Shows at all it is Run alone, so an
/// empty Setlist (and an all-Run one) reads exactly as before Genres.
List<Sport> recordGenres(Iterable<Show> shows) {
  final have = {
    for (final s in shows)
      if (!s.isDeleted) s.sport,
  };
  if (have.isEmpty) return const [Sport.run];
  return [
    for (final g in Sport.values)
      if (have.contains(g)) g,
  ];
}

/// The kinds of record a Genre other than Run keeps. Records never mix
/// Genres: each is worked out from that Genre's Shows alone.
enum SportRecordKind {
  /// The longest distance (yards for swims).
  longest,

  /// Fastest average speed or pace over a minimum distance (rides, swims,
  /// rows).
  fastest,

  /// The most elevation gain on one Show (rides, walks, hikes).
  mostClimbing,

  /// The longest session by time (time-only Genres and Other).
  longestSession,

  /// The most sessions in one Monday-to-Sunday week (time-only Genres and
  /// Other).
  busiestWeek,
}

/// One record slot for a Genre: what it is called and what sets it.
class SportRecordSlot {
  const SportRecordSlot(this.sport, this.kind, this.title, this.howToSet);
  final Sport sport;
  final SportRecordKind kind;
  final String title;

  /// Shown on an empty slot: what it takes to set this record.
  final String howToSet;

  bool appliesTo(RecordScope scope) => switch (kind) {
    // Elevation is only logged outdoors.
    SportRecordKind.mostClimbing => scope != RecordScope.studio,
    _ => true,
  };
}

/// Minimum distances for the "fastest" records, in miles.
const kRideFastestMinMiles = 10.0;
const kSwimFastestMinYards = 500;
const kRowFastestMinMeters = 2000;

/// Is this Genre logged by time, with no distance records?
bool _timeRecords(Sport g) => !g.hasDistance || g == Sport.other;

/// The record slots for [sport], in screen order. Empty for Run, whose
/// records are [RecordKind].
List<SportRecordSlot> sportRecordSlots(Sport sport) {
  SportRecordSlot slot(SportRecordKind k, String title, String how) =>
      SportRecordSlot(sport, k, title, how);
  switch (sport) {
    case Sport.run:
      return const [];
    case Sport.ride:
      return [
        slot(SportRecordKind.longest, 'Longest ride', 'Log any ride.'),
        slot(
          SportRecordKind.fastest,
          'Fastest average speed',
          'Log a ride of 10 mi or more.',
        ),
        slot(
          SportRecordKind.mostClimbing,
          'Biggest climb',
          'Add elevation gain to an outdoor ride.',
        ),
      ];
    case Sport.swim:
      return [
        slot(SportRecordKind.longest, 'Longest swim', 'Log any swim.'),
        slot(
          SportRecordKind.fastest,
          'Fastest pace per 100 yd',
          'Log a swim of 500 yd or more.',
        ),
      ];
    case Sport.row:
      return [
        slot(SportRecordKind.longest, 'Longest row', 'Log any row.'),
        slot(
          SportRecordKind.fastest,
          'Fastest 500 m split',
          'Log a row of 2,000 m or more.',
        ),
      ];
    case Sport.walk || Sport.hike:
      final noun = sport.label.toLowerCase();
      return [
        slot(SportRecordKind.longest, 'Longest $noun', 'Log any $noun.'),
        slot(
          SportRecordKind.mostClimbing,
          'Most climbing',
          sport == Sport.hike
              ? 'Add elevation gain to a hike.'
              : 'Add elevation gain to an outdoor walk.',
        ),
      ];
    case Sport.strength || Sport.hiit || Sport.yoga || Sport.other:
      assert(_timeRecords(sport));
      return [
        slot(
          SportRecordKind.longestSession,
          'Longest session',
          'Log any session.',
        ),
        slot(
          SportRecordKind.busiestWeek,
          'Most sessions in a week',
          'Log any session.',
        ),
      ];
  }
}

/// One record set in a Genre other than Run.
class SportRecord {
  const SportRecord({
    required this.slot,
    required this.value,
    required this.date,
    this.show,
    this.detail,
    this.periodShowCount,
  });

  final SportRecordSlot slot;

  /// The headline number, e.g. "18.4 mph" or "1:52 /100 yd".
  final String value;

  /// The Show's date, or the Monday of the week.
  final DateTime date;

  /// The Show that set it. Null for week records.
  final Show? show;
  final String? detail;
  final int? periodShowCount;
}

/// Every record of [sport] for [scope], drawn from that Genre's Shows only.
/// Slots with no qualifying Show are missing (they show as empty slots).
Map<SportRecordKind, SportRecord> computeSportRecords(
  List<Show> allShows,
  Sport sport, {
  RecordScope scope = RecordScope.all,
}) {
  final records = <SportRecordKind, SportRecord>{};
  if (sport == Sport.run) return records;
  final ordered =
      allShows
          .where((s) => !s.isDeleted && s.sport == sport && scope.includes(s))
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  // Ties go to the earliest Show, as with Run records.
  Show? best(Iterable<Show> pool, double Function(Show) score) {
    Show? top;
    double? topScore;
    for (final s in pool) {
      final v = score(s);
      if (topScore == null || v > topScore) {
        top = s;
        topScore = v;
      }
    }
    return top;
  }

  for (final slot in sportRecordSlots(sport)) {
    if (!slot.appliesTo(scope)) continue;
    final r = switch (slot.kind) {
      SportRecordKind.longest => _longest(slot, ordered, best),
      SportRecordKind.fastest => _fastest(slot, ordered, best),
      SportRecordKind.mostClimbing => _climb(slot, ordered, best),
      SportRecordKind.longestSession => _session(slot, ordered, best),
      SportRecordKind.busiestWeek => _busiestWeek(slot, ordered),
    };
    if (r != null) records[slot.kind] = r;
  }
  return records;
}

typedef _Best = Show? Function(Iterable<Show>, double Function(Show));

SportRecord? _longest(SportRecordSlot slot, List<Show> shows, _Best best) {
  final s = best(
    shows.where((s) => s.distanceMiles > 0),
    (s) => s.distanceMiles,
  );
  if (s == null) return null;
  return SportRecord(
    slot: slot,
    value: showDistanceText(s)!,
    date: s.date,
    show: s,
    detail: s.durationSeconds <= 0
        ? null
        : [
            formatDuration(s.durationSeconds),
            showPaceText(s),
          ].whereType<String>().join(' · '),
  );
}

SportRecord? _fastest(SportRecordSlot slot, List<Show> shows, _Best best) {
  bool longEnough(Show s) => switch (slot.sport) {
    Sport.ride => s.distanceMiles >= kRideFastestMinMiles - _distanceSlack,
    Sport.swim => yardsFromMiles(s.distanceMiles) >= kSwimFastestMinYards,
    Sport.row =>
      (s.distanceMiles * kMetersPerMile).round() >= kRowFastestMinMeters,
    _ => false,
  };
  // Every fastest record is distance over time; higher is faster.
  final s = best(
    shows.where((s) => s.durationSeconds > 0 && longEnough(s)),
    (s) => s.distanceMiles / s.durationSeconds,
  );
  if (s == null) return null;
  return SportRecord(
    slot: slot,
    value: showPaceText(s)!,
    date: s.date,
    show: s,
    detail: 'over ${showDistanceText(s)}',
  );
}

SportRecord? _climb(SportRecordSlot slot, List<Show> shows, _Best best) {
  final s = best(
    shows.where((s) => (s.live?.elevationGainFt ?? 0) > 0),
    (s) => s.live!.elevationGainFt!,
  );
  if (s == null) return null;
  return SportRecord(
    slot: slot,
    value: '${_thousands(s.live!.elevationGainFt!.round())} ft',
    date: s.date,
    show: s,
    detail: [
      s.live?.routeName,
      showDistanceText(s),
    ].whereType<String>().where((t) => t.isNotEmpty).join(' · '),
  );
}

SportRecord? _session(SportRecordSlot slot, List<Show> shows, _Best best) {
  final s = best(
    shows.where((s) => s.durationSeconds > 0),
    (s) => s.durationSeconds.toDouble(),
  );
  if (s == null) return null;
  return SportRecord(
    slot: slot,
    value: formatDuration(s.durationSeconds),
    date: s.date,
    show: s,
    detail: [
      if (s.sport == Sport.other) s.sportLabel,
      s.workoutType.label,
    ].join(' · '),
  );
}

SportRecord? _busiestWeek(SportRecordSlot slot, List<Show> shows) {
  final counts = <DateTime, int>{};
  final seconds = <DateTime, int>{};
  for (final s in shows) {
    final w = weekStart(s.date);
    counts[w] = (counts[w] ?? 0) + 1;
    seconds[w] = (seconds[w] ?? 0) + s.durationSeconds;
  }
  DateTime? top;
  for (final w in counts.keys) {
    // Weeks come in date order, so ">" keeps the earliest on a tie.
    if (top == null || counts[w]! > counts[top]!) top = w;
  }
  if (top == null) return null;
  final n = counts[top]!;
  final time = seconds[top]!;
  return SportRecord(
    slot: slot,
    value: n == 1 ? '1 session' : '$n sessions',
    date: top,
    periodShowCount: n,
    detail: time > 0 ? '${formatDuration(time)} in all' : null,
  );
}

/// How many Gold Records are pressed out of how many slots, over every
/// Genre the runner has ([recordGenres]). For an all-Run Setlist this is
/// the Run records alone, as before Genres.
({int pressed, int total}) goldRecordTally(List<Show> shows) {
  var pressed = 0, total = 0;
  for (final g in recordGenres(shows)) {
    if (g == Sport.run) {
      pressed += computeGoldRecords(shows).length;
      total += RecordKind.values.length;
    } else {
      pressed += computeSportRecords(shows, g).length;
      total += sportRecordSlots(g).length;
    }
  }
  return (pressed: pressed, total: total);
}
