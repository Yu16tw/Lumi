// 《學院手冊》: every chapter, numbers from the game's own rules, the button
// at the top right, and the pointer that is shown once.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/lore.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/friend_story.dart';
import 'package:lumi/screens/handbook.dart';
import 'package:lumi/screens/home.dart';
import 'package:lumi/widgets/book_button.dart';

import 'management_screens.dart';

StoryBook book() => StoryBook(Lore.parse(File('assets/data/friends_lore_v2.json').readAsStringSync()),
    BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync()));

Finder k(String s) => find.byKey(Key(s));

void main() {
  test('every chapter is there, one leaf for each friend, and nothing is missing', () {
    final pages = handbookPages(book(), (_) {});
    expect({for (final p in pages) p.chapter}, {0, 1, 2, 3, 4, 5, 6});
    expect(handbookChapters, hasLength(6));
    // contents first, then the chapters in order
    expect(pages.map((p) => p.chapter).toList(), [...pages.map((p) => p.chapter)]..sort());
    final two = [for (final p in pages) if (p.chapter == 2) p.title];
    for (final f in friendSpecs.values) {
      expect(two, contains(f.nameZh));
    }
  });

  // 1.3 is the phone's large text; 1.95 is phone 1.5 with LUMI's own 130% on top
  for (final size in const [1.3, 1.95]) {
    testWidgets('every leaf opens on a small phone with text x$size, without overflow', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final b = book();
    await tester.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(size)), child: child!),
        home: HandbookScreen(book: b)));
    await tester.pump();
    final total = handbookPages(b, (_) {}).length;
    for (var i = 1; i <= total; i++) {
      expect(find.text('第 $i 頁，共 $total 頁'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'page $i');
      if (i < total) {
        await tester.tap(k('handbook-next'));
        await tester.pumpAndSettle();
      }
    }
    for (var chapter = 1; chapter <= 6; chapter++) {
      await tester.tap(k('handbook-tab-$chapter'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'chapter $chapter');
    }
    await tester.tap(k('handbook-toc'));
    await tester.pumpAndSettle();
    expect(k('handbook-toc-1'), findsOneWidget);
  });
  }

  testWidgets('the workshop chapter shows the prices the game plays with', (tester) async {
    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final pages = handbookPages(book(), (_) {});
    final goods = pages.firstWhere((p) => p.title == '合成物');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: goods.build))));
    for (final r in recipes) {
      expect(k('handbook-recipe-${r.id}'), findsOneWidget);
      expect(find.textContaining('直接兌換 ${r.price} 星光'), findsWidgets);
    }
  });

  testWidgets('the building chapter can be searched and filtered by series', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final b = book();
    await tester.pumpWidget(MaterialApp(home: HandbookScreen(book: b, chapter: 4)));
    await tester.pumpAndSettle();
    expect(find.text('找到 ${b.catalog.defs.length} 棟'), findsOneWidget);
    await tester.enterText(k('handbook-search'), '奶油雲屋');
    await tester.pump();
    expect(find.text('找到 1 棟'), findsOneWidget);
    await tester.enterText(k('handbook-search'), '');
    await tester.tap(k('handbook-series-winter'));
    await tester.pump();
    final winter = b.catalog.defs.where((d) => d.series == 'winter').length;
    expect(find.text('找到 $winter 棟'), findsOneWidget);
  });

  testWidgets('the pointer at the book is shown once, and the button stays at the top right', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester);
    Future<void> home() async {
      await tester.pumpWidget(const MaterialApp(key: Key('a'), home: HomeScreen()));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await home();
    expect(k('book-hint'), findsOneWidget);
    expect(find.byType(BookButton), findsOneWidget);
    final button = tester.getRect(k('open-handbook'));
    expect(button.right, lessThanOrEqualTo(360));
    expect(button.left, greaterThan(270));
    expect(button.top, lessThan(80));
    expect(tester.takeException(), isNull);
    // two taps in the same instant open one book, not two
    await tester.tap(k('open-handbook'));
    await tester.tap(k('open-handbook'), warnIfMissed: false);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(HandbookScreen, skipOffstage: false), findsOneWidget);
    Navigator.of(tester.element(find.byType(HandbookScreen))).pop();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(k('book-hint'), findsNothing);
    expect(Services.store.prefs.bookTourSeen, isTrue);

    await tester.pumpWidget(const SizedBox());
    await home();
    expect(k('book-hint'), findsNothing, reason: 'only once');
    await w.close(tester);
  });
}
