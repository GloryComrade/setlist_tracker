// Genres (any sport): The Charts, Gold Records and The Crew.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:setlist_tracker/models/tour_sport.dart';
import 'package:setlist_tracker/app.dart';
import 'package:setlist_tracker/data/auth/auth_service.dart';
import 'package:setlist_tracker/data/crew/crew_controller.dart';
import 'package:setlist_tracker/data/crew/memory_crew_service.dart';
import 'package:setlist_tracker/data/local/sembast_repositories.dart';
import 'package:setlist_tracker/data/providers.dart';
import 'package:setlist_tracker/logic/genre_stats.dart';
import 'package:setlist_tracker/logic/gold_records.dart';
import 'package:setlist_tracker/models/crew.dart';
import 'package:setlist_tracker/models/enums.dart';
import 'package:setlist_tracker/models/show.dart';
import 'package:setlist_tracker/models/sport.dart';
import 'package:setlist_tracker/theme/app_theme.dart';
import 'package:setlist_tracker/ui/charts/chart_widgets.dart';
import 'package:setlist_tracker/ui/charts/charts_screen.dart';
import 'package:setlist_tracker/ui/crew/crew_post_card.dart';

import 'fakes/fake_backend.dart';
import 'genres_fixture.dart';

// Sunday 22 Nov 2026; its week starts Monday 16 Nov.
final _now = DateTime(2026, 11, 22, 9);

Show _g(
  String id,
  Sport sport,
  DateTime date, {
  double miles = 0,
  int seconds = 3600,
  Venue venue = Venue.live,
  WorkoutType type = WorkoutType.easy,
  double? elevation,
}) => fixtureShow(
  id,
  date,
  sport: sport,
  miles: miles,
  seconds: seconds,
  venue: venue,
  type: type,
  elevation: elevation,
);

/// Other Genres to mix into the Run fixture: big, fast and climbing, so any
/// leak into a Run record would show.
List<Show> _otherGenres() => [
  _g(
    'ride1',
    Sport.ride,
    DateTime(2026, 6, 6),
    miles: 100,
    seconds: 18000,
    elevation: 5000,
    type: WorkoutType.long,
  ),
  _g('ride2', Sport.ride, DateTime(2026, 6, 13), miles: 30, seconds: 5400),
  _g('ride3', Sport.ride, DateTime(2026, 6, 14), miles: 8, seconds: 1200),
  _g(
    'swim1',
    Sport.swim,
    DateTime(2026, 6, 7),
    miles: milesFromYardsForTest(1650),
    seconds: 1800,
    venue: Venue.studio,
  ),
  _g(
    'swim2',
    Sport.swim,
    DateTime(2026, 6, 9),
    miles: milesFromYardsForTest(400),
    seconds: 300,
    venue: Venue.studio,
  ),
  _g(
    'row1',
    Sport.row,
    DateTime(2026, 6, 8),
    miles: 5000 / kMetersPerMile,
    seconds: 1260,
    venue: Venue.studio,
  ),
  _g(
    'row2',
    Sport.row,
    DateTime(2026, 6, 10),
    miles: 1000 / kMetersPerMile,
    seconds: 180,
    venue: Venue.studio,
  ),
  _g(
    'hike1',
    Sport.hike,
    DateTime(2026, 6, 20),
    miles: 30,
    seconds: 36000,
    elevation: 9000,
  ),
  _g(
    'yoga1',
    Sport.yoga,
    DateTime(2026, 6, 1),
    seconds: 3600,
    venue: Venue.studio,
  ),
  _g(
    'yoga2',
    Sport.yoga,
    DateTime(2026, 6, 2),
    seconds: 5400,
    venue: Venue.studio,
  ),
  _g(
    'yoga3',
    Sport.yoga,
    DateTime(2026, 6, 4),
    seconds: 1800,
    venue: Venue.studio,
  ),
  _g(
    'yoga4',
    Sport.yoga,
    DateTime(2026, 6, 9),
    seconds: 1800,
    venue: Venue.studio,
  ),
];

double milesFromYardsForTest(int yd) => yd / kYardsPerMile;

