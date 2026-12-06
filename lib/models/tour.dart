import 'entity.dart';
import 'enums.dart';
import 'json_utils.dart';
import 'sport.dart';
import 'tour_sport.dart';
import 'track.dart';

export 'tour_sport.dart';

/// 26.2 miles, as the Tour models store it.
const double kFullMarathonMiles = 26.2;

/// What the runner is aiming for on Opening Night.
enum TourGoal {
  finish('Finish strong', 'Cross the line feeling good'),
  targetTime('Target time', 'Chase a finish time'),
  bq('Boston qualifier', 'Run your BQ standard');

  const TourGoal(this.label, this.subtitle);
  final String label;
  final String subtitle;

  static TourGoal fromName(String? name) => TourGoal.values.firstWhere(
    (v) => v.name == name,
    orElse: () => TourGoal.finish,
  );
}

/// The race on Opening Night. Each distance has its own plan rules in
/// lib/logic/tour_builder.dart.
enum RaceDistance {
  fiveK('5K', '5K', 3.10686, '3.1 miles'),
  tenK('10K', '10K', 6.21371, '6.2 miles'),
  half('Half Marathon', 'Half', 13.1094, '13.1 miles'),
  marathon('Marathon', 'Marathon', 26.2188, '26.2 miles');

  const RaceDistance(this.label, this.shortLabel, this.miles, this.milesText);
  final String label;

  /// For chips and badges, e.g. "Half".
  final String shortLabel;
  final double miles;
  final String milesText;

  /// Tours made before distances existed are marathons.
  static RaceDistance fromName(String? name) => RaceDistance.values.firstWhere(
    (v) => v.name == name,
    orElse: () => RaceDistance.marathon,
  );
}

/// Base / Build / Peak / Taper.
enum TourPhase {
  rehearsals('Rehearsals', 'Easy miles to build the base'),
  onTheRoad('On the Road', 'Mileage climbs, tempo runs start'),
  headlineLeg('Headline Leg', 'Peak weeks and the longest Headliners'),
  soundcheck('Soundcheck', 'Taper: less volume, fresh legs');

  const TourPhase(this.label, this.subtitle);
  final String label;
  final String subtitle;

  static TourPhase fromName(String? name) => TourPhase.values.firstWhere(
    (v) => v.name == name,
    orElse: () => TourPhase.rehearsals,
  );
}

/// Where the runner would rather train.
enum VenuePreference {
  live('Mostly Live Shows', 'Outdoors whenever possible'),
  studio('Mostly Studio Sessions', 'Treadmill for most runs'),
  mix('A mix of both', 'Treadmill for workouts, outside for Headliners');

  const VenuePreference(this.label, this.subtitle);
  final String label;
  final String subtitle;

  static VenuePreference fromName(String? name) => VenuePreference.values
      .firstWhere((v) => v.name == name, orElse: () => VenuePreference.live);
}

/// A recent race used to predict the Opening Night time.
class RaceResult {
  const RaceResult({required this.distanceMiles, required this.timeSeconds});

  final double distanceMiles;
  final int timeSeconds;

  Map<String, Object?> toJson() => {
    'distanceMiles': distanceMiles,
    'timeSeconds': timeSeconds,
  };

  static RaceResult? fromJson(Map<String, Object?>? json) {
    if (json == null) return null;
    final d = asDouble(json['distanceMiles']);
    final t = asInt(json['timeSeconds']);
    if (d <= 0 || t <= 0) return null;
    return RaceResult(distanceMiles: d, timeSeconds: t);
  }
}

/// The answers from the "Book The Tour" quiz.
class TourSetup {
  const TourSetup({
    required this.raceDate,
    required this.goal,
    this.raceDistance = RaceDistance.marathon,
    required this.currentWeeklyMiles,
    required this.longestRecentRunMiles,
    required this.daysPerWeek,
    required this.headlinerWeekday,
    required this.venuePreference,
    this.goalTimeSeconds,
    this.recentRace,
    this.easyPaceSecondsPerMile,
    this.sport = TourSport.run,
    this.event,
    this.eventMiles,
    this.eventClimbFeet,
    this.weeklyMinutes,
    this.longestMinutes,
    this.swim500Seconds,
    this.rideMph,
    this.row500Seconds,
    this.unknownFields = const {},
  });

