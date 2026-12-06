import '../logic/show_math.dart';
import 'entity.dart';
import 'enums.dart';
import 'json_utils.dart';
import 'song.dart';
import 'sport.dart';
import 'venue_details.dart';

/// One workout: a run, ride, swim or any other Genre ([sport]).
class Show implements Entity {
  const Show({
    required this.id,
    required this.date,
    required this.venue,
    required this.workoutType,
    required this.distanceMiles,
    required this.durationSeconds,
    required this.effort,
    required this.feel,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.notes,
    this.gearId,
    this.song,
    this.studio,
    this.live,
    this.plannedShowId,
    this.healthWorkoutId,
    this.crewPrivate = false,
    this.sport = Sport.run,
    this.sportName,
    this.extras,
    this.unknownFields = const {},
  });

  /// Keys this build reads. Anything else in a saved Show came from a newer
  /// build and is kept as it is ([unknownFields]).
  static const knownKeys = {
    'schemaVersion',
    'id',
    'date',
    'venue',
    'workoutType',
    'distanceMiles',
    'durationSeconds',
    'effort',
    'feel',
    'notes',
    'gearId',
    'song',
    'studio',
    'live',
    'plannedShowId',
    'healthWorkoutId',
    'crewPrivate',
    'sport',
    'sportName',
    'extras',
    'createdAt',
    'updatedAt',
    'deletedAt',
  };

  @override
  final String id;

  /// Local date and start time. Saved without a time zone so a 6 AM Show stays
  /// on the same calendar day after travel or a sync.
  final DateTime date;

  final Venue venue;
  final WorkoutType workoutType;
  final double distanceMiles;
  final int durationSeconds;

  /// 1 to 10.
  final int effort;
  final Feel feel;
  final String? notes;
  final String? gearId;
  final SongOfTheShow? song;

  /// Set only on Studio Sessions.
  final StudioDetails? studio;

  /// Set only on Live Shows.
  final LiveDetails? live;

  /// The Tour's Planned Show this run was logged for, if any.
  final String? plannedShowId;

  /// The Apple Health workout this Show was imported from, if any. Keeps the
  /// same run from being imported twice.
  final String? healthWorkoutId;

  /// "Keep off the Crew": the runner's Crew never sees this Show. Everything
  /// else on the Setlist is visible to the Crew.
  final bool crewPrivate;

  /// The Genre. Shows saved before Genres are Runs.
  final Sport sport;

  /// The Genre's name when [sport] is [Sport.other], e.g. "Pickleball".
  final String? sportName;

  /// Genre-specific numbers (watts, laps, stroke rate...).
  final ShowExtras? extras;

  /// Fields from a newer app build, saved back untouched so an edit here
  /// never erases them.
  final Map<String, Object?> unknownFields;

  /// "Pickleball" for a named Other, else the Genre's label.
  String get sportLabel {
    final n = sportName?.trim();
    return sport == Sport.other && n != null && n.isNotEmpty ? n : sport.label;
  }

  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;

  @override
  bool get isDeleted => deletedAt != null;

  /// Seconds per mile, or null when distance is zero.
  double? get paceSecondsPerMile =>
      paceSecondsPerMileFor(distanceMiles, durationSeconds);

  Show copyWith({
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool? crewPrivate,
    String? healthWorkoutId,
    LiveDetails? live,
  }) => Show(
    id: id,
    date: date,
    venue: venue,
    workoutType: workoutType,
    distanceMiles: distanceMiles,
    durationSeconds: durationSeconds,
    effort: effort,
    feel: feel,
    notes: notes,
    gearId: gearId,
    song: song,
    studio: studio,
    live: live ?? this.live,
    plannedShowId: plannedShowId,
    healthWorkoutId: healthWorkoutId ?? this.healthWorkoutId,
    crewPrivate: crewPrivate ?? this.crewPrivate,
    sport: sport,
    sportName: sportName,
    extras: extras,
    unknownFields: unknownFields,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
  );

  @override
  Map<String, Object?> toJson() => {
    // Fields from newer builds first, so this build's own fields win.
    ...unknownFields,
    'schemaVersion': kSchemaVersion,
    'id': id,
    // No "Z": this is the runner's local wall-clock time.
    'date': DateTime(
      date.year,
      date.month,
      date.day,
      date.hour,
      date.minute,
    ).toIso8601String(),
    'venue': venue.name,
    'workoutType': workoutType.name,
    'distanceMiles': distanceMiles,
    'durationSeconds': durationSeconds,
    'effort': effort,
    'feel': feel.name,
    'notes': notes,
    'gearId': gearId,
    'song': song?.toJson(),
    'studio': studio?.toJson(),
    'live': live?.toJson(),
    'plannedShowId': plannedShowId,
    'healthWorkoutId': healthWorkoutId,
    // Absent means false, so Shows saved before the Crew read the same.
    if (crewPrivate) 'crewPrivate': true,
    // Always written, even for Runs: the server tells Genre builds from
    // older ones by it (backend/src/sync.ts GENRE_FIELDS).
    'sport': sport.name,
    'sportName': sport == Sport.other ? sportName : null,
    'extras': extras == null || extras!.isEmpty ? null : extras!.toJson(),
    'createdAt': utcString(createdAt),
    'updatedAt': utcString(updatedAt),
    'deletedAt': deletedAt == null ? null : utcString(deletedAt!),
  };

  factory Show.fromJson(Map<String, Object?> json) {
    final song = asMap(json['song']);
    final studio = asMap(json['studio']);
    final live = asMap(json['live']);
    final created = parseDate(json['createdAt']) ?? DateTime.now().toUtc();
    final rawDate = parseDate(json['date']);
    return Show(
      id: '${json['id']}',
      date: rawDate == null
          ? DateTime.now()
          // Strip any zone info: treat it as local wall-clock time.
          : DateTime(
              rawDate.year,
              rawDate.month,
              rawDate.day,
              rawDate.hour,
              rawDate.minute,
            ),
      venue: Venue.fromName(asStringOrNull(json['venue'])),
      workoutType: WorkoutType.fromName(asStringOrNull(json['workoutType'])),
      distanceMiles: asDouble(json['distanceMiles']),
      durationSeconds: asInt(json['durationSeconds']),
      effort: asInt(json['effort'], 5).clamp(1, 10),
      feel: Feel.fromName(asStringOrNull(json['feel'])),
      notes: asStringOrNull(json['notes']),
      gearId: asStringOrNull(json['gearId']),
      song: song == null ? null : SongOfTheShow.fromJson(song),
      studio: studio == null ? null : StudioDetails.fromJson(studio),
      live: live == null ? null : LiveDetails.fromJson(live),
      plannedShowId: asStringOrNull(json['plannedShowId']),
      healthWorkoutId: asStringOrNull(json['healthWorkoutId']),
      crewPrivate: json['crewPrivate'] == true,
      sport: Sport.fromName(asStringOrNull(json['sport'])),
      sportName: asStringOrNull(json['sportName']),
      extras: ShowExtras.fromJson(asMap(json['extras'])),
      unknownFields: {
        for (final e in json.entries)
          if (!knownKeys.contains(e.key)) e.key: e.value,
      },
      createdAt: created,
      updatedAt: parseDate(json['updatedAt']) ?? created,
      deletedAt: parseDate(json['deletedAt']),
    );
  }
}