void main() {
  group('Gold Records', () {
    test('an all-Run Setlist presses exactly the records it did before', () {
      final before = File('test/genres_records_baseline.txt')
          .readAsStringSync();
      expect(recordsSnapshot(allRunFixture()), before);
    });

    test('rides, swims and the rest never count toward Run records', () {
      final before = File('test/genres_records_baseline.txt')
          .readAsStringSync();
      final mixed = [...allRunFixture(), ..._otherGenres()];
      expect(recordsSnapshot(mixed), before);
      // Only Rides: no Run record at all.
      expect(computeGoldRecords(_otherGenres()), isEmpty);
    });

    test('Genres get sections only when the runner has them', () {
      expect(recordGenres(const []), [Sport.run]);
      expect(recordGenres(allRunFixture()), [Sport.run]);
      expect(recordGenres([...allRunFixture(), ..._otherGenres()]), [
        Sport.run,
        Sport.hike,
        Sport.ride,
        Sport.swim,
        Sport.row,
        Sport.yoga,
      ]);
      // An all-Run tally is Run's alone, as before.
      final runs = allRunFixture();
      expect(goldRecordTally(runs), (
        pressed: computeGoldRecords(runs).length,
        total: RecordKind.values.length,
      ));
    });

    test('Ride: longest, fastest over 10 mi, biggest climb', () {
      final r = computeSportRecords(_otherGenres(), Sport.ride);
      expect(r[SportRecordKind.longest]!.value, '100 mi');
      // ride3 is faster (24 mph) but under 10 mi.
      expect(r[SportRecordKind.fastest]!.show!.id, 'ride1');
      expect(r[SportRecordKind.fastest]!.value, '20.0 mph');
      expect(r[SportRecordKind.mostClimbing]!.value, '5,000 ft');
      expect(r.containsKey(SportRecordKind.longestSession), isFalse);
    });

    test('Swim: yards and pace per 100 yd, 500 yd minimum', () {
      final r = computeSportRecords(_otherGenres(), Sport.swim);
      expect(r[SportRecordKind.longest]!.value, '1,650 yd');
      // swim2 is faster but only 400 yd.
      expect(r[SportRecordKind.fastest]!.show!.id, 'swim1');
      expect(r[SportRecordKind.fastest]!.value, '1:49 /100 yd');
      expect(r[SportRecordKind.fastest]!.detail, 'over 1,650 yd');
    });

    test('Row: split per 500 m, 2,000 m minimum', () {
      final r = computeSportRecords(_otherGenres(), Sport.row);
      expect(r[SportRecordKind.fastest]!.show!.id, 'row1');
      expect(r[SportRecordKind.fastest]!.value, '2:06 /500 m');
      expect(r[SportRecordKind.longest]!.show!.id, 'row1');
    });

    test('Hike: longest and most climbing', () {
      final r = computeSportRecords(_otherGenres(), Sport.hike);
      expect(r[SportRecordKind.longest]!.value, '30 mi');
      expect(r[SportRecordKind.mostClimbing]!.value, '9,000 ft');
      // Elevation is only logged outdoors.
      expect(
        computeSportRecords(
          _otherGenres(),
          Sport.hike,
          scope: RecordScope.studio,
        ),
        isEmpty,
      );
    });

    test('time-only Genres: longest session, most sessions in a week', () {
      final r = computeSportRecords(_otherGenres(), Sport.yoga);
      expect(r[SportRecordKind.longestSession]!.show!.id, 'yoga2');
      expect(r[SportRecordKind.longestSession]!.value, '1:30:00');
      final week = r[SportRecordKind.busiestWeek]!;
      expect(week.value, '3 sessions');
      expect(week.date, DateTime(2026, 6, 1));
      expect(r.containsKey(SportRecordKind.longest), isFalse);
    });

    test('records never mix Genres', () {
      final r = computeSportRecords(_otherGenres(), Sport.walk);
      expect(r, isEmpty);
      for (final g in Sport.values) {
        for (final rec in computeSportRecords(_otherGenres(), g).values) {
          if (rec.show != null) expect(rec.show!.sport, g);
        }
      }
    });
  });

  group('The Charts by Genre', () {
    test('opens on Run, or the biggest Genre without Runs', () {
      expect(defaultChartGenre(const []), Sport.run);
      expect(
        defaultChartGenre([...allRunFixture(), ..._otherGenres()]),
        Sport.run,
      );
      expect(defaultChartGenre(_otherGenres()), Sport.yoga);
    });

    test('All Genres charts hours; swims chart yards', () {
      final shows = [
        _g('run', Sport.run, DateTime(2026, 11, 17), miles: 6, seconds: 3600),
        _g(
          'ride',
          Sport.ride,
          DateTime(2026, 11, 18),
          miles: 40,
          seconds: 7200,
        ),
        _g(
          'swim',
          Sport.swim,
          DateTime(2026, 11, 19),
          miles: milesFromYardsForTest(2000),
          seconds: 2700,
          venue: Venue.studio,
        ),
      ];
      final all = weeklyVolume(shows, null, now: _now).last;
      expect(all.totalMiles, closeTo(3.75, 1e-9)); // 1 + 2 + 0.75 hours
      expect(all.studioMiles, closeTo(0.75, 1e-9));
      expect(all.showCount, 3);
      final swim = weeklyVolume(shows, Sport.swim, now: _now).last;
      expect(swim.totalMiles, 2000);
      final run = weeklyVolume(shows, Sport.run, now: _now).last;
      expect(run.totalMiles, 6);
      expect(ChartScale.forGenre(null).full(3.75), '3.8 hr');
      expect(ChartScale.yards.full(2000), '2,000 yd');
      expect(ChartScale.yards.axis(2500), '2.5k');
    });

    testWidgets('one Genre: no filter, and the Charts read as before', (
      tester,
    ) async {
      final db = await _db(tester, 'g_one.db', [
        _g('a', Sport.run, DateTime(2026, 11, 17, 7), miles: 6, seconds: 3300),
      ]);
      await _pumpCharts(tester, db);
      expect(find.byType(GenreFilter), findsNothing);
      expect(find.text('WEEKLY MILES'), findsOneWidget);
      expect(find.text('HEADLINERS'), findsOneWidget);
    });

    testWidgets('more than one Genre: filter on Run, All Genres in hours', (
      tester,
    ) async {
      final db = await _db(tester, 'g_mix.db', [
        _g('a', Sport.run, DateTime(2026, 11, 17, 7), miles: 6, seconds: 3600),
        _g(
          'b',
          Sport.ride,
          DateTime(2026, 11, 18, 7),
          miles: 40,
          seconds: 7200,
        ),
      ]);
      await _pumpCharts(tester, db);
      expect(find.byType(GenreFilter), findsOneWidget);
      final run = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Run'),
      );
      expect(run.selected, isTrue);
      expect(find.bySemanticsLabel(RegExp('^This week: 6 mi')), findsOneWidget);
      expect(find.text('WEEKLY MILES'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Ride'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp('^This week: 40 mi')),
        findsOneWidget,
      );
      // No marathon peak band for a ride.
      expect(find.text('Peak 18–20 mi'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All Genres'));
      await tester.pumpAndSettle();
      expect(find.text('WEEKLY HOURS'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^This week: 3 hr')), findsOneWidget);
      expect(find.text('HEADLINERS'), findsNothing);
      // Streaks count every Genre.
      expect(
        find.bySemanticsLabel(RegExp('^Longest daily streak: 2 days')),
        findsOneWidget,
      );
    });

    testWidgets('Gold Records add a section per Genre', (tester) async {
      final db = await _db(tester, 'g_rec.db', [
        _g('a', Sport.run, DateTime(2026, 11, 17, 7), miles: 6, seconds: 3300),
        _g(
          'b',
          Sport.swim,
          DateTime(2026, 11, 18, 7),
          miles: milesFromYardsForTest(1000),
          seconds: 1200,
          venue: Venue.studio,
        ),
      ]);
      await _pumpCharts(tester, db);
      appRouter.go('/backstage/gold-records');
      await tester.pumpAndSettle();
      expect(find.text('RUNS'), findsOneWidget);
      expect(find.text('SWIMS'), findsOneWidget);
      expect(find.text('Longest swim'), findsOneWidget);
      expect(find.text('1,000 yd'), findsOneWidget);
      expect(find.text('RIDES'), findsNothing);
    });

    testWidgets('an all-Run Setlist keeps Gold Records as they were', (
      tester,
    ) async {
      final db = await _db(tester, 'g_rec1.db', [
        _g('a', Sport.run, DateTime(2026, 11, 17, 7), miles: 6, seconds: 3300),
      ]);
      await _pumpCharts(tester, db);
      appRouter.go('/backstage/gold-records');
      await tester.pumpAndSettle();
      expect(find.text('RUNS'), findsNothing);
      expect(find.text('DISTANCE'), findsOneWidget);
      expect(find.text('5 of 11 records pressed.'), findsOneWidget);
    });
  });

  group('at 150% and 200% text', () {
    for (final scale in const [1.5, 2.0]) {
      testWidgets('Charts filter and Gold Records sections fit at $scale', (
        tester,
      ) async {
        final db = await _db(tester, 'g_big$scale.db', [
          _g(
            'a',
            Sport.run,
            DateTime(2026, 11, 17, 7),
            miles: 6,
            seconds: 3300,
          ),
          _g(
            'b',
            Sport.strength,
            DateTime(2026, 11, 18, 7),
            seconds: 2700,
            venue: Venue.studio,
          ),
          _g(
            'c',
            Sport.swim,
            DateTime(2026, 11, 19, 7),
            miles: milesFromYardsForTest(1650),
            seconds: 1800,
            venue: Venue.studio,
          ),
          _g(
            'd',
            Sport.hike,
            DateTime(2026, 11, 20, 7),
            miles: 9,
            seconds: 14400,
            elevation: 2100,
          ),
        ]);
        await _pumpCharts(
          tester,
          db,
          textScale: scale,
          size: const Size(375, 812),
        );
        expect(find.byType(GenreFilter), findsOneWidget);
        // The chips scroll sideways at large text.
        await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Swim'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Swim'));
        await tester.pumpAndSettle();
        // One scrolling column: every card is laid out, on screen or not.
        expect(
          find.byWidgetPredicate(
            (w) => w is WeeklyMilesChart && w.scale == ChartScale.yards,
            skipOffstage: false,
          ),
          findsOneWidget,
        );
        appRouter.go('/backstage/gold-records');
        await tester.pumpAndSettle();
        expect(
          find.text('Most sessions in a week', skipOffstage: false),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('Crew posts of every unit fit at $scale', (tester) async {
        await _pumpPosts(tester, textScale: scale, [
          _post(
            'p1',
            _g(
              's1',
              Sport.swim,
              DateTime(2026, 11, 22, 7),
              miles: milesFromYardsForTest(1650),
              seconds: 1800,
              venue: Venue.studio,
            ),
          ),
          _post(
            'p2',
            _g(
              'r1',
              Sport.strength,
              DateTime(2026, 11, 21, 7),
              seconds: 2700,
              venue: Venue.studio,
            ),
          ),
        ]);
        expect(find.text('45:00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('The Crew', () {
    testWidgets('a swim reads in yards, a ride in mph', (tester) async {
      await _pumpPosts(tester, [
        _post(
          'p1',
          _g(
            's1',
            Sport.swim,
            DateTime(2026, 11, 22, 7),
            miles: milesFromYardsForTest(1650),
            seconds: 1800,
            venue: Venue.studio,
          ),
        ),
        _post(
          'p2',
          _g(
            'r1',
            Sport.ride,
            DateTime(2026, 11, 21, 7),
            miles: 24,
            seconds: 4800,
          ),
        ),
      ]);
      expect(find.text('1,650 yd'), findsOneWidget);
      expect(find.text('1:49 /100 yd'), findsOneWidget);
      expect(find.text('24 mi'), findsOneWidget);
      expect(find.text('18.0 mph'), findsOneWidget);
      expect(find.textContaining('SWIM · EASY'), findsOneWidget);
      expect(find.byIcon(Icons.pool), findsOneWidget);
      expect(find.byIcon(Icons.directions_bike), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp('Ride, Easy, Live Show. 24 miles, 18.0 miles per hour'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an old post without a Genre still reads as a Run', (
      tester,
    ) async {
      final post = CrewPost.fromJson({
        'id': 'maya:old',
        'ownerId': 'maya',
        'stageName': 'Maya',
        'color': 2,
        'showId': 'old',
        'show': {
          'id': 'old',
          'date': '2026-11-21T07:00:00.000',
          'venue': 'live',
          'workoutType': 'tempo',
          'distanceMiles': 6.2,
          'durationSeconds': 3000,
          'effort': 7,
          'feel': 'good',
          'createdAt': '2026-11-21T08:00:00.000Z',
          'updatedAt': '2026-11-21T08:00:00.000Z',
        },
        'sharedAt': '2026-11-21T08:00:00.000Z',
      });
      expect(post.show.sport, Sport.run);
      await _pumpPosts(tester, [post]);
      expect(find.text('6.2 mi'), findsOneWidget);
      expect(find.text('8:04 /mi'), findsOneWidget);
      expect(find.text('TEMPO · LIVE SHOW'), findsOneWidget);
      expect(find.byIcon(Icons.directions_run), findsNothing);
    });

    test('Tour summaries and invites carry their Genre', () {
      final old = CrewTourSummary.fromJson({
        'id': 't',
        'name': 'Boston',
        'raceDate': '2027-04-19',
      })!;
      expect(old.sport, TourSport.run);
      expect(old.event, isNull);
      final ride = CrewTourSummary.fromJson({
        'id': 't',
        'name': 'Century',
        'raceDate': '2027-06-19',
        'sport': 'ride',
        'event': 'century',
      })!;
      expect(ride.sport, TourSport.ride);
      expect(ride.event?.key, 'century');
      final invite = CrewTourInvite.fromJson({
        'id': 'i',
        'from': {'userId': 'u', 'stageName': 'Ryan'},
        'tourId': 't',
        'raceDate': '2027-06-19',
        'sport': 'swim',
        'event': 'mile',
      })!;
      expect(invite.sport, TourSport.swim);
      expect(invite.event?.key, 'mile');
    });
  });
}

CrewPost _post(String id, Show show) => CrewPost(
  id: 'maya:$id',
  ownerId: 'maya',
  stageName: 'Maya',
  color: 2,
  show: show,
  sharedAt: DateTime(2026, 11, 22, 8),
);

Future<Database> _db(WidgetTester tester, String name, List<Show> shows) async {
  final db = await tester.runAsync(() async {
    final db = await newDatabaseFactoryMemory().openDatabase(name);
    final repo = SembastShowRepository(db);
    for (final s in shows) {
      await repo.save(s);
    }
    return db;
  });
  return db!;
}

Future<void> _pumpCharts(
  WidgetTester tester,
  Database db, {
  double textScale = 1,
  Size size = const Size(390, 1600),
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        chartsClockProvider.overrideWithValue(() => _now),
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp.router(
          theme: AppTheme.dark(),
          routerConfig: appRouter,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  appRouter.go('/charts');
  await tester.pumpAndSettle();
}

Future<void> _pumpPosts(
  WidgetTester tester,
  List<CrewPost> posts, {
  double textScale = 1,
}) async {
  final db = await tester.runAsync(
    () => newDatabaseFactoryMemory().openDatabase(
      'crew${DateTime.now().microsecondsSinceEpoch}.db',
    ),
  );
  const me = PassHolder(id: 'me', name: 'Ryan Runner', email: 'r@x.com');
  tester.view.physicalSize = const Size(375, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db!),
        authServiceProvider.overrideWithValue(FakeAuth(me)),
        remoteStoreProvider.overrideWithValue(FakeRemote()),
        crewServiceProvider.overrideWithValue(MemoryCrewService(me: 'me')),
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: const Size(375, 1600),
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final p in posts)
                  CrewPostCard(post: p, now: DateTime(2026, 11, 22, 12)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}
