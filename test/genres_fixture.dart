// Shared fixture for the Genres stats tests: a year of Runs (and, for the
// mixed tests, other Genres) built without randomness.
import 'package:setlist_tracker/logic/gold_records.dart';
import 'package:setlist_tracker/models/enums.dart';
import 'package:setlist_tracker/models/show.dart';
import 'package:setlist_tracker/models/sport.dart';
import 'package:setlist_tracker/models/track.dart';
import 'package:setlist_tracker/models/venue_details.dart';

Show fixtureShow(
  String id,
  DateTime date, {
  double miles = 5,
  int seconds = 3000,
  Venue venue = Venue.live,
  WorkoutType type = WorkoutType.easy,
  double? elevation,
  List<Track> tracks = const [],
  Sport sport = Sport.run,
  DateTime? deletedAt,
}) => Show(
  id: id,
  date: date,
  venue: venue,
  workoutType: type,
  distanceMiles: miles,
  durationSeconds: seconds,
  effort: 5,
  feel: Feel.fine,
  sport: sport,
  live: venue == Venue.live ? LiveDetails(elevationGainFt: elevation) : null,
  studio: venue == Venue.studio ? StudioDetails(tracks: tracks) : null,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  deletedAt: deletedAt,
);

/// 120 Runs over most of 2026: easy runs, Headliners, a few fast ones,
/// climbs and treadmill Tracks, plus one deleted Show.
List<Show> allRunFixture() {
  final out = <Show>[];
  for (var i = 0; i < 120; i++) {
    final date = DateTime(2026, 1, 3).add(Duration(days: i * 2 + (i % 3)));
    final long = i % 7 == 0;
    final miles = long ? 8.0 + (i % 11) * 1.3 : 3.0 + (i % 5) * 0.8;
    final pace = 600 - (i % 13) * 9 - (long ? -40 : 0); // s per mile
    final studio = i % 4 == 1;
    out.add(
      fixtureShow(
        'r$i',
        date,
        miles: miles,
        seconds: (miles * pace).round(),
        type: long
            ? WorkoutType.long
            : i % 9 == 0
            ? WorkoutType.tempo
            : WorkoutType.easy,
        venue: studio ? Venue.studio : Venue.live,
        elevation: studio || i % 3 != 0 ? null : 50.0 + i * 7,
        tracks: studio
            ? [
                Track(
                  startSeconds: 0,
                  endSeconds: 900,
                  speedMph: 6,
                  inclinePercent: (i % 6).toDouble(),
                ),
                Track(
                  startSeconds: 900,
                  endSeconds: 1500,
                  speedMph: 6.5,
                  inclinePercent: 1,
                ),
              ]
            : const [],
      ),
    );
  }
  // A marathon and a deleted monster.
  out.add(
    fixtureShow(
      'race',
      DateTime(2026, 10, 18),
      miles: 26.3,
      seconds: 26 * 560,
      type: WorkoutType.race,
    ),
  );
  out.add(
    fixtureShow(
      'gone',
      DateTime(2026, 10, 20),
      miles: 40,
      seconds: 4000,
      deletedAt: DateTime.utc(2026, 10, 21),
    ),
  );
  return out;
}

/// Every Gold Record for every scope, as one comparable text.
String recordsSnapshot(List<Show> shows) {
  final b = StringBuffer();
  for (final scope in RecordScope.values) {
    final r = computeGoldRecords(shows, scope: scope);
    for (final k in RecordKind.values) {
      final g = r[k];
      if (g == null) {
        b.writeln('${scope.name}.${k.name}: -');
        continue;
      }
      b.writeln(
        '${scope.name}.${k.name}: ${g.value} | ${g.detail} | '
        '${g.date.toIso8601String()} | ${g.show?.id} | ${g.periodShowCount}',
      );
    }
  }
  return b.toString();
}
