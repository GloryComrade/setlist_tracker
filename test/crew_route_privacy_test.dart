import 'package:flutter_test/flutter_test.dart';
import 'package:setlist_tracker/models/enums.dart';
import 'package:setlist_tracker/models/gps_track.dart';
import 'package:setlist_tracker/models/show.dart';
import 'package:setlist_tracker/models/venue_details.dart';

Show _live({bool shareRoute = false}) => Show(
  id: 'r1',
  date: DateTime(2026, 12, 1, 7),
  venue: Venue.live,
  workoutType: WorkoutType.easy,
  distanceMiles: 3,
  durationSeconds: 1800,
  effort: 5,
  feel: Feel.good,
  live: const LiveDetails(
    routeName: 'Loop',
    gps: GpsTrack(
      polyline: '_p~iF~ps|U_ulLnnqC',
      seconds: [0, 600],
      splits: [540],
      segmentStarts: [1],
    ),
  ),
  shareRoute: shareRoute,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
);

void main() {
  test('shareRoute is off unless saved on, and survives JSON', () {
    expect(_live().toJson().containsKey('shareRoute'), isFalse);
    expect(Show.fromJson(_live().toJson()).shareRoute, isFalse);
    final on = Show.fromJson(_live(shareRoute: true).toJson());
    expect(on.shareRoute, isTrue);
    expect(on.copyWith(updatedAt: DateTime.utc(2026, 12, 2)).shareRoute, isTrue);
  });

  test('the Crew sees no coordinates unless the Show shares its route', () {
    final hidden = crewView(_live());
    expect(hidden.live!.gps!.isEmpty, isTrue);
    expect(hidden.live!.gps!.segmentStarts, isEmpty);
    expect(hidden.live!.gps!.splits, [540]);
    expect(hidden.live!.routeName, 'Loop');

    final shared = crewView(_live(shareRoute: true));
    expect(shared.live!.gps!.polyline, '_p~iF~ps|U_ulLnnqC');
  });
}