  /// Keys this build reads inside `setup`. Anything else came from a newer
  /// build and is saved back untouched ([unknownFields]).
  static const knownKeys = {
    'raceDate',
    'raceDistance',
    'goal',
    'goalTimeSeconds',
    'currentWeeklyMiles',
    'longestRecentRunMiles',
    'recentRace',
    'easyPaceSecondsPerMile',
    'daysPerWeek',
    'headlinerWeekday',
    'venuePreference',
    'eventMiles',
    'eventClimbFeet',
    'weeklyMinutes',
    'longestMinutes',
    'swim500Seconds',
    'rideMph',
    'row500Seconds',
  };

  /// The Tour type. Saved top level on the Tour (`sport`), not in `setup`.
  final TourSport sport;

  /// Opening Night for a non-running Tour. Saved top level (`event`). Null
  /// for running Tours (they use [raceDistance]) and Residencies.
  final TourEvent? event;

  /// Hike: the big hike's miles and elevation gain.
  final double? eventMiles;
  final int? eventClimbFeet;

  /// Triathlon and Residency: training time a week now, and the longest
  /// recent session, in minutes. (Distance Genres use
  /// [currentWeeklyMiles] and [longestRecentRunMiles], in miles; swims are
  /// stored in miles too.)
  final double? weeklyMinutes;
  final double? longestMinutes;

  /// Swim (and triathlon): a 500 yard test time.
  final int? swim500Seconds;

  /// Ride (and triathlon): recent average speed.
  final double? rideMph;

  /// Row: 2K split, seconds per 500 m.
  final double? row500Seconds;

  /// Setup fields from a newer app build, kept as they are.
  final Map<String, Object?> unknownFields;

  /// Opening Night, a local calendar date (no time).
  final DateTime raceDate;
  final RaceDistance raceDistance;
  final TourGoal goal;

  /// Set for targetTime and bq goals, for [raceDistance].
  final int? goalTimeSeconds;
  final double currentWeeklyMiles;
  final double longestRecentRunMiles;
  final RaceResult? recentRace;

  /// Only asked when there's no race and no goal time to set paces from.
  final double? easyPaceSecondsPerMile;

  /// 3 to 6.
  final int daysPerWeek;

  /// DateTime.monday (1) to DateTime.sunday (7).
  final int headlinerWeekday;
  final VenuePreference venuePreference;

  Map<String, Object?> toJson() => {
    ...unknownFields,
    'raceDate': dateOnlyString(raceDate),
    'raceDistance': raceDistance.name,
    'goal': goal.name,
    'goalTimeSeconds': goalTimeSeconds,
    'currentWeeklyMiles': currentWeeklyMiles,
    'longestRecentRunMiles': longestRecentRunMiles,
    'recentRace': recentRace?.toJson(),
    'easyPaceSecondsPerMile': easyPaceSecondsPerMile,
    'daysPerWeek': daysPerWeek,
    'headlinerWeekday': headlinerWeekday,
    'venuePreference': venuePreference.name,
    // Genre answers: only written when set, so running setups save exactly
    // as before.
    if (eventMiles != null) 'eventMiles': eventMiles,
    if (eventClimbFeet != null) 'eventClimbFeet': eventClimbFeet,
    if (weeklyMinutes != null) 'weeklyMinutes': weeklyMinutes,
    if (longestMinutes != null) 'longestMinutes': longestMinutes,
    if (swim500Seconds != null) 'swim500Seconds': swim500Seconds,
    if (rideMph != null) 'rideMph': rideMph,
    if (row500Seconds != null) 'row500Seconds': row500Seconds,
  };

