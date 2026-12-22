// An iPhone with a notch and a home bar: nothing to tap may hide under them.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/lore.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/screens/friend_story.dart';
import 'package:lumi/screens/handbook.dart';
import 'package:lumi/screens/home.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/settings.dart';

import 'management_screens.dart';

const top = 59.0, bottom = 34.0, height = 852.0;

void main() {
  testWidgets('buttons stay inside the safe area of an iPhone', (tester) async {
    tester.view.physicalSize = const Size(393 * 3, height * 3);
    tester.view.devicePixelRatio = 3;
    const bars = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    tester.view.padding = bars;
    tester.view.viewPadding = bars;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester);
    Future<void> show(Widget page) async {
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
    }

    void inside(String key) {
      final r = tester.getRect(find.byKey(Key(key)));
      expect(r.top, greaterThanOrEqualTo(top), reason: key);
      expect(r.bottom, lessThanOrEqualTo(height - bottom), reason: key);
      expect(r.shortestSide, greaterThanOrEqualTo(40), reason: '$key is big enough for a finger');
    }

    await show(const HomeScreen());
    inside('open-handbook');
    await show(IslandScreen(catalogJson: catalogJson));
    inside('open-handbook');
    inside('open-more');
    inside('build-toggle');
    await show(HandbookScreen(
        book: StoryBook(Lore.parse(File('assets/data/friends_lore_v2.json').readAsStringSync()), BuildingCatalog.parse(catalogJson))));
    inside('handbook-toc');
    inside('handbook-next');
    inside('handbook-prev');
    await show(const SettingsScreen());
    await tester.pumpWidget(const SizedBox());
    await w.close(tester);
  });
}
