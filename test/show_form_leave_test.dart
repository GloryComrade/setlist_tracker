import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:setlist_tracker/app.dart';
import 'package:setlist_tracker/data/providers.dart';
import 'package:setlist_tracker/theme/app_theme.dart';

/// Leaving the Show form asks first when something was typed.
void main() {
  Future<void> openForm(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final db = await tester.runAsync(
      () => newDatabaseFactoryMemory().openDatabase('leave.db'),
    );
    appRouter.go('/setlist');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db!)],
        child: MaterialApp.router(
          theme: AppTheme.dark(),
          routerConfig: appRouter,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Book a Show'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LIVE SHOW'));
    await tester.pumpAndSettle();
  }

  const ask = 'Leave without booking?';

  testWidgets('an untouched form just closes', (tester) async {
    await openForm(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(ask), findsNothing);
    expect(find.text('BOOK A SHOW'), findsNothing);
  });

  testWidgets('Cancel keeps what was typed, Leave closes', (tester) async {
    await openForm(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Route'),
      'River Loop',
    );
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(ask), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('River Loop'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text(ask), findsNothing);
    expect(find.text('BOOK A SHOW'), findsNothing);
  });

  testWidgets('a link away asks too', (tester) async {
    await openForm(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Route'),
      'River Loop',
    );
    await tester.pump();
    appRouter.go('/tour');
    await tester.pumpAndSettle();
    expect(find.text(ask), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('River Loop'), findsOneWidget);
  });
}
