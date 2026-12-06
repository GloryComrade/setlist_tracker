// Running Tours must come out of the builder byte for byte as they did before
// Genres. test/goldens/tour_run_snapshot.json was written by this test from
// the builder at commit efa3736 (before any Genre code), and every run since
// compares against it. Regenerate only on purpose:
//   UPDATE_TOUR_SNAPSHOT=1 flutter test test/tour_run_snapshot_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:setlist_tracker/logic/tour_builder.dart';
import 'package:setlist_tracker/logic/tour_manager.dart';
import 'package:setlist_tracker/models/enums.dart';
import 'package:setlist_tracker/models/tour.dart';

const _path = 'test/goldens/tour_run_snapshot.json';
final _today = DateTime(2026, 11, 22); // a Sunday

TourSetup _setup({
  required DateTime race,
  RaceDistance distance = RaceDistance.marathon,
  TourGoal goal = TourGoal.finish,
  int? goalTime,
  double weekly = 25,
  double longest = 10,
  int days = 5,
  int headlinerDay = DateTime.sunday,
  VenuePreference venue = VenuePreference.mix,
  RaceResult? recent,
  double? easyPace,
}) => TourSetup(
  raceDate: race,
  raceDistance: distance,
  goal: goal,
  goalTimeSeconds: goalTime,
  currentWeeklyMiles: weekly,
  longestRecentRunMiles: longest,
  daysPerWeek: days,
  headlinerWeekday: headlinerDay,
  venuePreference: venue,
  recentRace: recent,
  easyPaceSecondsPerMile: easyPace,
);

final _setups = <String, TourSetup>{
  'marathon_target_mix': _setup(
    race: DateTime(2027, 4, 18),
    goal: TourGoal.targetTime,
    goalTime: 4 * 3600,
    recent: const RaceResult(distanceMiles: 13.1, timeSeconds: 6600),
  ),
  'marathon_bq_studio_6days': _setup(
    race: DateTime(2027, 4, 18),
    goal: TourGoal.bq,
    goalTime: 3 * 3600 + 30 * 60,
    weekly: 35,
    longest: 14,
    days: 6,
    venue: VenuePreference.studio,
  ),
  'marathon_short_light_feel': _setup(
    race: DateTime(2027, 2, 14),
    weekly: 8,
    longest: 3,
    days: 3,
    headlinerDay: DateTime.saturday,
    venue: VenuePreference.live,
  ),
  'marathon_far_easy_pace': _setup(
    race: DateTime(2027, 9, 26),
    easyPace: 660,
    days: 4,
  ),
  'half_target_live': _setup(
    race: DateTime(2027, 3, 7),
    distance: RaceDistance.half,
    goal: TourGoal.targetTime,
    goalTime: 1 * 3600 + 55 * 60,
    weekly: 18,
    longest: 7,
    venue: VenuePreference.live,
  ),
  'tenk_race_mix': _setup(
    race: DateTime(2027, 2, 21),
    distance: RaceDistance.tenK,
    weekly: 15,
    longest: 5,
    days: 4,
    recent: const RaceResult(distanceMiles: 3.10686, timeSeconds: 1500),
  ),
  'fivek_studio_saturday': _setup(
    race: DateTime(2027, 1, 30),
    distance: RaceDistance.fiveK,
    goal: TourGoal.targetTime,
    goalTime: 24 * 60 + 30,
    weekly: 10,
    longest: 4,
    days: 3,
    headlinerDay: DateTime.saturday,
    venue: VenuePreference.studio,
  ),
  'fivek_too_soon': _setup(
    race: DateTime(2026, 12, 27),
    distance: RaceDistance.fiveK,
    weekly: 5,
    longest: 2,
  ),
};

Map<String, Object?> _snapshot() {
  final out = <String, Object?>{};
  for (final e in _setups.entries) {
    var n = 0;
    final build = TourBuilder(
      newId: () => '${e.key}-${n++}',
    ).build(e.value, today: _today);
    final tour = build.tour;
    Map<String, Object?>? json;
    Map<String, Object?>? lighter;
    Map<String, Object?>? faster;
    if (tour != null) {
      json = Map.of(tour.toJson())
        ..remove('createdAt')
        ..remove('updatedAt');
      // Tour Manager replans on the same Tour.
      final p = tour.weeks[1].shows.first;
      lighter = replanShow(
        p,
        type: WorkoutType.easy,
        miles: 4,
        paces: tour.paces,
      ).toJson();
      faster = speedUpShow(tour.weeks[2].shows.last, 10).toJson();
    }
    out[e.key] = {
      'tour': json,
      'checks': [for (final c in build.checks) '${c.serious} ${c.asLine}'],
      'suggestedDate': build.suggestedDate?.toIso8601String(),
      'replan': lighter,
      'speedUp': faster,
      'kHardEffort': kHardEffort,
    };
  }
  return out;
}

void main() {
  test('running Tours build exactly as before Genres', () {
    final now = const JsonEncoder.withIndent(' ').convert(_snapshot());
    final file = File(_path);
    if (Platform.environment['UPDATE_TOUR_SNAPSHOT'] == '1') {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync('$now\n');
    }
    expect(file.existsSync(), isTrue, reason: 'missing $_path');
    expect(now, file.readAsStringSync().trimRight());
  });
}
