import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:setlist_tracker/data/providers.dart';
import 'package:setlist_tracker/data/repositories/repositories.dart';
import 'package:setlist_tracker/models/tour.dart';
import 'package:setlist_tracker/theme/app_theme.dart';
import 'package:setlist_tracker/ui/tour/book_tour_screen.dart';
import 'package:setlist_tracker/ui/widgets/stage_widgets.dart';

/// Keeps what "Book The Tour" saves.
class _FakeTours implements TourRepository {
  final saved = <Tour>[];

  @override
  Future<void> save(Tour item) async => saved.add(item);

  @override
  Future<Tour?> getById(String id) async =>
      saved.where((t) => t.id == id).firstOrNull;

  @override
  Future<void> delete(String id) async {}

  @override
  Stream<List<Tour>> watchAll() => Stream.value(saved);
}

/// What each Genre's quiz is answered with.
typedef _Answers = ({
  TourEvent? event,
  String weekly,
  String longest,
  int questions,
});

const _answers = <TourSport, _Answers>{
  TourSport.walk: (
    event: TourEvent.walkHalf,
    weekly: '15',
    longest: '6',
    questions: 8,
  ),
  TourSport.hike: (
    event: TourEvent.bigHike,
    weekly: '12',
    longest: '6',
    questions: 7,
  ),
  TourSport.ride: (
    event: TourEvent.century,
    weekly: '80',
    longest: '35',
    questions: 8,
  ),
  TourSport.swim: (
    event: TourEvent.swimMile,
    weekly: '6000',
    longest: '1500',
    questions: 8,
  ),
  TourSport.row: (
    event: TourEvent.row5k,
    weekly: '20000',
    longest: '6000',
    questions: 8,
  ),
  TourSport.triathlon: (
    event: TourEvent.triOlympic,
    weekly: '5',
    longest: '90',
    questions: 8,
  ),
  TourSport.strength: (event: null, weekly: '3', longest: '50', questions: 5),
  // Strength is Gym only, so it has no Studio or Live question.
  TourSport.hiit: (event: null, weekly: '2', longest: '40', questions: 6),
  TourSport.yoga: (event: null, weekly: '3', longest: '60', questions: 6),
};

void main() {
  late _FakeTours tours;

  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(750, 1624);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tours = _FakeTours();
    final router = GoRouter(
      initialLocation: '/tour/book',
      routes: [
        GoRoute(
          path: '/tour',
          builder: (_, _) => const Scaffold(body: Text('TOUR PAGE')),
          routes: [
            GoRoute(path: 'book', builder: (_, _) => const BookTourScreen()),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tourRepositoryProvider.overrideWithValue(tours)],
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(375, 812),
            textScaler: TextScaler.linear(textScale),
          ),
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool nextEnabled(WidgetTester tester) =>
      tester.widget<StageButton>(find.byType(StageButton)).onPressed != null;

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) async {
    expect(nextEnabled(tester), isTrue);
    await tap(tester, find.byType(StageButton));
  }

  Future<void> type(WidgetTester tester, String text, {int at = 0}) async {
    await tester.enterText(find.byType(TextField).at(at), text);
    await tester.pump();
  }

  /// Picks [sport] on the Genre step and answers every question through to
  /// the preview, checking the question count on the way.
  Future<void> answer(WidgetTester tester, TourSport sport) async {
    final a = _answers[sport]!;
    expect(find.text('Pick a Genre'), findsOneWidget);
    await tap(tester, find.text(sport.label));
    await next(tester);
    // At 150% text the focused field may scroll the count off screen.
    expect(
      find.text('Question 1 of ${a.questions}', skipOffstage: false),
      findsOneWidget,
    );
    if (a.event != null) {
      expect(nextEnabled(tester), isFalse);
      if (sport == TourSport.hike) {
        await type(tester, '14');
        await type(tester, '3500', at: 1);
      } else {
        await tap(tester, find.text(a.event!.label));
      }
      await next(tester);
    }
    // When is Opening (or Closing) Night?
    expect(find.text('WHEN IS ${sport.finale.toUpperCase()}?'), findsOneWidget);
    await tap(tester, find.text('Help me pick'));
    await next(tester);
    // Weekly volume, then the longest session.
    expect(nextEnabled(tester), isFalse);
    await type(tester, a.weekly);
    await next(tester);
    await type(tester, a.longest);
    await next(tester);
    // Paces are optional: blank goes by feel.
    if (!sport.isResidency) await next(tester);
    await next(tester); // days
    if (a.questions == 8 || sport.isResidency && a.questions == 6) {
      await next(tester); // Headliner day
      // Studio or live, last.
      await tap(tester, find.text(VenuePreference.mix.label));
    }
    expect(find.text('SEE THE TOUR'), findsOneWidget);
    await next(tester);
    expect(find.text('YOUR TOUR'), findsOneWidget);
  }

  testWidgets('Run is picked first and keeps its nine questions', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Pick a Genre'), findsOneWidget);
    for (final s in TourSport.values) {
      await tester.ensureVisible(find.text(s.label));
      expect(find.text(s.label), findsOneWidget);
    }
    await next(tester);
    expect(find.text('Question 1 of 9'), findsOneWidget);
    expect(find.text('WHAT ARE YOU RACING?'), findsOneWidget);
    // Back returns to the Genres.
    await tap(tester, find.text('Back'));
    expect(find.text('Pick a Genre'), findsOneWidget);
  });

  for (final sport in TourSport.values.where((s) => !s.isRun)) {
    testWidgets('${sport.label}: the Genre\'s questions book its Tour', (
      tester,
    ) async {
      await pump(tester);
      await answer(tester, sport);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('BOOK THE TOUR'));
      final t = tours.saved.single;
      expect(t.sport, sport);
      expect(t.event, _answers[sport]!.event);
      expect(t.name, contains(sport.isResidency ? 'Residency' : 'Tour'));
      expect(t.weeks.last.shows.last.title, sport.finale);
      // Every Show is planned in the Genre's sports.
      for (final p in t.allShows) {
        expect(sport.sports, contains(p.sportIn(t)));
      }
      if (sport == TourSport.hike) {
        expect(t.setup.eventMiles, 14);
        expect(t.setup.eventClimbFeet, 3500);
      }
      if (sport == TourSport.swim) {
        // 6000 yards a week, stored as miles.
        expect(t.setup.currentWeeklyMiles, closeTo(6000 / 1760, 0.01));
      }
      if (sport.isResidency || sport.isTriathlon) {
        expect(
          t.setup.weeklyMinutes,
          double.parse(_answers[sport]!.weekly) * 60,
        );
      }
      // Stored JSON carries the Genre at the top level.
      final json = t.toJson();
      expect(json['sport'], sport.name);
      if (sport.isResidency) {
        expect(json.containsKey('event'), isFalse);
      } else {
        expect(json['event'], _answers[sport]!.event!.key);
      }
    });
  }

  for (final sport in [
    TourSport.triathlon,
    TourSport.swim,
    TourSport.hike,
    TourSport.yoga,
  ]) {
    testWidgets('${sport.label} quiz fits at 150% text', (tester) async {
      await pump(tester, textScale: 1.5);
      // The Genre cards themselves, scrolled through, without overflow.
      for (final s in TourSport.values) {
        await tester.ensureVisible(find.text(s.label));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await pump(tester, textScale: 1.5);
      await answer(tester, sport);
      expect(tester.takeException(), isNull);
    });
  }
}
