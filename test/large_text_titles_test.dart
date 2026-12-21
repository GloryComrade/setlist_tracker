import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:setlist_tracker/app.dart';
import 'package:setlist_tracker/data/providers.dart';
import 'package:setlist_tracker/theme/app_theme.dart';

/// Poster titles break only between words on the smallest phone at 200% text.
void main() {
  setUpAll(() async {
    final font = FontLoader(
      'ArchivoCondensed',
    )..addFont(rootBundle.load('assets/fonts/Archivo-ExtraCondensedBlack.ttf'));
    await font.load();
  });

  void expectWholeWords(WidgetTester tester, String title) {
    final finder = find.text(title);
    expect(finder, findsWidgets, reason: title);
    for (final e in finder.evaluate()) {
      final paragraph =
          find
                  .descendant(
                    of: find.byElementPredicate((x) => x == e),
                    matching: find.byType(RichText),
                    matchRoot: true,
                  )
                  .evaluate()
                  .first
                  .renderObject!
              as RenderParagraph;
      for (final word in RegExp(r'\S+').allMatches(title)) {
        final tops = paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: word.start, extentOffset: word.end),
            )
            .map((b) => b.top.round())
            .toSet();
        expect(tops, hasLength(1), reason: '${word[0]} breaks in "$title"');
      }
    }
  }

  testWidgets('titles keep their words whole', (tester) async {
    tester.view.physicalSize = const Size(320, 3000);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await tester.runAsync(
      () => newDatabaseFactoryMemory().openDatabase('large.db'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db!)],
        child: MaterialApp.router(
          theme: AppTheme.dark(),
          routerConfig: appRouter,
        ),
      ),
    );
    for (final (path, titles) in [
      ('/backstage', ['GOLD RECORDS', 'THE RECORD WALL']),
      ('/backstage/gold-records', ['GOLD RECORDS']),
      ('/show/new', ['STUDIO SESSION', 'LIVE SHOW']),
    ]) {
      appRouter.go(path);
      await tester.pumpAndSettle();
      for (final t in titles) {
        expectWholeWords(tester, t);
      }
    }
  });
}