  /// [sport] and [event] come from the Tour's top level.
  factory TourSetup.fromJson(
    Map<String, Object?> json, {
    TourSport sport = TourSport.run,
    TourEvent? event,
  }) => TourSetup(
    raceDate: parseDateOnly(json['raceDate']) ?? DateTime.now(),
    raceDistance: RaceDistance.fromName(asStringOrNull(json['raceDistance'])),
    goal: TourGoal.fromName(asStringOrNull(json['goal'])),
    goalTimeSeconds: json['goalTimeSeconds'] == null
        ? null
        : asInt(json['goalTimeSeconds']),
    currentWeeklyMiles: asDouble(json['currentWeeklyMiles']),
    longestRecentRunMiles: asDouble(json['longestRecentRunMiles']),
    recentRace: RaceResult.fromJson(asMap(json['recentRace'])),
    easyPaceSecondsPerMile: asDoubleOrNull(json['easyPaceSecondsPerMile']),
    daysPerWeek: asInt(json['daysPerWeek'], 4).clamp(3, 6),
    headlinerWeekday: asInt(json['headlinerWeekday'], 7).clamp(1, 7),
    venuePreference: VenuePreference.fromName(
      asStringOrNull(json['venuePreference']),
    ),
    sport: sport,
    event: event,
    eventMiles: asDoubleOrNull(json['eventMiles']),
    eventClimbFeet: json['eventClimbFeet'] == null
        ? null
        : asInt(json['eventClimbFeet']),
    weeklyMinutes: asDoubleOrNull(json['weeklyMinutes']),
    longestMinutes: asDoubleOrNull(json['longestMinutes']),
    swim500Seconds: json['swim500Seconds'] == null
        ? null
        : asInt(json['swim500Seconds']),
    rideMph: asDoubleOrNull(json['rideMph']),
    row500Seconds: asDoubleOrNull(json['row500Seconds']),
    unknownFields: {
      for (final e in json.entries)
        if (!knownKeys.contains(e.key)) e.key: e.value,
    },
  );

  /// Opening Night's distance in miles: the event's, the hike's, or the
  /// race's. Zero for Residencies and triathlons.
  double get eventDistanceMiles {
    final e = event;
    if (sport.isRun || e == null) {
      return sport.isRun ? raceDistance.miles : 0;
    }
    if (e == TourEvent.bigHike) return eventMiles ?? 0;
    return e.miles;
  }
}

/// Training paces in seconds per mile. Null on effort-only Tours.
class TourPaces {
  const TourPaces({
    required this.predictedMarathonSeconds,
    required this.marathon,
    required this.easySlow,
    required this.easyFast,
    required this.tempo,
    required this.interval,
    required this.source,
    this.raceMiles = kFullMarathonMiles,
    double? race,
  }) : race = race ?? marathon;

  /// Marathon-equivalent time. Easy, tempo and interval paces come from it
  /// whatever the race distance.
  final int predictedMarathonSeconds;

  /// Marathon pace.
  final double marathon;

  /// Opening Night pace for a race of [raceMiles]. Same as [marathon] on a
  /// marathon Tour.
  final double race;
  final double raceMiles;

  /// Predicted finish time for Opening Night.
  int get predictedRaceSeconds => (race * raceMiles).round();

  /// Easy runs and Headliners fall between these two paces.
  final double easySlow;
  final double easyFast;
  final double tempo;
  final double interval;

  /// Where the paces came from: "recentRace", "goalTime" or "easyPace".
  final String source;

  /// Middle of the easy range, used for planning time and treadmill speed.
  double get easy => (easySlow + easyFast) / 2;

  Map<String, Object?> toJson() => {
    'predictedMarathonSeconds': predictedMarathonSeconds,
    'marathon': marathon,
    'easySlow': easySlow,
    'easyFast': easyFast,
    'tempo': tempo,
    'interval': interval,
    'source': source,
    'race': race,
    'raceMiles': raceMiles,
  };

  static TourPaces? fromJson(Map<String, Object?>? json) {
    if (json == null) return null;
    return TourPaces(
      predictedMarathonSeconds: asInt(json['predictedMarathonSeconds']),
      marathon: asDouble(json['marathon']),
      easySlow: asDouble(json['easySlow']),
      easyFast: asDouble(json['easyFast']),
      tempo: asDouble(json['tempo']),
      interval: asDouble(json['interval']),
      source: asStringOrNull(json['source']) ?? 'goalTime',
      race: asDoubleOrNull(json['race']),
      raceMiles: asDoubleOrNull(json['raceMiles']) ?? kFullMarathonMiles,
    );
  }
}

/// One run on the Tour Schedule.
class PlannedShow {
  const PlannedShow({
    required this.id,
    required this.date,
    required this.workoutType,
    required this.distanceMiles,
    required this.venue,
    required this.title,
    this.detail,
    this.targetPaceSecondsPerMile,
    this.plannedDurationSeconds,
    this.tracks = const [],
    this.rescheduledFrom,
    this.skipped = false,
    this.sport,
    this.climbFeet,
    this.medley = false,
    this.unknownFields = const {},
  });

