import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:setlist_tracker/logic/genre_tour_builder.dart';
import 'package:setlist_tracker/logic/sport_format.dart';
import 'package:setlist_tracker/logic/tour_builder.dart';
import 'package:setlist_tracker/logic/tour_logging.dart';
import 'package:setlist_tracker/logic/tour_manager.dart';
import 'package:setlist_tracker/models/crew.dart';
import 'package:setlist_tracker/models/enums.dart';
import 'package:setlist_tracker/models/show.dart';
import 'package:setlist_tracker/models/sport.dart';
import 'package:setlist_tracker/models/tour.dart';

final _today = DateTime(2026, 11, 22); // a Sunday

TourSetup _setup(
  TourSport sport, {
  TourEvent? event,
  DateTime? date,
  double weekly = 20,
  double longest = 8,
  double? minutes,
  double? longestMinutes,
  int days = 5,
  VenuePreference venue = VenuePreference.mix,
  double? pace,
  int? swim500,
  double? mph,
  double? row500,
  double? hikeMiles,
  int? hikeClimb,
}) => TourSetup(
  raceDate: date ?? DateTime(2027, 4, 18),
  raceDistance: event?.raceDistance ?? RaceDistance.marathon,
  goal: TourGoal.finish,
  currentWeeklyMiles: weekly,
  longestRecentRunMiles: longest,
  daysPerWeek: days,
  headlinerWeekday: DateTime.sunday,
  venuePreference: venue,
  easyPaceSecondsPerMile: pace,
  sport: sport,
  event: event,
  weeklyMinutes: minutes,
  longestMinutes: longestMinutes,
  swim500Seconds: swim500,
  rideMph: mph,
  row500Seconds: row500,
  eventMiles: hikeMiles,
  eventClimbFeet: hikeClimb,
);

var _n = 0;
TourBuild _build(TourSetup s, {DateTime? today}) =>
    TourBuilder(newId: () => 'g${_n++}').build(s, today: today ?? _today);
Tour _tour(TourSetup s) => _build(s).tour!;

/// The Headliner (or long ride) of each week, null where there's none.
List<PlannedShow?> _headliners(Tour t, [Sport? sport]) => [
  for (final w in t.weeks)
    w.shows
        .where(
          (p) =>
              p.workoutType == WorkoutType.long &&
              (sport == null || p.sportIn(t) == sport),
        )
        .firstOrNull,
];

/// The common skeleton every Genre Tour keeps.
void _expectSkeleton(Tour t, {required int minWeeks, required int maxWeeks}) {
  expect(t.weeks.length, inInclusiveRange(minWeeks, maxWeeks));
  expect(t.weeks.first.phase, TourPhase.rehearsals);
  expect(t.weeks.last.phase, TourPhase.soundcheck);
  // Weeks are seven days and the last one ends on the big night.
  expect(t.weeks.last.endDate, t.raceDate);
  for (var i = 1; i < t.weeks.length; i++) {
    expect(daysBetween(t.weeks[i - 1].startDate, t.weeks[i].startDate), 7);
  }
  // Rest Stops: never in the first week, every 4th week of the build.
  final rests = [
    for (final w in t.weeks)
      if (w.isRestStop) w.number,
  ];
  for (final r in rests) {
    expect(r % 4, 0, reason: 'Rest Stop in week $r');
  }
  if (t.weeks.length >= 10) expect(rests, isNotEmpty);
  // Phases only move forward.
  for (var i = 1; i < t.weeks.length; i++) {
    expect(
      t.weeks[i].phase.index,
      greaterThanOrEqualTo(t.weeks[i - 1].phase.index),
    );
  }
}

/// Volume never climbs more than 10% (plus rounding) between back-to-back
/// build weeks that aren't Rest Stops.
void _expectTenPercent(
  Tour t,
  double Function(TourWeek) volume, {
  double slack = 0.06,
  double plus = 0.5,
}) {
  final build = t.weeks.where((w) => w.phase != TourPhase.soundcheck).toList();
  for (var i = 1; i < build.length; i++) {
    final a = build[i - 1], b = build[i];
    if (a.isRestStop || b.isRestStop) continue;
    expect(
      volume(b),
      lessThanOrEqualTo(volume(a) * (1.10 + slack) + plus),
      reason: 'week ${b.number} vs ${a.number}',
    );
  }
}

