import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart' show newDatabaseFactoryMemory;
import 'package:setlist_tracker/app.dart';
import 'package:setlist_tracker/data/gps/live_recorder.dart';
import 'package:setlist_tracker/data/gps/location_source.dart';
import 'package:setlist_tracker/data/providers.dart';
import 'package:setlist_tracker/data/settings/app_settings.dart';
import 'package:setlist_tracker/data/settings/your_genres.dart';
import 'package:setlist_tracker/logic/gps_math.dart';
import 'package:setlist_tracker/logic/spoken.dart';
import 'package:setlist_tracker/logic/sport_format.dart';
import 'package:setlist_tracker/models/enums.dart';
import 'package:setlist_tracker/models/gear.dart';
import 'package:setlist_tracker/models/gps_track.dart';
import 'package:setlist_tracker/models/show.dart';
import 'package:setlist_tracker/models/sport.dart';
import 'package:setlist_tracker/models/track.dart';
import 'package:setlist_tracker/models/venue_details.dart';
import 'package:setlist_tracker/theme/app_theme.dart';
import 'package:setlist_tracker/ui/setlist/setlist_screen.dart';

Show _show(
  String id, {
  Sport sport = Sport.run,
  Venue venue = Venue.live,
  double miles = 5,
  int seconds = 2700,
  DateTime? date,
  String? gearId,
  ShowExtras? extras,
  StudioDetails? studio,
  String? sportName,
  Map<String, Object?> unknown = const {},
}) => Show(
  id: id,
  date: date ?? DateTime(2026, 11, 20, 7),
  venue: venue,
  workoutType: WorkoutType.easy,
  distanceMiles: miles,
  durationSeconds: seconds,
  effort: 5,
  feel: Feel.good,
  gearId: gearId,
  sport: sport,
  sportName: sportName,
  extras: extras,
  studio: studio,
  live: venue == Venue.live ? const LiveDetails() : null,
  unknownFields: unknown,
  createdAt: DateTime.utc(2026, 11, 20),
  updatedAt: DateTime.utc(2026, 11, 20),
);

class _FakeLocation implements LocationSource {
  @override
  bool get available => true;

  @override
  Future<LocationAccess> requestAccess() async => LocationAccess.granted;

  @override
  Stream<GpsPoint> fixes() => const Stream.empty();

  @override
  Future<void> openSettings() async {}
}

/// The real app on an in-memory database, with [genres] as Your Genres.
Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  bool gps = false,
  List<Sport> genres = const [Sport.run],
  List<Show> shows = const [],
  double textScale = 1,
  Size size = const Size(800, 2400),
  String location = '/setlist',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final db = await tester.runAsync(
    () => newDatabaseFactoryMemory().openDatabase('genres.db'),
  );
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db!),
      if (gps) ...[
        locationSourceProvider.overrideWithValue(_FakeLocation()),
        recordingStoreProvider.overrideWithValue(MemoryRecordingStore()),
      ],
      settingsStoreProvider.overrideWithValue(
        MemorySettingsStore(AppSettings(genres: genres)),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.runAsync(() async {
    for (final s in shows) {
      await container.read(showRepositoryProvider).save(s);
    }
  });
  appRouter.go(location);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.dark(),
        routerConfig: appRouter,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  // Settings load from their store on first read.
  container.read(appSettingsProvider);
  await _settle(tester);
  return container;
}

/// Lets the in-memory database answer (real async), then settles.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> _tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Taps the form's Book it / Save changes and waits for the save.
Future<void> _save(WidgetTester tester, String label) async {
  final button = find.text(label);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await tester.tap(button);
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pumpAndSettle();
}

Future<List<Show>> _saved(WidgetTester tester, ProviderContainer c) async =>
    (await tester.runAsync(
      () => c.read(showRepositoryProvider).watchAll().first,
    ))!;