  static const knownKeys = {
    'id',
    'date',
    'workoutType',
    'distanceMiles',
    'venue',
    'title',
    'detail',
    'targetPaceSecondsPerMile',
    'plannedDurationSeconds',
    'tracks',
    'rescheduledFrom',
    'skipped',
    'sport',
    'climbFeet',
    'medley',
  };

  final String id;

  /// The Genre. Null means the Tour's own ([sportIn]); running Tours never
  /// set it. A triathlon sets it on every Show (swim, ride or run).
  final Sport? sport;

  /// Hikes: planned elevation gain in feet.
  final int? climbFeet;

  /// Part of a triathlon Medley: a ride straight into a run.
  final bool medley;

  /// Fields from a newer app build, kept as they are.
  final Map<String, Object?> unknownFields;

  /// This Show's Genre on [tour].
  Sport sportIn(Tour tour) => sport ?? tour.sport.mainSport;

  /// Local calendar date.
  final DateTime date;
  final WorkoutType workoutType;
  final double distanceMiles;
  final Venue venue;

  /// Short name, e.g. "Tempo" or "Headliner".
  final String title;

  /// What to do, e.g. "1 mi easy, 3 mi at tempo, 1 mi easy".
  final String? detail;

  /// Main pace of the run. Null on effort-only Tours.
  final double? targetPaceSecondsPerMile;

  /// Expected time at the planned paces.
  final int? plannedDurationSeconds;

  /// Ready-made treadmill program for Studio Sessions.
  final List<Track> tracks;

  /// The original date, when the Tour Manager moved a missed run.
  final DateTime? rescheduledFrom;

  /// Dropped from the week (missed with no room to move it).
  final bool skipped;

  bool get isRace => workoutType == WorkoutType.race;

  PlannedShow copyWith({
    DateTime? date,
    WorkoutType? workoutType,
    double? distanceMiles,
    String? title,
    String? detail,
    double? targetPaceSecondsPerMile,
    int? plannedDurationSeconds,
    List<Track>? tracks,
    DateTime? rescheduledFrom,
    bool? skipped,
  }) => PlannedShow(
    id: id,
    date: date ?? this.date,
    workoutType: workoutType ?? this.workoutType,
    distanceMiles: distanceMiles ?? this.distanceMiles,
    venue: venue,
    title: title ?? this.title,
    detail: detail ?? this.detail,
    targetPaceSecondsPerMile:
        targetPaceSecondsPerMile ?? this.targetPaceSecondsPerMile,
    plannedDurationSeconds:
        plannedDurationSeconds ?? this.plannedDurationSeconds,
    tracks: tracks ?? this.tracks,
    rescheduledFrom: rescheduledFrom ?? this.rescheduledFrom,
    skipped: skipped ?? this.skipped,
    sport: sport,
    climbFeet: climbFeet,
    medley: medley,
    unknownFields: unknownFields,
  );

  Map<String, Object?> toJson() => {
    ...unknownFields,
    'id': id,
    'date': dateOnlyString(date),
    'workoutType': workoutType.name,
    'distanceMiles': distanceMiles,
    'venue': venue.name,
    'title': title,
    'detail': detail,
    'targetPaceSecondsPerMile': targetPaceSecondsPerMile,
    'plannedDurationSeconds': plannedDurationSeconds,
    'tracks': tracks.map((t) => t.toJson()).toList(),
    'rescheduledFrom': rescheduledFrom == null
        ? null
        : dateOnlyString(rescheduledFrom!),
    'skipped': skipped,
    if (sport != null) 'sport': sport!.name,
    if (climbFeet != null) 'climbFeet': climbFeet,
    if (medley) 'medley': true,
  };