void main() {
  group('model', () {
    test('a Tour saved before Genres reads as a running Tour and round-trips '
        'fields from newer builds', () {
      final old = _build(
        TourSetup(
          raceDate: DateTime(2027, 4, 18),
          goal: TourGoal.finish,
          currentWeeklyMiles: 20,
          longestRecentRunMiles: 8,
          daysPerWeek: 4,
          headlinerWeekday: DateTime.sunday,
          venuePreference: VenuePreference.live,
        ),
      ).tour!;
      final json = jsonDecode(jsonEncode(old.toJson())) as Map<String, Object?>;
      // Running Tours write no Genre fields at all.
      expect(json.containsKey('sport'), isFalse);
      expect(json.containsKey('event'), isFalse);
      expect(json.containsKey('legPaces'), isFalse);
      final firstShow = ((json['weeks'] as List).first as Map)['shows'] as List;
      expect((firstShow.first as Map).containsKey('sport'), isFalse);

      // A newer build added fields at every level.
      json['futureTop'] = {'a': 1};
      (json['setup'] as Map)['futureSetup'] = 'x';
      ((firstShow.first as Map))['futureShow'] = [1, 2];
      final read = Tour.fromJson(json);
      expect(read.sport, TourSport.run);
      expect(read.event, isNull);
      expect(read.setup.raceDistance, RaceDistance.marathon);
      final again = jsonDecode(jsonEncode(read.toJson())) as Map;
      expect(again['futureTop'], {'a': 1});
      expect((again['setup'] as Map)['futureSetup'], 'x');
      expect(
        ((((again['weeks'] as List).first as Map)['shows'] as List).first
            as Map)['futureShow'],
        [1, 2],
      );
      // And everything else comes back exactly.
      json.remove('futureTop');
      (json['setup'] as Map).remove('futureSetup');
      (firstShow.first as Map).remove('futureShow');
      again.remove('futureTop');
      (again['setup'] as Map).remove('futureSetup');
      ((((again['weeks'] as List).first as Map)['shows'] as List).first as Map)
          .remove('futureShow');
      expect(jsonEncode(again), jsonEncode(json));
    });

    test('Genre Tours save sport and event at the top level', () {
      final t = _tour(
        _setup(TourSport.ride, event: TourEvent.century, mph: 15),
      );
      final json = t.toJson();
      expect(json['sport'], 'ride');
      expect(json['event'], 'century');
      expect((json['setup'] as Map).containsKey('sport'), isFalse);
      final back = Tour.fromJson(
        jsonDecode(jsonEncode(json)) as Map<String, Object?>,
      );
      expect(back.sport, TourSport.ride);
      expect(back.event, TourEvent.century);
      expect(back.setup.rideMph, 15);
      expect(back.weeks.first.shows.first.sport, Sport.ride);
      expect(back.paces!.source, 'rideMph');

      final tri = _tour(
        _setup(
          TourSport.triathlon,
          event: TourEvent.triOlympic,
          minutes: 300,
          longestMinutes: 90,
          swim500: 540,
          mph: 17,
          pace: 600,
        ),
      );
      final triBack = Tour.fromJson(
        jsonDecode(jsonEncode(tri.toJson())) as Map<String, Object?>,
      );
      expect(triBack.event, TourEvent.triOlympic);
      expect(
        triBack.legPaces.keys,
        containsAll([Sport.swim, Sport.ride, Sport.run]),
      );
      expect(triBack.pacesFor(Sport.swim)!.source, 'swimTest');
    });

    test('unknown sport names read as running Tours', () {
      expect(TourSport.fromName(null), TourSport.run);
      expect(TourSport.fromName('curling'), TourSport.run);
      expect(TourEvent.fromKey(TourSport.ride, 'century'), TourEvent.century);
      expect(TourEvent.fromKey(TourSport.ride, '5k'), isNull);
      expect(TourEvent.fromKey(TourSport.row, '5k'), TourEvent.row5k);
    });

    test('co-headlining needs the same Genre, event and date', () {
      final d = DateTime(2027, 6, 5);
      expect(sameRace(d, RaceDistance.half, d, RaceDistance.half), isTrue);
      expect(
        sameRace(
          d,
          RaceDistance.marathon,
          d,
          RaceDistance.marathon,
          aSport: TourSport.ride,
          aEvent: TourEvent.century,
          bSport: TourSport.ride,
          bEvent: TourEvent.century,
        ),
        isTrue,
      );
      expect(
        sameRace(
          d,
          RaceDistance.marathon,
          d,
          RaceDistance.marathon,
          aSport: TourSport.ride,
          aEvent: TourEvent.century,
          bSport: TourSport.ride,
          bEvent: TourEvent.metricCentury,
        ),
        isFalse,
      );
      // A running marathon and a marathon walk are different Tours.
      expect(
        sameRace(
          d,
          RaceDistance.marathon,
          d,
          RaceDistance.marathon,
          bSport: TourSport.walk,
          bEvent: TourEvent.walkMarathon,
        ),
        isFalse,
      );
    });

    test('Crew Tour summaries and invites read sport and event', () {
      final s = CrewTourSummary.fromJson({
        'id': 't1',
        'name': 'Summer 2027 Century Tour',
        'raceDate': '2027-06-05',
        'raceDistance': 'marathon',
        'sport': 'ride',
        'event': 'century',
      })!;
      expect(s.sport, TourSport.ride);
      expect(s.event, TourEvent.century);
      expect(s.raceLabel, 'Century');
      final old = CrewTourSummary.fromJson({
        'id': 't2',
        'name': 'Spring 2027 Half Tour',
        'raceDate': '2027-03-07',
        'raceDistance': 'half',
      })!;
      expect(old.sport, TourSport.run);
      expect(old.raceLabel, 'Half Marathon');
      final invite = CrewTourInvite.fromJson({
        'id': 'i1',
        'from': {'userId': 'u', 'stageName': 'Maya', 'color': 1},
        'tourId': 't1',
        'tourName': 'Yoga',
        'raceDate': '2027-03-07',
        'raceDistance': 'marathon',
        'sport': 'yoga',
        'event': null,
        'createdAt': '2026-11-01T00:00:00Z',
      })!;
      expect(invite.sport, TourSport.yoga);
      expect(invite.raceLabel, 'Yoga Residency');
      expect(invite.featuring.sport, TourSport.yoga);
    });
  });

  group('walk', () {
    test('reuses running lengths and Headliners at walking paces', () {
      final t = _tour(
        _setup(TourSport.walk, event: TourEvent.walkHalf, pace: 1020),
      );
      final r = rulesFor(RaceDistance.half);
      _expectSkeleton(t, minWeeks: r.minWeeks, maxWeeks: r.maxWeeks);
      _expectTenPercent(t, (w) => w.plannedMiles);
      expect(t.name, 'Spring 2027 Half Walk Tour');
      expect(t.setup.raceDistance, RaceDistance.half);
      final heads = _headliners(t).whereType<PlannedShow>().toList();
      final top = heads
          .map((h) => h.distanceMiles)
          .reduce((a, b) => a > b ? a : b);
      expect(top, lessThanOrEqualTo(r.peakLongFinish + 0.01));
      // Easy walking pace, not running pace.
      expect(t.paces!.easyFast, 1020);
      final race = t.weeks.last.shows.last;
      expect(race.isRace, isTrue);
      expect(race.distanceMiles, closeTo(13.1094, 0.001));
      expect(race.sport, Sport.walk);
      // Brisk intervals once the base is built.
      expect(
        t.weeks
            .where((w) => w.phase == TourPhase.headlineLeg && !w.isRestStop)
            .expand((w) => w.shows)
            .any((p) => p.title == 'Brisk intervals'),
        isTrue,
      );
      // Treadmill days show mph and incline.
      final studio = t.allShows.firstWhere((p) => p.venue == Venue.studio);
      expect(studio.tracks, isNotEmpty);
      expect(studio.tracks.first.inclinePercent, kStudioInclinePercent);
    });
  });

  group('hike', () {
    test('peaks at 75% of the miles and climb, 3 weeks out', () {
      final t = _tour(
        _setup(
          TourSport.hike,
          event: TourEvent.bigHike,
          hikeMiles: 16,
          hikeClimb: 4000,
          weekly: 15,
          longest: 8,
          pace: 1440,
        ),
      );
      _expectSkeleton(t, minWeeks: 8, maxWeeks: 16);
      _expectTenPercent(t, (w) => w.plannedMiles);
      final heads = _headliners(t);
      final peakIdx = t.weeks.length - 1 - 3;
      final top = heads[peakIdx]!;
      expect(top.distanceMiles, closeTo(16 * 0.75, 0.5));
      expect(top.climbFeet, closeTo(4000 * 0.75, 100));
      for (final h in heads.whereType<PlannedShow>()) {
        expect(h.distanceMiles, lessThanOrEqualTo(top.distanceMiles));
      }
      // Hikes are always outside, and Opening Night carries the climb.
      expect(t.allShows.every((p) => p.venue == Venue.live), isTrue);
      final race = t.weeks.last.shows.last;
      expect(race.distanceMiles, 16);
      expect(race.climbFeet, 4000);
      expect(t.allShows.any((p) => p.title == 'Hill repeats'), isTrue);
      expect(
        genreTourName(t.raceDate, TourSport.hike, TourEvent.bigHike),
        'Spring 2027 Big Hike Tour',
      );
    });
  });

  group('ride', () {
    test('a century peaks at 75% three weeks out; a half century at 80% '
        'two weeks out', () {
      for (final (event, share, gap) in [
        (TourEvent.century, 0.75, 3),
        (TourEvent.halfCentury, 0.8, 2),
      ]) {
        final t = _tour(
          _setup(
            TourSport.ride,
            event: event,
            weekly: 60,
            longest: 30,
            mph: 16,
          ),
        );
        final r = genreRulesFor(TourSport.ride, event);
        _expectSkeleton(t, minWeeks: r.minWeeks, maxWeeks: r.maxWeeks);
        expect(t.weeks.length, inInclusiveRange(8, 16));
        _expectTenPercent(t, (w) => w.plannedMiles);
        final heads = _headliners(t);
        final peakIdx = t.weeks.length - 1 - gap;
        final top = heads[peakIdx]!;
        expect(top.distanceMiles, closeTo(event.miles * share, 1.0));
        for (final h in heads.whereType<PlannedShow>()) {
          expect(h.distanceMiles, lessThanOrEqualTo(top.distanceMiles));
        }
      }
    });

    test('speeds come from the recent average mph; trainer days show mph', () {
      final t = _tour(
        _setup(TourSport.ride, event: TourEvent.metricCentury, mph: 16),
      );
      expect(
        sportPaceText(Sport.ride, 1, t.paces!.easyFast.round()),
        '15.2 mph',
      );
      final trainer = t.allShows.firstWhere(
        (p) => p.venue == Venue.studio && p.tracks.isNotEmpty,
      );
      expect(trainer.tracks.every((x) => x.inclinePercent == 0), isTrue);
      expect(
        trainer.tracks.map((x) => x.speedMph),
        everyElement(greaterThan(10)),
      );
      expect(
        t.allShows.any(
          (p) => p.title == 'Tempo ride' || p.title == 'Interval ride',
        ),
        isTrue,
      );
    });
  });

  group('swim', () {
    test('pool days get a set list from their yards', () {
      expect(
        swimSetList(milesFromYards(700)),
        'Warm-up 200, 8 x 50, cool-down 100',
      );
      final set = swimSetList(milesFromYards(1650));
      expect(set, startsWith('Warm-up 300'));
      expect(set, endsWith('cool-down 100'));
      final t = _tour(
        _setup(
          TourSport.swim,
          event: TourEvent.swimMile,
          weekly: milesFromYards(4000),
          longest: milesFromYards(1200),
          swim500: 500,
          venue: VenuePreference.studio,
        ),
      );
      final pool = t.allShows.firstWhere(
        (p) => p.venue == Venue.studio && p.workoutType == WorkoutType.easy,
      );
      expect(pool.detail, swimSetList(pool.distanceMiles));
      // Yards in whole 50s.
      for (final p in t.allShows) {
        if (p.isRace) continue;
        expect(yardsFromMiles(p.distanceMiles) % 50, 0);
      }
      // Threshold sets once the base is built.
      expect(
        t.allShows.where((p) => p.title == 'Threshold set').first.detail,
        contains('x 100 at 1:42 /100 yd'),
      );
    });

    test('Headliner swims peak at 100% of a mile, 90% of 2.4 miles', () {
      for (final (event, share) in [
        (TourEvent.swimMile, 1.0),
        (TourEvent.swimOpenWater, 0.9),
      ]) {
        final t = _tour(
          _setup(
            TourSport.swim,
            event: event,
            weekly: milesFromYards(6000),
            longest: milesFromYards(2500),
            swim500: 480,
            date: DateTime(2027, 3, 21),
          ),
        );
        final r = genreRulesFor(TourSport.swim, event);
        _expectSkeleton(t, minWeeks: 8, maxWeeks: 14);
        _expectTenPercent(t, (w) => w.plannedMiles, slack: 0.08);
        final heads = _headliners(t);
        final top = heads[t.weeks.length - 1 - r.peakGap]!;
        final piece = yardsFromMiles(top.distanceMiles) - 300;
        expect(piece, closeTo(yardsFromMiles(event.miles) * share, 50));
      }
    });
  });

  group('row', () {
    test('splits come from the 2K; rower days show the split', () {
      final t = _tour(
        _setup(
          TourSport.row,
          event: TourEvent.row5k,
          weekly: 20000 / kMetersPerMile,
          longest: 8000 / kMetersPerMile,
          row500: 120, // 8:00 2K
          venue: VenuePreference.studio,
          date: DateTime(2027, 2, 21),
        ),
      );
      _expectSkeleton(t, minWeeks: 8, maxWeeks: 14);
      _expectTenPercent(t, (w) => w.plannedMiles, slack: 0.08);
      // 2K pace pieces: 2:00 /500 m.
      expect(
        sportPaceText(Sport.row, 1, t.paces!.interval.round()),
        '2:00 /500 m',
      );
      expect(t.allShows.any((p) => p.title == 'Pieces at 2K pace'), isTrue);
      // Opening Night on the machine, at 5K pace (Paul's law: +6.6 s).
      final race = t.weeks.last.shows.last;
      expect(race.venue, Venue.studio);
      expect(
        sportPaceText(Sport.row, 1, race.targetPaceSecondsPerMile!.round()),
        '2:07 /500 m',
      );
      final heads = _headliners(t);
      final top = heads[t.weeks.length - 2]!;
      final piece = top.distanceMiles * kMetersPerMile - 1500;
      expect(piece, closeTo(5000 * 1.1, 500));
    });
  });

  group('triathlon', () {
    Tour tri([int days = 6]) => _tour(
      _setup(
        TourSport.triathlon,
        event: TourEvent.triOlympic,
        minutes: 300,
        longestMinutes: 90,
        swim500: 540,
        mph: 17,
        pace: 600,
        days: days,
      ),
    );

    test('weeks mix Swim, Ride and Run with a Medley once base is built', () {
      final t = tri();
      final r = genreRulesFor(TourSport.triathlon, TourEvent.triOlympic);
      _expectSkeleton(t, minWeeks: 12, maxWeeks: r.maxWeeks);
      expect(t.weeks.length, inInclusiveRange(12, 30));
      _expectTenPercent(t, (w) => w.plannedSeconds.toDouble(), slack: 0.08);
      for (final w in t.weeks.take(t.weeks.length - 1)) {
        final sports = w.shows.map((p) => p.sport).toSet();
        expect(sports, {Sport.swim, Sport.ride, Sport.run});
        // Long ride and long run on separate days.
        final longRide = w.shows.firstWhere(
          (p) => p.workoutType == WorkoutType.long && p.sport == Sport.ride,
        );
        final longRun = w.shows.firstWhere(
          (p) => p.workoutType == WorkoutType.long && p.sport == Sport.run,
        );
        expect(longRide.date, isNot(longRun.date));
        final medley = w.shows.where((p) => p.medley).toList();
        if (w.phase == TourPhase.rehearsals || w.isRestStop) {
          expect(medley, isEmpty, reason: 'week ${w.number}');
        } else {
          // A ride straight into a run, same day, ride first.
          expect(medley.map((p) => p.sport), [Sport.ride, Sport.run]);
          expect(medley[0].date, medley[1].date);
          // One quality session per Genre.
          expect(
            w.shows.where(
              (p) =>
                  p.sport == Sport.swim &&
                  (p.workoutType == WorkoutType.tempo ||
                      p.workoutType == WorkoutType.intervals),
            ),
            hasLength(1),
          );
          expect(
            w.shows.where(
              (p) =>
                  p.sport == Sport.run &&
                  !p.medley &&
                  (p.workoutType == WorkoutType.tempo ||
                      p.workoutType == WorkoutType.intervals),
            ),
            hasLength(1),
          );
        }
      }
      // Opening Night: the whole race, one Show per Genre.
      final race = t.weeks.last.shows.where((p) => p.isRace).toList();
      expect(race.map((p) => p.sport), [Sport.swim, Sport.ride, Sport.run]);
      expect(yardsFromMiles(race[0].distanceMiles), 1640); // 1,500 m
      expect(race[1].distanceMiles, 24.8);
      expect(race[2].distanceMiles, 6.2);
      // Each Genre's paces from its own test.
      expect(t.paces, isNull);
      expect(t.pacesFor(Sport.swim)!.source, 'swimTest');
      expect(t.pacesFor(Sport.ride)!.source, 'rideMph');
      expect(t.pacesFor(Sport.run)!.source, 'easyPace');
      // The long ride peaks 2 weeks out.
      final rides = _headliners(t, Sport.ride);
      final peak = t.weeks.length - 1 - 2;
      for (final h in rides.whereType<PlannedShow>()) {
        expect(h.distanceMiles, lessThanOrEqualTo(rides[peak]!.distanceMiles));
      }
    });

    test('three days a week still keeps long ride and long run apart', () {
      final t = tri(3);
      for (final w in t.weeks.take(t.weeks.length - 1)) {
        final days = w.shows.map((p) => p.date).toSet();
        expect(days.length, 3);
        final longRide = w.shows.firstWhere(
          (p) => p.workoutType == WorkoutType.long && p.sport == Sport.ride,
        );
        final longRun = w.shows.firstWhere(
          (p) => p.workoutType == WorkoutType.long && p.sport == Sport.run,
        );
        expect(longRide.date, isNot(longRun.date));
      }
    });

    test('distances for Sprint, 70.3 and Full', () {
      expect(TourEvent.triSprint.legs!.ride, 12.4);
      expect(yardsFromMiles(TourEvent.triSprint.legs!.swim), 820);
      expect(TourEvent.tri703.legs, (swim: 1.2, ride: 56.0, run: 13.1));
      expect(TourEvent.triFull.legs, (swim: 2.4, ride: 112.0, run: 26.2));
      final full = _build(
        _setup(
          TourSport.triathlon,
          event: TourEvent.triFull,
          minutes: 600,
          longestMinutes: 180,
          date: DateTime(2027, 9, 12),
        ),
      ).tour!;
      expect(full.weeks.length, inInclusiveRange(24, 30));
    });
  });

  group('residency', () {
    for (final sport in [TourSport.strength, TourSport.hiit, TourSport.yoga]) {
      test(
        '${sport.label}: 4 to 12 weeks by time, ending on Closing Night',
        () {
          final t = _tour(
            _setup(
              sport,
              minutes: 150,
              longestMinutes: 45,
              days: 3,
              date: DateTime(2027, 1, 31),
              venue: VenuePreference.studio,
            ),
          );
          expect(t.weeks.length, 10);
          expect(t.name, contains('${sport.label} Residency'));
          expect(t.sport.finale, 'Closing Night');
          final last = t.weeks.last.shows.last;
          expect(last.title, 'Closing Night');
          expect(last.date, t.raceDate);
          expect(t.allShows.where((p) => p.title == 'Opening Night'), isEmpty);
          // Time only, no distance.
          for (final p in t.allShows) {
            expect(p.distanceMiles, 0);
            expect(p.plannedDurationSeconds, greaterThan(0));
            expect(p.sport, sport.sport);
          }
          // Builds gently: never more than 5% a week, plus rounding each
          // session to 5 minutes (up to 2.5 minutes a session).
          _expectTenPercent(
            t,
            (w) => w.plannedSeconds.toDouble(),
            slack: -0.05,
            plus: 150.0 * 3,
          );
          // Longest session the week before last.
          final longest = [
            for (final w in t.weeks)
              w.shows
                  .map((p) => p.plannedDurationSeconds!)
                  .reduce((a, b) => a > b ? a : b),
          ];
          final top = longest.reduce((a, b) => a > b ? a : b);
          expect(longest[t.weeks.length - 2], top);
          // One harder session in every week but Rest Stops and the last.
          for (final w in t.weeks.take(t.weeks.length - 1)) {
            final hard = w.shows.where(
              (p) =>
                  p.workoutType == WorkoutType.tempo ||
                  p.workoutType == WorkoutType.intervals,
            );
            expect(
              hard,
              hasLength(w.isRestStop ? 0 : 1),
              reason: 'week ${w.number}',
            );
          }
        },
      );
    }

    test('more than 12 weeks out starts later; under 4 is too close', () {
      final far = _build(
        _setup(TourSport.yoga, minutes: 120, date: DateTime(2027, 6, 6)),
      );
      expect(far.tour!.weeks.length, 12);
      expect(far.checks.first.title, 'The Residency starts later');
      final near = _build(
        _setup(TourSport.yoga, minutes: 120, date: DateTime(2026, 12, 13)),
      );
      expect(near.tour, isNull);
      expect(near.checks.single.title, 'Closing Night is too close');
      expect(near.checks.single.serious, isTrue);
    });
  });

  group('too soon', () {
    test('like running: too close, too soon and short Tour checks', () {
      final close = _build(
        _setup(
          TourSport.ride,
          event: TourEvent.century,
          date: DateTime(2026, 12, 27),
        ),
      );
      expect(close.tour, isNull);
      expect(close.checks.single.title, 'Opening Night is too close');
      expect(close.suggestedDate, isNotNull);
      final soon = _build(
        _setup(
          TourSport.ride,
          event: TourEvent.century,
          date: DateTime(2027, 1, 17),
        ),
      );
      expect(soon.tour, isNotNull);
      expect(
        soon.checks.map((c) => c.title),
        contains('Event may be too soon'),
      );
      expect(
        soon.checks
            .firstWhere((c) => c.title == 'Event may be too soon')
            .serious,
        isTrue,
      );
      final short = _build(
        _setup(
          TourSport.ride,
          event: TourEvent.century,
          date: DateTime(2027, 1, 31),
        ),
      );
      expect(short.checks.map((c) => c.title), contains('Short Tour'));
      expect(short.suggestedDate, isNotNull);
    });

    test('no pace input plans by feel', () {
      final b = _build(_setup(TourSport.swim, event: TourEvent.swim500));
      expect(b.tour!.paces, isNull);
      expect(b.checks.map((c) => c.title), contains('Go by feel'));
      expect(
        b.tour!.allShows.every((p) => p.targetPaceSecondsPerMile == null),
        isTrue,
      );
    });
  });

  group('Done as planned', () {
    test('logs the plan’s Genre, venue and Genre fields', () {
      final ride = _tour(
        _setup(TourSport.ride, event: TourEvent.century, mph: 16),
      );
      final trainer = ride.allShows.firstWhere(
        (p) => p.venue == Venue.studio && p.tracks.isNotEmpty,
      );
      final now = DateTime(2027, 1, 1, 18);
      final s1 = showFromPlan(
        trainer,
        id: 's1',
        now: now,
        sport: trainer.sportIn(ride),
      );
      expect(s1.sport, Sport.ride);
      expect(s1.venue, Venue.studio);
      expect(s1.studio!.tracks, trainer.tracks);
      final back = Show.fromJson(s1.toJson());
      expect(back.sport, Sport.ride);

      final hike = _tour(
        _setup(
          TourSport.hike,
          event: TourEvent.bigHike,
          hikeMiles: 12,
          hikeClimb: 3000,
          pace: 1500,
        ),
      );
      final h = hike.allShows.firstWhere(
        (p) => p.workoutType == WorkoutType.long,
      );
      final s2 = showFromPlan(h, id: 's2', now: now, sport: h.sportIn(hike));
      expect(s2.sport, Sport.hike);
      expect(s2.live!.surface, Surface.trail);
      expect(s2.live!.elevationGainFt, h.climbFeet);
      expect(s2.distanceMiles, h.distanceMiles);

      final swim = _tour(
        _setup(
          TourSport.swim,
          event: TourEvent.swimMile,
          swim500: 500,
          venue: VenuePreference.studio,
        ),
      );
      final pool = swim.allShows.firstWhere((p) => p.venue == Venue.studio);
      final s3 = showFromPlan(pool, id: 's3', now: now, sport: Sport.swim);
      expect(s3.sport, Sport.swim);
      expect(s3.studio!.tracks, isEmpty);
      expect(s3.distanceMiles, pool.distanceMiles);

      final yoga = _tour(_setup(TourSport.yoga, minutes: 120, days: 3));
      final y = yoga.allShows.first;
      expect(canLogAsPlanned(y, sport: Sport.yoga), isTrue);
      expect(canLogAsPlanned(y), isFalse); // a run needs miles
      final s4 = showFromPlan(y, id: 's4', now: now, sport: Sport.yoga);
      expect(s4.sport, Sport.yoga);
      expect(s4.distanceMiles, 0);
      expect(s4.durationSeconds, y.plannedDurationSeconds);

      // A running plan still logs a Run.
      final run = _tour(
        TourSetup(
          raceDate: DateTime(2027, 4, 18),
          goal: TourGoal.finish,
          currentWeeklyMiles: 20,
          longestRecentRunMiles: 8,
          daysPerWeek: 4,
          headlinerWeekday: DateTime.sunday,
          venuePreference: VenuePreference.live,
          easyPaceSecondsPerMile: 600,
        ),
      );
      expect(
        showFromPlan(run.allShows.first, id: 's5', now: now).sport,
        Sport.run,
      );
    });
  });

  group('Tour Manager', () {
    Tour tri() => _tour(
      _setup(
        TourSport.triathlon,
        event: TourEvent.triOlympic,
        minutes: 300,
        longestMinutes: 90,
        swim500: 540,
        mph: 17,
        pace: 600,
        days: 3,
      ),
    );

    test('a missed swim is only made up with a swim', () {
      final t = tri();
      // A build week: three days, each full.
      final week = t.weeks.firstWhere(
        (w) => w.phase == TourPhase.onTheRoad && !w.isRestStop,
      );
      // The hard swim (threshold set) is missed; make it the past.
      final swim = week.shows.firstWhere(
        (p) => p.sport == Sport.swim && p.workoutType != WorkoutType.easy,
      );
      final now = swim.date.add(const Duration(days: 1, hours: 9));
      // Fill every open day so it can't just move.
      final filled = t.copyWith(
        weeks: [
          for (final w in t.weeks)
            w.number != week.number
                ? w
                : w.copyWith(
                    shows: [
                      ...w.shows,
                      for (var d = 0; d < 7; d++)
                        if (!w.shows.any(
                          (p) =>
                              p.date ==
                              DateTime(
                                w.startDate.year,
                                w.startDate.month,
                                w.startDate.day + d,
                              ),
                        ))
                          PlannedShow(
                            id: 'fill$d',
                            date: DateTime(
                              w.startDate.year,
                              w.startDate.month,
                              w.startDate.day + d,
                            ),
                            workoutType: WorkoutType.easy,
                            distanceMiles: 10,
                            venue: Venue.live,
                            title: 'Easy ride',
                            sport: Sport.ride,
                          ),
                    ],
                  ),
        ],
      );
      final done = <String, Show>{
        for (final p in filled.weekOf(swim.id)!.shows)
          if (p.date.isBefore(swim.date)) p.id: _logged(p, filled),
      };
      final s = missedShowSuggestion(filled, done: done, now: now);
      expect(s, isNotNull);
      final after = s!.apply(DateTime.utc(2027));
      final changedWeek = after.weekOf(swim.id)!;
      final skipped = changedWeek.shows.where((p) => p.skipped).toList();
      // Whatever it swapped with or skipped, no ride or run was given up
      // for the swim.
      if (s.applyLabel.startsWith('Swap')) {
        expect(skipped.single.sport, Sport.swim);
      } else {
        expect(s.applyLabel, 'Skip it');
        expect(skipped.single.id, swim.id);
      }
      expect(s.title, contains('yd'));
    });

    test('effort 8+ is judged within one Genre', () {
      final t = tri();
      // A week whose next week is a plain build week.
      final i = [for (var i = 0; i < t.weeks.length - 1; i++) i]
          .firstWhere((i) {
            final n = t.weeks[i + 1];
            return !n.isRestStop &&
                n.phase != TourPhase.soundcheck &&
                !n.shows.any((p) => p.isRace);
          });
      final now = t.weeks[i].startDate.add(const Duration(days: 4, hours: 20));
      Show show(String id, Sport sport, int day, int effort) => Show(
        id: id,
        date: now.subtract(Duration(days: day)),
        venue: Venue.live,
        workoutType: WorkoutType.easy,
        distanceMiles: 3,
        durationSeconds: 1800,
        effort: effort,
        feel: Feel.fine,
        sport: sport,
        createdAt: now,
        updatedAt: now,
      );
      // Three hard easy sessions, but across Genres: no card.
      final mixed = [
        show('a', Sport.swim, 1, 9),
        show('b', Sport.ride, 2, 9),
        show('c', Sport.run, 3, 9),
        show('d', Sport.swim, 4, 3),
        show('e', Sport.ride, 5, 3),
        show('f', Sport.run, 6, 3),
      ];
      expect(lighterWeekSuggestion(t, shows: mixed, now: now), isNull);
      // Three hard easy rides: a lighter week, in hours.
      final rides = [
        show('a', Sport.ride, 1, 9),
        show('b', Sport.ride, 2, 8),
        show('c', Sport.ride, 3, 9),
      ];
      final s = lighterWeekSuggestion(t, shows: rides, now: now);
      expect(s, isNotNull);
      expect(s!.title, 'Your easy rides feel hard');
      expect(s.message, contains(' h'));
      final next = s.apply(DateTime.utc(2027)).weeks[i + 1];
      expect(next.isRestStop, isTrue);
      expect(
        next.shows.where(
          (p) =>
              p.workoutType == WorkoutType.tempo ||
              p.workoutType == WorkoutType.intervals,
        ),
        isEmpty,
      );
      // Yoga doesn't count toward a run Tour's lighter week.
      final runTour = _tour(
        TourSetup(
          raceDate: DateTime(2027, 4, 18),
          goal: TourGoal.finish,
          currentWeeklyMiles: 20,
          longestRecentRunMiles: 8,
          daysPerWeek: 4,
          headlinerWeekday: DateTime.sunday,
          venuePreference: VenuePreference.live,
        ),
      );
      final yoga = [
        show('a', Sport.yoga, 1, 9),
        show('b', Sport.yoga, 2, 9),
        show('c', Sport.yoga, 3, 9),
      ];
      final runNow = runTour.weeks[2].startDate.add(const Duration(days: 2));
      expect(lighterWeekSuggestion(runTour, shows: yoga, now: runNow), isNull);
    });

    test('faster than planned compares a ride with ride plans only', () {
      final t = _tour(
        _setup(TourSport.ride, event: TourEvent.century, mph: 15, days: 4),
      );
      final easy = t.allShows
          .where((p) => p.workoutType == WorkoutType.easy)
          .take(3)
          .toList();
      final now = easy.last.date.add(const Duration(days: 1));
      Map<String, Show> doneAt(double mph, Sport sport) => {
        for (final p in easy)
          p.id: Show(
            id: 'x${p.id}',
            date: p.date.add(const Duration(hours: 8)),
            venue: p.venue,
            workoutType: WorkoutType.easy,
            distanceMiles: p.distanceMiles,
            durationSeconds: (p.distanceMiles / mph * 3600).round(),
            effort: 4,
            feel: Feel.good,
            sport: sport,
            createdAt: now,
            updatedAt: now,
          ),
      };
      // 10% faster than the plan's easy speed.
      final fast = 15 * 0.9 * 1.12;
      final s = fasterPacesSuggestion(
        t,
        done: doneAt(fast, Sport.ride),
        now: now,
      );
      expect(s, isNotNull);
      expect(s!.message, contains('mph'));
      final updated = s.apply(DateTime.utc(2027));
      expect(updated.paces!.easyFast, lessThan(t.paces!.easyFast));
      // The same numbers logged as runs don't move ride paces.
      expect(
        fasterPacesSuggestion(t, done: doneAt(fast, Sport.run), now: now),
        isNull,
      );
    });
  });
}

Show _logged(PlannedShow p, Tour t) => Show(
  id: 'log-${p.id}',
  date: p.date.add(const Duration(hours: 7)),
  venue: p.venue,
  workoutType: p.workoutType,
  distanceMiles: p.distanceMiles,
  durationSeconds: p.plannedDurationSeconds ?? 1800,
  effort: 4,
  feel: Feel.good,
  sport: p.sportIn(t),
  createdAt: p.date,
  updatedAt: p.date,
);
