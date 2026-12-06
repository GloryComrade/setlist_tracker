/// Genres: the sport a Show is. Running was the only one until build 7.
///
/// Saved by [Sport.name] (e.g. "ride"). A record with no `sport` is a Run,
/// which is every record saved before Genres, so nothing old is rewritten.
library;

/// How a Genre's distance and pace read on screen. Every Genre still stores
/// its distance in miles (`distanceMiles`); only the screen converts.
enum DistanceUnit {
  /// Miles, "6.2 mi".
  miles,

  /// Yards, "1,650 yd" (swims).
  yards,

  /// No distance: the Show is logged by time only.
  none,
}

enum PaceStyle {
  /// Minutes per mile, "8:30 /mi".
  perMile,

  /// Miles per hour, "18.2 mph".
  mph,

  /// Minutes per 100 yards, "1:52 /100 yd".
  per100Yards,

  /// Minutes per 500 meters, "2:05 /500 m" (what every rowing machine shows).
  per500Meters,

  /// No pace.
  none,
}

enum Sport {
  run(
    label: 'Run',
    plural: 'Runs',
    unit: DistanceUnit.miles,
    pace: PaceStyle.perMile,
    studio: 'Treadmill',
    live: 'Outdoor',
  ),
  walk(
    label: 'Walk',
    plural: 'Walks',
    unit: DistanceUnit.miles,
    pace: PaceStyle.perMile,
    studio: 'Treadmill',
    live: 'Outdoor',
  ),
  hike(
    label: 'Hike',
    plural: 'Hikes',
    unit: DistanceUnit.miles,
    pace: PaceStyle.perMile,
    studio: null,
    live: 'Trail',
  ),
  ride(
    label: 'Ride',
    plural: 'Rides',
    unit: DistanceUnit.miles,
    pace: PaceStyle.mph,
    studio: 'Trainer',
    live: 'Outdoor',
  ),
  swim(
    label: 'Swim',
    plural: 'Swims',
    unit: DistanceUnit.yards,
    pace: PaceStyle.per100Yards,
    studio: 'Pool',
    live: 'Open water',
  ),
  row(
    label: 'Row',
    plural: 'Rows',
    unit: DistanceUnit.miles,
    pace: PaceStyle.per500Meters,
    studio: 'Rowing machine',
    live: 'On the water',
  ),
  strength(
    label: 'Strength',
    plural: 'Strength sessions',
    unit: DistanceUnit.none,
    pace: PaceStyle.none,
    studio: 'Gym',
    live: null,
  ),
  hiit(
    label: 'HIIT',
    plural: 'HIIT sessions',
    unit: DistanceUnit.none,
    pace: PaceStyle.none,
    studio: 'Gym',
    live: 'Outdoor',
  ),
  yoga(
    label: 'Yoga',
    plural: 'Yoga sessions',
    unit: DistanceUnit.none,
    pace: PaceStyle.none,
    studio: 'Studio',
    live: 'Outdoor',
  ),
  other(
    label: 'Other',
    plural: 'Other workouts',
    unit: DistanceUnit.miles,
    pace: PaceStyle.none,
    studio: 'Indoors',
    live: 'Outdoors',
  );

  const Sport({
    required this.label,
    required this.plural,
    required this.unit,
    required this.pace,
    required this.studio,
    required this.live,
  });

  final String label;
  final String plural;
  final DistanceUnit unit;
  final PaceStyle pace;

  /// What a Studio Session (indoors) is for this Genre, e.g. "Trainer".
  /// Null when the Genre is outdoors only.
  final String? studio;

  /// What a Live Show (outdoors) is for this Genre, e.g. "Open water".
  /// Null when the Genre is indoors only.
  final String? live;

  bool get hasDistance => unit != DistanceUnit.none;
  bool get hasStudio => studio != null;
  bool get hasLive => live != null;

  /// Treadmill-style Tracks (speed per segment): runs, walks and rides.
  bool get hasTracks =>
      this == Sport.run || this == Sport.walk || this == Sport.ride;

  /// Treadmill incline: runs and walks.
  bool get hasIncline => this == Sport.run || this == Sport.walk;

  /// Go Live (GPS recorder) on iPhone.
  bool get canGoLive =>
      this == Sport.run ||
      this == Sport.walk ||
      this == Sport.hike ||
      this == Sport.ride ||
      this == Sport.row;

  /// Missing or unknown names are Runs: every Show from before Genres.
  static Sport fromName(String? name) =>
      Sport.values.firstWhere((v) => v.name == name, orElse: () => Sport.run);
}

/// Extra numbers some Genres log. All optional; saved as the Show's
/// `extras` object, which older app builds never see or erase.
class ShowExtras {
  const ShowExtras({
    this.avgWatts,
    this.cadence,
    this.laps,
    this.poolLengthYd,
    this.stroke,
    this.strokeRate,
    this.strengthFocus,
  });

  /// Rides: average power.
  final int? avgWatts;

  /// Rides: average cadence (rpm).
  final int? cadence;

  /// Pool swims.
  final int? laps;
  final int? poolLengthYd;
  final SwimStroke? stroke;

  /// Rows: strokes per minute.
  final int? strokeRate;

  /// Strength.
  final StrengthFocus? strengthFocus;

  bool get isEmpty =>
      avgWatts == null &&
      cadence == null &&
      laps == null &&
      poolLengthYd == null &&
      stroke == null &&
      strokeRate == null &&
      strengthFocus == null;

  Map<String, Object?> toJson() => {
    if (avgWatts != null) 'avgWatts': avgWatts,
    if (cadence != null) 'cadence': cadence,
    if (laps != null) 'laps': laps,
    if (poolLengthYd != null) 'poolLengthYd': poolLengthYd,
    if (stroke != null) 'stroke': stroke!.name,
    if (strokeRate != null) 'strokeRate': strokeRate,
    if (strengthFocus != null) 'strengthFocus': strengthFocus!.name,
  };

  static ShowExtras? fromJson(Map<String, Object?>? json) {
    if (json == null) return null;
    int? n(Object? v) => v is num ? v.round() : int.tryParse('${v ?? ''}');
    final e = ShowExtras(
      avgWatts: n(json['avgWatts']),
      cadence: n(json['cadence']),
      laps: n(json['laps']),
      poolLengthYd: n(json['poolLengthYd']),
      stroke: SwimStroke.fromName(json['stroke'] as String?),
      strokeRate: n(json['strokeRate']),
      strengthFocus: StrengthFocus.fromName(json['strengthFocus'] as String?),
    );
    return e.isEmpty ? null : e;
  }
}

enum SwimStroke {
  free('Freestyle'),
  back('Backstroke'),
  breast('Breaststroke'),
  fly('Butterfly'),
  mixed('Mixed');

  const SwimStroke(this.label);
  final String label;

  static SwimStroke? fromName(String? name) {
    for (final s in SwimStroke.values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

enum StrengthFocus {
  upper('Upper body'),
  lower('Lower body'),
  full('Full body'),
  core('Core');

  const StrengthFocus(this.label);
  final String label;

  static StrengthFocus? fromName(String? name) {
    for (final s in StrengthFocus.values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

const double kYardsPerMile = 1760;
const double kMetersPerMile = 1609.344;
