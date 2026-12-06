import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:setlist_tracker/app.dart';
import 'package:setlist_tracker/data/local/sembast_repositories.dart';
import 'package:setlist_tracker/data/providers.dart';
import 'package:setlist_tracker/logic/tour_builder.dart';
import 'package:setlist_tracker/models/enums.dart';
import 'package:setlist_tracker/models/show.dart';
import 'package:setlist_tracker/models/sport.dart';
import 'package:setlist_tracker/models/tour.dart';
import 'package:setlist_tracker/theme/app_theme.dart';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// The first Sunday at least [weeks] weeks out.
DateTime _sundayIn(int weeks) {
  final d = _today().add(Duration(days: weeks * 7));
  return DateTime(d.year, d.month, d.day + (DateTime.sunday - d.weekday) % 7);
}

Tour _genreTour(TourSport sport, TourEvent? event, int weeks) {
  var n = 0;
  return TourBuilder(newId: () => 'p${n++}')
      .build(
        TourSetup(
          raceDate: _sundayIn(weeks),
          goal: TourGoal.finish,
          currentWeeklyMiles: switch (sport) {
            TourSport.swim => 6000 / 1760,
            _ => 20,
          },
          longestRecentRunMiles: switch (sport) {
            TourSport.swim => 1500 / 1760,
            _ => 8,
          },
          daysPerWeek: 4,
          headlinerWeekday: DateTime.sunday,
          venuePreference: VenuePreference.mix,
          sport: sport,
          event: event,
          weeklyMinutes: sport.isRun || sport == TourSport.swim ? null : 300,
          longestMinutes: sport.isRun || sport == TourSport.swim ? null : 60,
          swim500Seconds: sport == TourSport.swim ? 540 : null,
          rideMph: sport.isTriathlon ? 17 : null,
        ),
        today: _today(),
      )
      .tour!;
}

Future<Database> _seed(WidgetTester tester, String name, Tour tour) async {
  final db = await tester.runAsync(() async {
    final db = await newDatabaseFactoryMemory().openDatabase(name);
    await SembastTourRepository(db).save(tour);
    // A run logged today: cross-training for a non-running Tour.
    final now = DateTime.now();
    await SembastShowRepository(db).save(
      Show(
        id: 'run1',
        date: _today().add(const Duration(hours: 7)),
        venue: Venue.live,
        workoutType: WorkoutType.easy,
        distanceMiles: 3,
        durationSeconds: 1800,
        effort: 4,
        feel: Feel.good,
        sport: Sport.run,
        createdAt: now,
        updatedAt: now,
      ),
    );
    return db;
  });
  return db!;
}

Future<void> _pump(
  WidgetTester tester,
  Database db,
  String start, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MediaQuery(
        data: MediaQueryData(
          size: const Size(375, 812),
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
  appRouter.go('/setlist');
  await tester.pumpAndSettle();
  appRouter.go(start);
  await _settleDb(tester);
}

Future<void> _settleDb(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

void main() {
  final cases = <(TourSport, TourEvent?, int, String)>[
    (TourSport.triathlon, TourEvent.triOlympic, 14, 'Opening Night'),
    (TourSport.swim, TourEvent.swimMile, 10, 'Opening Night'),
    (TourSport.yoga, null, 8, 'Closing Night'),
  ];
  for (final scale in [1.0, 1.5]) {
    for (final (sport, event, weeks, finale) in cases) {
      final pct = (scale * 100).round();
      testWidgets('${sport.label} Tour page reads in its Genre at $pct% text', (
        tester,
      ) async {
        final tour = _genreTour(sport, event, weeks);
        final db = await _seed(tester, 'g_${sport.name}_$pct.db', tour);
        await _pump(tester, db, '/tour', textScale: scale);
        expect(tester.takeException(), isNull);
        expect(find.text(tour.name.toUpperCase()), findsOneWidget);
        expect(find.textContaining(finale), findsWidgets);
        // The pace card speaks the Genre's units.
        final paces = switch (sport) {
          TourSport.swim => 'PACES PER 100 YD',
          TourSport.triathlon => 'PACES PER 100 YD',
          _ => null,
        };
        if (paces != null) {
          await tester.scrollUntilVisible(
            find.text(paces),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text(paces), findsOneWidget);
        }
        // Never "miles" on a time-only Residency.
        if (sport.isResidency) {
          expect(find.textContaining(' mi'), findsNothing);
        }
        // The disclaimer stays on every Tour.
        await tester.scrollUntilVisible(
          find.textContaining('not medical advice'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('${sport.label} Planned Show and Calendar at $pct% text', (
        tester,
      ) async {
        final tour = _genreTour(sport, event, weeks);
        final db = await _seed(tester, 'gp_${sport.name}_$pct.db', tour);
        final p = tour.allShows.firstWhere(
          (p) =>
              !p.date.isBefore(_today()) &&
              (sport.isTriathlon
                  ? p.sportIn(tour) == Sport.ride
                  : p.workoutType == WorkoutType.long),
        );
        await _pump(tester, db, '/tour/show/${p.id}', textScale: scale);
        expect(tester.takeException(), isNull);
        // The hero speaks the Genre's units.
        expect(
          find.text(switch (sport) {
            TourSport.swim => 'PACE /100 YD',
            TourSport.triathlon => 'MPH',
            _ => 'TIME',
          }),
          findsOneWidget,
        );
        appRouter.go('/calendar');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // A triathlon counts the run; for the rest, today's run is a quiet
        // cross-training mark, with its legend.
        if (sport.isTriathlon) {
          expect(find.text('Cross-training'), findsNothing);
          return;
        }
        await tester.scrollUntilVisible(
          find.text('Cross-training'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Cross-training'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