  factory PlannedShow.fromJson(Map<String, Object?> json) => PlannedShow(
    id: '${json['id']}',
    date: parseDateOnly(json['date']) ?? DateTime.now(),
    workoutType: WorkoutType.fromName(asStringOrNull(json['workoutType'])),
    distanceMiles: asDouble(json['distanceMiles']),
    venue: Venue.fromName(asStringOrNull(json['venue'])),
    title: asStringOrNull(json['title']) ?? 'Show',
    detail: asStringOrNull(json['detail']),
    targetPaceSecondsPerMile: asDoubleOrNull(json['targetPaceSecondsPerMile']),
    plannedDurationSeconds: json['plannedDurationSeconds'] == null
        ? null
        : asInt(json['plannedDurationSeconds']),
    tracks: asMapList(json['tracks']).map(Track.fromJson).toList(),
    rescheduledFrom: parseDateOnly(json['rescheduledFrom']),
    skipped: json['skipped'] == true,
    sport: json['sport'] == null
        ? null
        : Sport.fromName(asStringOrNull(json['sport'])),
    climbFeet: json['climbFeet'] == null ? null : asInt(json['climbFeet']),
    medley: json['medley'] == true,
    unknownFields: {
      for (final e in json.entries)
        if (!knownKeys.contains(e.key)) e.key: e.value,
    },
  );
}

/// Seven days of the Tour. The last week ends on Opening Night.
class TourWeek {
  const TourWeek({
    required this.number,
    required this.startDate,
    required this.phase,
    required this.isRestStop,
    required this.shows,
  });

  /// 1-based.
  final int number;
  final DateTime startDate;
  final TourPhase phase;
  final bool isRestStop;
  final List<PlannedShow> shows;

  DateTime get endDate =>
      DateTime(startDate.year, startDate.month, startDate.day + 6);

  /// Skipped runs don't count toward the week's miles.
  double get plannedMiles => shows
      .where((s) => !s.skipped)
      .fold(0.0, (sum, s) => sum + s.distanceMiles);

  /// Planned time, for Tours measured in hours (triathlon, Residency).
  int get plannedSeconds => shows
      .where((s) => !s.skipped)
      .fold(0, (sum, s) => sum + (s.plannedDurationSeconds ?? 0));

  TourWeek copyWith({bool? isRestStop, List<PlannedShow>? shows}) => TourWeek(
    number: number,
    startDate: startDate,
    phase: phase,
    isRestStop: isRestStop ?? this.isRestStop,
    shows: shows ?? this.shows,
  );

  PlannedShow? get headliner {
    for (final s in shows) {
      if (s.workoutType == WorkoutType.long) return s;
    }
    return null;
  }

  bool contains(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(startDate) && !d.isAfter(endDate);
  }

  Map<String, Object?> toJson() => {
    'number': number,
    'startDate': dateOnlyString(startDate),
    'phase': phase.name,
    'isRestStop': isRestStop,
    'shows': shows.map((s) => s.toJson()).toList(),
  };

  factory TourWeek.fromJson(Map<String, Object?> json) => TourWeek(
    number: asInt(json['number'], 1),
    startDate: parseDateOnly(json['startDate']) ?? DateTime.now(),
    phase: TourPhase.fromName(asStringOrNull(json['phase'])),
    isRestStop: json['isRestStop'] == true,
    shows: asMapList(json['shows']).map(PlannedShow.fromJson).toList(),
  );
}

/// What kind of change the Tour Manager made.
enum AdjustmentKind {
  rescheduled('Moved a missed Show'),
  skipped('Skipped a missed Show'),
  lighterWeek('Made a week a Rest Stop'),
  paces('Updated paces');

  const AdjustmentKind(this.label);
  final String label;

  static AdjustmentKind fromName(String? name) => AdjustmentKind.values
      .firstWhere((v) => v.name == name, orElse: () => AdjustmentKind.paces);
}

/// One change the runner accepted from the Tour Manager.
class TourAdjustment {
  const TourAdjustment({
    required this.kind,
    required this.at,
    required this.note,
  });

  final AdjustmentKind kind;
  final DateTime at;

  /// What changed, e.g. "Tempo moved from Tue 17 Nov to Thu 19 Nov".
  final String note;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'at': utcString(at),
    'note': note,
  };

  factory TourAdjustment.fromJson(Map<String, Object?> json) => TourAdjustment(
    kind: AdjustmentKind.fromName(asStringOrNull(json['kind'])),
    at: parseDate(json['at']) ?? DateTime.now().toUtc(),
    note: asStringOrNull(json['note']) ?? '',
  );
}

/// A Crew friend's race, handed to "Book The Tour" so you can book a Tour
/// featuring them. Two Tours are co-headlined when race date and distance
/// match.
class TourFeaturing {
  const TourFeaturing({
    required this.userId,
    required this.stageName,
    required this.raceDate,
    required this.raceDistance,
    this.tourName,
    this.sport = TourSport.run,
    this.event,
  });