void main() {
  group('Your Genres', () {
    test('default to Runs only, and missing or unknown settings stay safe', () {
      expect(const AppSettings().genres, [Sport.run]);
      expect(AppSettings.fromJson(const {}).genres, [Sport.run]);
      expect(
        AppSettings.fromJson(const {
          'genres': ['ride', 'curling', 'swim'],
        }).genres,
        [Sport.ride, Sport.swim],
      );
      expect(
        AppSettings.fromJson(const {
          'genres': ['curling'],
        }).genres,
        [Sport.run],
      );
      const s = AppSettings(genres: [Sport.run, Sport.row]);
      expect(AppSettings.fromJson(s.toJson()), s);
    });

    test('last used first, and every Genre on the Setlist is included', () {
      final shows = [
        _show('a', sport: Sport.swim),
        _show('b', sport: Sport.run),
        _show('c', sport: Sport.swim),
      ];
      // Swims came in from Health though only Runs and Rides were picked.
      expect(orderYourGenres([Sport.run, Sport.ride], shows), [
        Sport.swim,
        Sport.run,
        Sport.ride,
      ]);
      expect(orderYourGenres([Sport.run], const []), [Sport.run]);
    });
  });

  group('Gear miles', () {
    test('count only Shows of the Genres the Gear is for', () {
      final now = DateTime.utc(2026);
      final shoes = Gear(
        id: 'shoes',
        name: 'Ghost',
        createdAt: now,
        updatedAt: now,
      );
      final bike = Gear(
        id: 'bike',
        name: 'Roadie',
        startingMiles: 100,
        sports: const [Sport.ride],
        createdAt: now,
        updatedAt: now,
      );
      final miles = gearMiles(
        [shoes, bike],
        [
          _show('1', miles: 6, gearId: 'shoes'),
          _show('2', miles: 4, gearId: 'shoes'),
          // A ride logged with the shoes doesn't wear them.
          _show('3', sport: Sport.ride, miles: 30, gearId: 'shoes'),
          _show('4', sport: Sport.ride, miles: 25, gearId: 'bike'),
        ],
      );
      expect(miles['shoes'], 10);
      expect(miles['bike'], 125);
    });

    test('old Gear reads as running Gear and keeps unknown fields', () {
      final g = Gear.fromJson(const {
        'id': 'g',
        'name': 'Ghost',
        'futureKey': 7,
      });
      expect(g.sports, [Sport.run]);
      expect(g.copyWith(retired: true).toJson()['futureKey'], 7);
    });
  });

  test('a recording keeps its Genre, and old recordings are Runs', () {
    final rec = LiveRecording.start(DateTime.utc(2026), sport: Sport.ride);
    expect(LiveRecording.fromJson(rec.toJson()).sport, Sport.ride);
    final old = rec.toJson()..remove('sport');
    expect(LiveRecording.fromJson(old).sport, Sport.run);
  });

  testWidgets('Go Live picks a Genre first; a ride reads in mph', (
    tester,
  ) async {
    final c = await _pumpApp(
      tester,
      gps: true,
      // Strength can't go Live, so it isn't offered.
      genres: const [Sport.run, Sport.ride, Sport.strength],
      location: '/live',
    );
    expect(find.widgetWithText(ChoiceChip, 'Strength'), findsNothing);
    expect(find.text('PACE NOW'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ride'));
    await tester.pumpAndSettle();
    expect(find.text('MPH NOW'), findsOneWidget);
    expect(find.text('PACE NOW'), findsNothing);

    await tester.tap(find.text('GO LIVE'));
    await tester.pump();
    await tester.pump();
    expect(find.text('RIDE · LIVE NOW'), findsOneWidget);
    // The chips go once the recording starts.
    expect(find.widgetWithText(ChoiceChip, 'Run'), findsNothing);
    expect(c.read(liveRecorderProvider).recording?.sport, Sport.ride);
    await c.read(liveRecorderProvider.notifier).clear();
    await tester.pumpAndSettle();
  });

  testWidgets('a runner goes Live as before, with no Genre chips', (
    tester,
  ) async {
    await _pumpApp(tester, gps: true, location: '/live');
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('PACE NOW'), findsOneWidget);
    expect(find.text('MPH'), findsOneWidget);
  });

  test('yards round-trip through the miles a swim is stored in', () {
    for (final yd in [25, 500, 1000, 1650, 4224]) {
      expect(yardsFromMiles(milesFromYards(yd)), yd);
    }
    expect(
      spokenSportDistance(Sport.swim, milesFromYards(1650)),
      '1,650 yards',
    );
  });

  group('Book a Show', () {
    testWidgets('a runner sees no Genre row: the form opens as before', (
      tester,
    ) async {
      await _pumpApp(tester, location: '/show/new');
      expect(find.text('WHAT KIND OF SHOW?'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Ride'), findsNothing);
      await tester.tap(find.text('LIVE SHOW'));
      await tester.pumpAndSettle();
      expect(find.text('GENRE'), findsNothing);
      expect(find.text('Surface'.toUpperCase()), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Distance'), findsOneWidget);
    });

    testWidgets('a trainer ride saves mph Tracks, watts and cadence', (
      tester,
    ) async {
      final c = await _pumpApp(
        tester,
        genres: const [Sport.run, Sport.ride],
        location: '/show/new',
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Ride'));
      await tester.pumpAndSettle();
      expect(
        find.text('Trainer ride. Speed for each stretch, watts and cadence.'),
        findsOneWidget,
      );
      await tester.tap(find.text('STUDIO SESSION'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, 'Trainer'), findsOneWidget);
      // No incline on a bike.
      expect(find.widgetWithText(TextFormField, 'Incline'), findsNothing);
      await _type(tester, 'Gym', 'Garage');
      await _type(tester, 'Distance', '20');
      await _type(tester, 'Duration', '1:00:00');
      await _type(tester, 'Avg power', '180');
      await _type(tester, 'Cadence', '88');
      expect(find.text('20.0 mph'), findsOneWidget);

      // A Track on the trainer asks for speed only.
      await _tapVisible(tester, find.text('Add Track'));
      expect(find.widgetWithText(TextFormField, 'Incline'), findsNothing);
      expect(find.text('mm:ss into the ride'), findsOneWidget);
      await tester.tap(find.text('Save Track'));
      await tester.pumpAndSettle();
      expect(find.text('15.0 mph · 1.25 mi'), findsOneWidget);
      expect(find.text('AVG INCLINE'), findsNothing);
      // Back to typed totals.
      await _tapVisible(
        tester,
        find.text('Use Track totals for distance and time'),
      );
      await _type(tester, 'Distance', '20');
      await _type(tester, 'Duration', '1:00:00');

      await _save(tester, 'BOOK IT');
      final saved = (await _saved(tester, c)).single;
      expect(saved.sport, Sport.ride);
      expect(saved.venue, Venue.studio);
      expect(saved.distanceMiles, 20);
      expect(saved.extras?.avgWatts, 180);
      expect(saved.extras?.cadence, 88);
      expect(saved.studio?.gymName, 'Garage');
      expect(saved.studio?.tracks.single.inclinePercent, 0);
      expect(saved.studio?.useTrackTotals, isFalse);

      // The Setlist reads it in mph.
      expect(find.text('20 mi'), findsWidgets);
      expect(find.text('20.0 mph'), findsOneWidget);
    });

    testWidgets('a pool swim counts laps × pool length in yards', (
      tester,
    ) async {
      final c = await _pumpApp(
        tester,
        genres: const [Sport.run, Sport.swim],
        location: '/show/new',
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Swim'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('STUDIO SESSION'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, 'Pool'), findsOneWidget);
      await _type(tester, 'Pool length', '25');
      await _type(tester, 'Laps', '40');
      expect(find.text('Laps × pool length.'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '1000'), findsOneWidget);
      await _type(tester, 'Duration', '20:00');
      expect(find.text('2:00 /100 yd'), findsOneWidget);
      await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Freestyle'));

      await _save(tester, 'BOOK IT');
      final saved = (await _saved(tester, c)).single;
      expect(saved.sport, Sport.swim);
      expect(yardsFromMiles(saved.distanceMiles), 1000);
      expect(saved.extras?.laps, 40);
      expect(saved.extras?.poolLengthYd, 25);
      expect(saved.extras?.stroke, SwimStroke.free);

      // On the ticket and as the week's total.
      expect(find.text('1,000 yd'), findsNWidgets(2));
      expect(find.text('2:00 /100 yd'), findsOneWidget);
    });

    testWidgets('a time-only Genre has no distance and needs only a time', (
      tester,
    ) async {
      final c = await _pumpApp(
        tester,
        genres: const [Sport.run, Sport.strength],
        location: '/show/new',
      );
      // Strength has one venue: straight to the form.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Strength'));
      await tester.pumpAndSettle();
      expect(find.text('WHAT KIND OF SHOW?'), findsNothing);
      expect(find.widgetWithText(TextFormField, 'Distance'), findsNothing);
      expect(find.text('PACE'), findsNothing);
      await _type(tester, 'Duration', '45:00');
      await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Upper body'));
      await _save(tester, 'BOOK IT');

      final saved = (await _saved(tester, c)).single;
      expect(saved.sport, Sport.strength);
      expect(saved.venue, Venue.studio);
      expect(saved.distanceMiles, 0);
      expect(saved.durationSeconds, 2700);
      expect(saved.extras?.strengthFocus, StrengthFocus.upper);
      // The ticket leads with the time.
      expect(find.text('45:00'), findsOneWidget);
      expect(find.text('45 min'), findsOneWidget);
    });

    testWidgets('a row saves its stroke rate; an Other saves its name', (
      tester,
    ) async {
      final c = await _pumpApp(
        tester,
        genres: const [Sport.run, Sport.row, Sport.other],
        location: '/show/new',
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Row'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('STUDIO SESSION'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, 'Rowing machine'),
        findsOneWidget,
      );
      await _type(tester, 'Distance', '3.107');
      await _type(tester, 'Duration', '20:00');
      expect(find.text('2:00 /500 m'), findsOneWidget);
      await _type(tester, 'Stroke rate', '26');
      await _save(tester, 'BOOK IT');

      await tester.tap(find.text('Book a Show'));
      await tester.pumpAndSettle();
      // Last used first: the Row is picked.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Other'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LIVE SHOW'));
      await tester.pumpAndSettle();
      await _type(tester, 'What was it?', 'Pickleball');
      await _type(tester, 'Duration', '1:30:00');
      await _save(tester, 'BOOK IT');

      final saved = await _saved(tester, c);
      final row = saved.firstWhere((s) => s.sport == Sport.row);
      expect(row.extras?.strokeRate, 26);
      final other = saved.firstWhere((s) => s.sport == Sport.other);
      expect(other.sportLabel, 'Pickleball');
      expect(other.distanceMiles, 0);
      expect(find.text('PICKLEBALL · EASY · OUTDOORS'), findsOneWidget);
    });

    testWidgets('only Gear for the Genre is offered', (tester) async {
      final now = DateTime.utc(2026);
      final c = await _pumpApp(
        tester,
        genres: const [Sport.run, Sport.ride],
        location: '/setlist',
      );
      await tester.runAsync(() async {
        final repo = c.read(gearRepositoryProvider);
        await repo.save(
          Gear(id: 's', name: 'Ghost', createdAt: now, updatedAt: now),
        );
        await repo.save(
          Gear(
            id: 'b',
            name: 'Roadie',
            sports: const [Sport.ride],
            createdAt: now,
            updatedAt: now,
          ),
        );
      });
      await tester.tap(find.text('Book a Show'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LIVE SHOW'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'Ghost'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Roadie'), findsNothing);
      await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Ride'));
      expect(find.widgetWithText(ChoiceChip, 'Ghost'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Roadie'), findsOneWidget);
    });

    testWidgets(
      'editing keeps the Genre, extras and fields from newer builds',
      (tester) async {
        const unknown = {
          'futureField': {'a': 1, 'b': 'two'},
          'heartZones': [1, 2, 3],
        };
        final ride = _show(
          'ride',
          sport: Sport.ride,
          venue: Venue.studio,
          miles: 20.1234,
          seconds: 3725,
          extras: const ShowExtras(
            avgWatts: 201,
            cadence: 90,
            // Not a ride field, but it was saved: it stays.
            laps: 3,
          ),
          studio: const StudioDetails(
            gymName: 'Garage',
            treadmillName: 'Kickr',
            savedMixId: 'mix-1',
            tracks: [
              Track(
                startSeconds: 0,
                endSeconds: 600,
                speedMph: 17,
                inclinePercent: 0,
              ),
            ],
            useTrackTotals: false,
          ),
          unknown: unknown,
        );
        final swim = _show(
          'swim',
          sport: Sport.swim,
          venue: Venue.live,
          miles: 0.94,
          seconds: 1980,
          extras: const ShowExtras(stroke: SwimStroke.mixed),
          unknown: const {'waterTempF': 64},
        );
        final c = await _pumpApp(
          tester,
          shows: [ride, swim],
          location: '/show/ride/edit',
        );
        expect(find.text('EDIT SHOW'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, '201'), findsOneWidget);
        await _save(tester, 'SAVE CHANGES');

        appRouter.go('/show/swim/edit');
        await _settle(tester);
        // 0.94 mi is 1,654 yd.
        expect(find.widgetWithText(TextFormField, '1654'), findsOneWidget);
        await _save(tester, 'SAVE CHANGES');

        final saved = {for (final s in await _saved(tester, c)) s.id: s};
        final r = saved['ride']!;
        expect(r.sport, Sport.ride);
        expect(r.distanceMiles, 20.1234);
        expect(r.durationSeconds, 3725);
        expect(r.extras?.toJson(), ride.extras!.toJson());
        expect(r.unknownFields, unknown);
        expect(r.toJson()['futureField'], unknown['futureField']);
        expect(r.studio?.toJson(), ride.studio!.toJson());
        final s = saved['swim']!;
        expect(s.sport, Sport.swim);
        expect(s.distanceMiles, 0.94);
        expect(s.extras?.stroke, SwimStroke.mixed);
        expect(s.unknownFields, {'waterTempF': 64});
      },
    );
  });

  group('Setlist', () {
    testWidgets('an all-Run Setlist has no Genre filter and no glyphs', (
      tester,
    ) async {
      await _pumpApp(tester, shows: [_show('a'), _show('b', miles: 3)]);
      expect(find.text('All Genres'), findsNothing);
      expect(find.text('EASY · LIVE SHOW'), findsNWidgets(2));
      expect(find.text('8 mi'), findsWidgets);
    });

    testWidgets('more than one Genre brings the filter, units and glyphs', (
      tester,
    ) async {
      await _pumpApp(
        tester,
        shows: [
          _show('run', miles: 5, seconds: 2700),
          _show(
            'swim',
            sport: Sport.swim,
            venue: Venue.studio,
            miles: milesFromYards(1650),
            seconds: 1980,
            date: DateTime(2026, 11, 19, 7),
          ),
          _show(
            'ride',
            sport: Sport.ride,
            miles: 18.2,
            seconds: 3600,
            date: DateTime(2026, 11, 18, 7),
          ),
        ],
      );
      expect(find.text('All Genres'), findsOneWidget);
      expect(find.text('1,650 yd'), findsOneWidget);
      expect(find.text('2:00 /100 yd'), findsOneWidget);
      expect(find.text('18.2 mph'), findsOneWidget);
      expect(find.text('RUN · EASY · OUTDOOR'), findsOneWidget);
      expect(find.text('SWIM · EASY · POOL'), findsOneWidget);
      // Mixed Genres add up time, not miles.
      expect(find.text('2 hr 18 min'), findsOneWidget);

      await tester.tap(find.text('All Genres'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Swims').last);
      await tester.pumpAndSettle();
      expect(find.text('1,650 yd'), findsNWidgets(2));
      expect(find.text('18.2 mph'), findsNothing);
      expect(find.text('RUN · EASY · OUTDOOR'), findsNothing);
    });

    test('week totals: Runs in miles as always, one Genre in its unit', () {
      expect(
        weekTotalText([_show('a', miles: 5), _show('b', miles: 3.1)]),
        '8.1 mi',
      );
      expect(
        weekTotalText([
          _show('a', sport: Sport.swim, miles: milesFromYards(1000)),
          _show('b', sport: Sport.swim, miles: milesFromYards(500)),
        ]),
        '1,500 yd',
      );
      expect(
        weekTotalText([_show('a', sport: Sport.yoga, miles: 0, seconds: 3600)]),
        '1 hr',
      );
    });
  });

  testWidgets('the Show page reads a swim in yards, /100 yd, laps, stroke', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      shows: [
        _show(
          'swim',
          sport: Sport.swim,
          venue: Venue.studio,
          miles: milesFromYards(1000),
          seconds: 1200,
          extras: const ShowExtras(
            laps: 40,
            poolLengthYd: 25,
            stroke: SwimStroke.free,
          ),
          studio: const StudioDetails(),
        ),
      ],
      location: '/show/swim',
    );
    expect(find.text('1,000 yd'), findsOneWidget);
    expect(find.text('2:00 /100 yd  ·  20:00'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    expect(find.text('Freestyle'), findsOneWidget);
    expect(find.text('25 yd'), findsOneWidget);
    // No treadmill words on a pool swim.
    expect(find.text('No Tracks logged.'), findsNothing);
    expect(find.text('INCLINE'), findsNothing);
  });

  group('150% text on a phone', () {
    // The real fonts: the test font's square glyphs are far wider.
    setUpAll(() async {
      for (final (family, files) in const [
        ('ArchivoCondensed', ['Archivo-ExtraCondensedBlack.ttf']),
        (
          'Archivo',
          [
            'Archivo-400.ttf',
            'Archivo-600.ttf',
            'Archivo-700.ttf',
            'Archivo-800.ttf',
          ],
        ),
      ]) {
        final loader = FontLoader(family);
        for (final f in files) {
          loader.addFont(rootBundle.load('assets/fonts/$f'));
        }
        await loader.load();
      }
    });

    for (final sport in [
      Sport.run,
      Sport.ride,
      Sport.swim,
      Sport.row,
      Sport.other,
    ]) {
      testWidgets('the ${sport.label} form fits', (tester) async {
        await _pumpApp(
          tester,
          genres: [Sport.walk, sport],
          location: '/show/new',
          textScale: 1.5,
          size: const Size(780, 1688),
        );
        await tester.tap(find.widgetWithText(ChoiceChip, sport.label));
        await tester.pumpAndSettle();
        if (find.text('STUDIO SESSION').evaluate().isNotEmpty) {
          await tester.tap(find.text('STUDIO SESSION'));
          await tester.pumpAndSettle();
        }
        // Scroll through the whole form: any overflow fails the test.
        await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a mixed Setlist fits', (tester) async {
      await _pumpApp(
        tester,
        textScale: 1.5,
        size: const Size(780, 1688),
        shows: [
          _show('run'),
          _show(
            'ride',
            sport: Sport.ride,
            venue: Venue.studio,
            miles: 42.5,
            seconds: 9000,
            studio: const StudioDetails(),
          ),
        ],
      );
      expect(find.text('All Genres'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
