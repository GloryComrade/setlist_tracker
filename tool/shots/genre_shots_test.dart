// Screenshots of Genre Tours with the real fonts, for review. Not part of
// the suite (it lives under tool/):
//
//   flutter test tool/shots/genre_shots_test.dart
//
// PNGs land in build/genre_shots/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
import 'package:setlist_tracker/ui/widgets/stage_widgets.dart';

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final l = FontLoader(name);
    for (final f in files) {
      l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await l.load();
  }

  await family('Archivo', [
    for (final w in ['400', '600', '700', '800']) 'assets/fonts/Archivo-$w.ttf',
  ]);
  await family('ArchivoCondensed', [
    'assets/fonts/Archivo-ExtraCondensedBlack.ttf',
  ]);
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ?? '/home/user/flutter';
  await family('MaterialIcons', [
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

DateTime _sundayIn(int weeks) {
  final d = _today().add(Duration(days: weeks * 7));
  return DateTime(d.year, d.month, d.day + (DateTime.sunday - d.weekday) % 7);
}

Tour _tour(TourSport sport, TourEvent? event, int weeks) {
  var n = 0;
  return TourBuilder(newId: () => 'p${n++}')
      .build(
        TourSetup(
          raceDate: _sundayIn(weeks),
          goal: TourGoal.finish,
          currentWeeklyMiles: sport == TourSport.swim ? 6000 / 1760 : 60,
          longestRecentRunMiles: sport == TourSport.swim ? 1500 / 1760 : 25,
          daysPerWeek: 5,
          headlinerWeekday: DateTime.sunday,
          venuePreference: VenuePreference.mix,
          sport: sport,
          event: event,
          weeklyMinutes: sport.isTriathlon || sport.isResidency ? 300 : null,
          longestMinutes: sport.isTriathlon || sport.isResidency ? 75 : null,
          swim500Seconds: sport == TourSport.swim || sport.isTriathlon
              ? 540
              : null,
          rideMph: sport == TourSport.ride || sport.isTriathlon ? 16 : null,
          easyPaceSecondsPerMile: sport.isTriathlon ? 600 : null,
        ),
        today: _today().subtract(const Duration(days: 21)),
      )
      .tour!;
}

final _key = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final b = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/genre_shots/$name.png')..createSync(recursive: true);
    f.writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

Future<void> _pump(
  WidgetTester tester,
  Database db,
  String start, {
  double scale = 1,
  double height = 812,
}) async {
  tester.view.physicalSize = Size(390, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _key,
      child: ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MediaQuery(
          data: MediaQueryData(
            size: Size(390, height),
            textScaler: TextScaler.linear(scale),
          ),
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: appRouter,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  appRouter.go('/setlist');
  await tester.pumpAndSettle();
  appRouter.go(start);
  await _settle(tester);
}

Future<Database> _db(WidgetTester tester, String name, Tour? tour) async =>
    (await tester.runAsync(() async {
      final db = await newDatabaseFactoryMemory().openDatabase(name);
      if (tour != null) await SembastTourRepository(db).save(tour);
      final now = DateTime.now();
      await SembastShowRepository(db).save(
        Show(
          id: 'run1',
          date: _today().subtract(const Duration(days: 2, hours: -7)),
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
    }))!;

void main() {
  setUpAll(_loadFonts);

  for (final scale in [1.0, 1.5]) {
    final pct = (scale * 100).round();
    testWidgets('quiz genre step $pct', (tester) async {
      final db = await _db(tester, 'q$pct', null);
      await _pump(tester, db, '/tour/book', scale: scale, height: 1400);
      await _shot(tester, 'quiz-genre-step-$pct');
      await tester.tap(find.text('Triathlon'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(StageButton));
      await tester.pumpAndSettle();
      await _shot(tester, 'quiz-tri-event-$pct');
    });
  }

  final cases = <(String, TourSport, TourEvent?, int)>[
    ('tri-olympic', TourSport.triathlon, TourEvent.triOlympic, 14),
    ('swim-mile', TourSport.swim, TourEvent.swimMile, 10),
    ('ride-century', TourSport.ride, TourEvent.century, 12),
    ('yoga-residency', TourSport.yoga, null, 8),
  ];
  for (final (name, sport, event, weeks) in cases) {
    for (final scale in [1.0, 1.5]) {
      final pct = (scale * 100).round();
      testWidgets('tour $name $pct', (tester) async {
        final tour = _tour(sport, event, weeks);
        final db = await _db(tester, '$name$pct', tour);
        await _pump(tester, db, '/tour', scale: scale, height: 2600);
        await _shot(tester, 'tour-$name-$pct');
        if (scale == 1) {
          final p = tour.allShows.firstWhere(
            (p) =>
                !p.date.isBefore(_today()) && p.workoutType != WorkoutType.easy,
          );
          appRouter.go('/tour/show/${p.id}');
          await _settle(tester);
          await _shot(tester, 'planned-$name');
          appRouter.go('/calendar');
          await _settle(tester);
          await _shot(tester, 'calendar-$name');
        }
      });
    }
  }
}
