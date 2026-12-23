// 《雲海圖鑑》: 26 pages of content, pages that light up from the zones an island
// already has, and no overflow on a small phone with large text.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/atlas.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/themes.dart';
import 'package:lumi/screens/atlas.dart';
import 'package:lumi/screens/handbook.dart';

import 'handbook_test.dart' show book;

final pages = parseAtlas(File(kAtlasAsset).readAsStringSync());
final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

Finder k(String s) => find.byKey(Key(s));

Future<void> phone(WidgetTester tester, Widget home, {double text = 1}) async {
  tester.view.physicalSize = const Size(1080, 2280);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
      home: home));
  await tester.pumpAndSettle();
}

void main() {
  test('each of the 26 pieces of land has one complete page', () {
    expect(pages, hasLength(26));
    expect({for (final p in pages) p.zone}, kLand.toSet());
    for (final p in pages) {
      expect(p.name, zoneNames[p.zone]);
      expect(ThemeSeries.values.map((s) => s.id), contains(p.series), reason: p.zone);
      expect(friendSpecs.keys, contains(p.friend), reason: p.zone);
      expect(catalog[p.landmark], isNotNull, reason: p.zone);
      expect(File(catalog[p.landmark]!.framePath(0)).existsSync(), isTrue, reason: p.landmark);
      expect(p.story.runes.length, inInclusiveRange(120, 180), reason: p.zone);
      expect(p.scene, isNotEmpty);
      expect(p.hint, isNotEmpty);
    }
    expect({for (final p in pages) p.story}, hasLength(26));
    expect({for (final p in pages) p.friend}, friendSpecs.keys.toSet());
  });

  test('no page asks or blames anything', () {
    for (final p in pages) {
      for (final word in ['還沒', '快點', '應該', '連續', '落後', '失敗']) {
        expect('${p.scene}${p.story}${p.hint}', isNot(contains(word)), reason: p.zone);
      }
    }
  });

  test('the clue names a neighbour and the price of the island', () {
    final start = kFirstZones.toSet();
    final near = kLand.firstWhere((z) => canUnlockZone(z, start));
    expect(unlockClue(near, start), contains('${zoneCost(near, start)} 星光'));
    final far = kLand.firstWhere((z) => !start.contains(z) && !canUnlockZone(z, start));
    for (final n in zoneNeighbours(far)) {
      expect(unlockClue(far, start), contains(zoneNames[n]!));
    }
  });

  testWidgets('zones an island already has are lit, the others are shadows with a clue', (tester) async {
    // an island from before: the sixteen squares in the middle
    final old = {for (var x = 1; x <= 4; x++) for (var y = 1; y <= 4; y++) zoneId(x, y)};
    await phone(tester, AtlasScreen(pages: pages, unlocked: old, catalog: catalog));
    expect(find.text('已點亮 16 / 26 頁'), findsOneWidget);

    final lit = pages.firstWhere((p) => old.contains(p.zone));
    await tester.tap(k('atlas-tile-${lit.zone}'));
    await tester.pumpAndSettle();
    expect(k('atlas-picture-${lit.zone}'), findsOneWidget);
    await tester.scrollUntilVisible(k('atlas-story-${lit.zone}'), 100, scrollable: find.byType(Scrollable).last);
    expect(find.text(lit.story), findsOneWidget);

    await tester.tap(k('atlas-toc'));
    await tester.pumpAndSettle();
    final dark = pages.firstWhere((p) => !old.contains(p.zone));
    await tester.tap(k('atlas-tile-${dark.zone}'));
    await tester.pumpAndSettle();
    expect(k('atlas-shadow-${dark.zone}'), findsOneWidget);
    expect(find.text(dark.story), findsNothing);
    await tester.scrollUntilVisible(k('atlas-clue-${dark.zone}'), 100, scrollable: find.byType(Scrollable).last);
    expect(find.text(dark.hint), findsOneWidget);
  });

  // 1.3 is LUMI's largest step on its own; 1.95 adds the phone's 1.5
  for (final text in const [1.0, 1.3, 1.95]) {
    for (final all in const [true, false]) {
      testWidgets('every leaf fits 360 x 760 with text x$text, ${all ? 'all lit' : 'a new island'}', (tester) async {
        await phone(tester, AtlasScreen(pages: pages, unlocked: all ? kLand.toSet() : kFirstZones.toSet(), catalog: catalog), text: text);
        for (var i = 0; i <= pages.length; i++) {
          expect(tester.takeException(), isNull, reason: 'page $i');
          // to the bottom of the leaf, so that everything on it is laid out
          await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'page $i');
          if (i < pages.length) {
            await tester.tap(k('atlas-next'));
            await tester.pumpAndSettle();
          }
        }
        expect(find.text('第 26 頁，共 26 頁'), findsOneWidget);
      });
    }
  }

  testWidgets('the handbook leads to the atlas', (tester) async {
    await phone(tester, HandbookScreen(book: book()), text: 1.95);
    expect(k('handbook-atlas'), findsOneWidget);
    await tester.scrollUntilVisible(k('handbook-toc-atlas'), 200, scrollable: find.byType(Scrollable).last);
    expect(tester.takeException(), isNull);
  });
}