  final String userId;
  final String stageName;
  final DateTime raceDate;
  final RaceDistance raceDistance;
  final String? tourName;

  /// Their Tour's Genre and event (missing = a running Tour).
  final TourSport sport;
  final TourEvent? event;

  /// "Half Marathon", "Century", "Yoga Residency".
  String get raceLabel => tourRaceLabel(sport, event, raceDistance);

  Map<String, Object?> toJson() => {'userId': userId, 'stageName': stageName};

  /// Only who it features is stored on the Tour; the race is in its setup.
  static ({String userId, String stageName})? fromJson(
    Map<String, Object?>? json,
  ) {
    final id = asStringOrNull(json?['userId']);
    if (json == null || id == null) return null;
    return (userId: id, stageName: asStringOrNull(json['stageName']) ?? '');
  }
}

/// True when two Tours race the same Opening Night: same Genre, same event
/// (the race distance for running Tours) and same date.
bool sameRace(
  DateTime aDate,
  RaceDistance aDistance,
  DateTime bDate,
  RaceDistance bDistance, {
  TourSport aSport = TourSport.run,
  TourEvent? aEvent,
  TourSport bSport = TourSport.run,
  TourEvent? bEvent,
}) =>
    aSport == bSport &&
    (aSport.isRun ? aDistance == bDistance : aEvent == bEvent) &&
    aDate.year == bDate.year &&
    aDate.month == bDate.month &&
    aDate.day == bDate.day;

/// What a Tour is for, in a few words: "Half Marathon", "Century",
/// "Olympic triathlon", "Yoga Residency".
String tourRaceLabel(TourSport sport, TourEvent? event, RaceDistance d) {
  if (sport.isRun) return d.label;
  if (sport.isResidency) return '${sport.label} Residency';
  return event?.label ?? sport.label;
}

/// A training plan: every week from the first Rehearsal to Opening Night.
class Tour implements Entity {
  const Tour({
    required this.id,
    required this.name,
    required this.setup,
    required this.weeks,
    required this.createdAt,
    required this.updatedAt,
    this.paces,
    this.warnings = const [],
    this.adjustments = const [],
    this.dismissed = const [],
    this.featuring,
    this.deletedAt,
    this.legPaces = const {},
    this.unknownFields = const {},
  });

  /// Top-level keys this build reads. Anything else came from a newer build
  /// and is saved back untouched ([unknownFields]).
  static const knownKeys = {
    'schemaVersion',
    'id',
    'name',
    'setup',
    'paces',
    'weeks',
    'warnings',
    'adjustments',
    'dismissed',
    'featuring',
    'createdAt',
    'updatedAt',
    'deletedAt',
    'sport',
    'event',
    'legPaces',
  };

  @override
  final String id;
  final String name;

  /// The Tour type (missing = run). Lives on [setup] in memory and is saved
  /// top level, where the server reads it.
  TourSport get sport => setup.sport;

  /// Opening Night's event for non-running Tours (saved top level).
  TourEvent? get event => setup.event;

  /// "Half Marathon", "Century", "Yoga Residency".
  String get raceLabel => tourRaceLabel(sport, event, setup.raceDistance);

  /// A triathlon's paces, one set per Genre (swim, ride, run). Single-Genre
  /// Tours keep theirs in [paces].
  final Map<Sport, TourPaces> legPaces;

  /// Fields from a newer app build, kept as they are.
  final Map<String, Object?> unknownFields;

  /// Paces for [s] on this Tour, or null (by feel).
  TourPaces? pacesFor(Sport s) =>
      sport.isTriathlon ? legPaces[s] : (sport.counts(s) ? paces : null);

  /// Whether a Show of Genre [s] counts toward this Tour.
  bool counts(Sport s) => sport.counts(s);

  /// The Crew friend this Tour was booked featuring, if any.
  final ({String userId, String stageName})? featuring;
  final TourSetup setup;
  final TourPaces? paces;
  final List<TourWeek> weeks;

  /// Notes from the builder, e.g. "Short Tour". Shown on the schedule.
  final List<String> warnings;

  /// Changes accepted from the Tour Manager, oldest first.
  final List<TourAdjustment> adjustments;

  /// Tour Manager suggestion keys the runner said "Not now" to.
  final List<String> dismissed;

  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;

  @override
  bool get isDeleted => deletedAt != null;

  DateTime get raceDate => setup.raceDate;
  DateTime get startDate => weeks.first.startDate;

  Iterable<PlannedShow> get allShows => weeks.expand((w) => w.shows);

  PlannedShow? showById(String id) {
    for (final s in allShows) {
      if (s.id == id) return s;
    }
    return null;
  }

  TourWeek? weekOf(String plannedShowId) {
    for (final w in weeks) {
      if (w.shows.any((s) => s.id == plannedShowId)) return w;
    }
    return null;
  }

  /// The week [day] falls in, or null before or after the Tour.
  TourWeek? weekContaining(DateTime day) {
    for (final w in weeks) {
      if (w.contains(day)) return w;
    }
    return null;
  }

  Tour copyWith({
    DateTime? updatedAt,
    DateTime? deletedAt,
    TourPaces? paces,
    List<TourWeek>? weeks,
    List<TourAdjustment>? adjustments,
    List<String>? dismissed,
    Map<Sport, TourPaces>? legPaces,
  }) => Tour(
    id: id,
    name: name,
    setup: setup,
    paces: paces ?? this.paces,
    weeks: weeks ?? this.weeks,
    warnings: warnings,
    adjustments: adjustments ?? this.adjustments,
    dismissed: dismissed ?? this.dismissed,
    featuring: featuring,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
    legPaces: legPaces ?? this.legPaces,
    unknownFields: unknownFields,
  );

  @override
  Map<String, Object?> toJson() => {
    // Fields from newer builds first, so this build's own fields win.
    ...unknownFields,
    'schemaVersion': kSchemaVersion,
    'id': id,
    'name': name,
    'setup': setup.toJson(),
    'paces': paces?.toJson(),
    'weeks': weeks.map((w) => w.toJson()).toList(),
    'warnings': warnings,
    'adjustments': adjustments.map((a) => a.toJson()).toList(),
    'dismissed': dismissed,
    if (featuring != null)
      'featuring': {
        'userId': featuring!.userId,
        'stageName': featuring!.stageName,
      },
    'createdAt': utcString(createdAt),
    'updatedAt': utcString(updatedAt),
    'deletedAt': deletedAt == null ? null : utcString(deletedAt!),
    // Top level, where the server reads them. Running Tours write neither,
    // so they save exactly as they did before Genres.
    if (!sport.isRun) 'sport': sport.name,
    if (!sport.isRun && event != null) 'event': event!.key,
    if (legPaces.isNotEmpty)
      'legPaces': {
        for (final e in legPaces.entries) e.key.name: e.value.toJson(),
      },
  };

  factory Tour.fromJson(Map<String, Object?> json) {
    final created = parseDate(json['createdAt']) ?? DateTime.now().toUtc();
    final rawWarnings = json['warnings'];
    final rawDismissed = json['dismissed'];
    final sport = TourSport.fromName(asStringOrNull(json['sport']));
    final legs = asMap(json['legPaces']) ?? const {};
    return Tour(
      id: '${json['id']}',
      name: asStringOrNull(json['name']) ?? 'The Tour',
      setup: TourSetup.fromJson(
        asMap(json['setup']) ?? const {},
        sport: sport,
        event: TourEvent.fromKey(sport, asStringOrNull(json['event'])),
      ),
      paces: TourPaces.fromJson(asMap(json['paces'])),
      weeks: asMapList(json['weeks']).map(TourWeek.fromJson).toList(),
      warnings: rawWarnings is List
          ? rawWarnings.map((w) => '$w').toList()
          : const [],
      adjustments: asMapList(json['adjustments'])
          .map(TourAdjustment.fromJson)
          .toList(),
      dismissed: rawDismissed is List
          ? rawDismissed.map((d) => '$d').toList()
          : const [],
      featuring: TourFeaturing.fromJson(asMap(json['featuring'])),
      createdAt: created,
      updatedAt: parseDate(json['updatedAt']) ?? created,
      deletedAt: parseDate(json['deletedAt']),
      legPaces: {
        for (final e in legs.entries)
          Sport.fromName(e.key): ?TourPaces.fromJson(asMap(e.value)),
      },
      unknownFields: {
        for (final e in json.entries)
          if (!knownKeys.contains(e.key)) e.key: e.value,
      },
    );
  }
}
