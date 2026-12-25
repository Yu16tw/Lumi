// The wall of friend cards: every friend is in exactly one tab at every hour,
// the tabs sort them, and the ten pictures are decoded small.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/friend_duty.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/friend_story.dart';
import 'package:lumi/screens/friend_wall.dart';
import 'package:lumi/widgets/study.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

void main() {
  test('24 hours, ten friends: each is in exactly one tab, with a gentle mood', () {
    expect(friendSpecs, hasLength(10));
    for (var hour = 0; hour < 24; hour++) {
      for (final id in friendSpecs.keys) {
        expect(dutyOf(id, hour: hour, onDuty: true), FriendDuty.stationed);
        expect(dutyOf(id, hour: hour, onDuty: false), napsAt(id, hour) ? FriendDuty.resting : FriendDuty.walking);
        // at its favourite place it is happy, or just sleepy deep in the night
        expect(moodOf(id, hour: hour, onDuty: true, likesBuilding: true), isIn([FriendMood.happy, if (hour >= 22 || hour < 6) FriendMood.sleepy]));
        expect(moodOf(id, hour: hour, onDuty: false) == FriendMood.sleepy, napsAt(id, hour));
      }
    }
    expect(napsAt('nimo', 10), isTrue);
    expect(napsAt('lumia', 10), isFalse);
  });

  late TestEnv env;

  /// Ten in the morning: nimo naps, and so may others; nobody is on duty yet.
  Future<void> open(WidgetTester tester, {Size size = const Size(360, 760), double text = 1, Future<void> Function()? arrange}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      env = await TestEnv.create();
      final store = makeStore(await env.open(kDbVersion), await testPrefs(), FakeBackend(), Clock(DateTime(2026, 12, 25, 10)));
      await store.load();
      Services.store = store;
      await StoryBook.load();
      await arrange?.call();
    });
    await tester.pumpWidget(MaterialApp(
      theme: studyTheme(),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
      home: const Scaffold(body: FriendWall()),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Services.store.db.close();
      await env.dispose();
    });
  }

  /// Walks the whole list, one card at a time, and says who is in it.
  Future<Set<String>> listed(WidgetTester tester) async {
    final found = <String>{};
    final list = find.byKey(const Key('friend-list'));
    if (list.evaluate().isEmpty) return found;
    final scroll = tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)));
    scroll.position.jumpTo(0);
    await tester.pump();
    while (true) {
      found.addAll([for (final id in friendSpecs.keys) if (find.byKey(Key('friend-$id')).evaluate().isNotEmpty) id]);
      if (scroll.position.pixels >= scroll.position.maxScrollExtent) return found;
      scroll.position.jumpTo((scroll.position.pixels + 200).clamp(0, scroll.position.maxScrollExtent));
      await tester.pump();
    }
  }

  Future<void> tab(WidgetTester tester, String name) async {
    await tester.tap(find.byKey(Key('wall-tab-$name')));
    await tester.pump(const Duration(milliseconds: 200));
  }

  String plate(WidgetTester tester, String id) =>
      tester.widget<Text>(find.descendant(of: find.byKey(Key('duty-$id')), matching: find.byType(Text))).data!;

  testWidgets('four tabs sort the friends; an empty one says something kind', (tester) async {
    await open(tester);
    final all = friendSpecs.keys.toSet();
    final resting = {for (final id in all) if (napsAt(id, 10)) id};
    expect(await listed(tester), all);
    await tab(tester, 'stationed');
    expect(await listed(tester), isEmpty);
    expect(find.text('大家都出門走走了'), findsOneWidget);
    await tab(tester, 'resting');
    expect(await listed(tester), resting);
    await tab(tester, 'walking');
    expect(await listed(tester), all.difference(resting));
    await tab(tester, 'all');
    expect(await listed(tester), all);
    await close(tester);
  });

  testWidgets('a shop or a post puts a friend on duty; a shop that is gone does not', (tester) async {
    final def = catalog['cream_cloud_house']!;
    await open(tester, arrange: () async {
      final db = Services.store.db;
      final id = await db.insert('island_placements', {'building_def_id': def.id, 'grid_x': 20, 'grid_y': 20, 'placed_at': 0});
      await db.insert('shop_keepers', {'creature_id': 'nimo', 'placement_id': id, 'building_def_id': def.id, 'since': 0});
      await db.insert('shop_keepers', {'creature_id': 'noah', 'placement_id': id + 99, 'building_def_id': def.id, 'since': 0});
      await db.insert('stations', {'creature_id': 'puffy', 'since': 0});
    });
    await tab(tester, 'stationed');
    expect(await listed(tester), {'nimo', 'puffy'});
    await tab(tester, 'all');
    expect(plate(tester, 'puffy'), '駐守中');
    await tester.scrollUntilVisible(find.byKey(const Key('duty-nimo')), 200,
        scrollable: find.descendant(of: find.byKey(const Key('friend-list')), matching: find.byType(Scrollable)));
    expect(plate(tester, 'nimo'), '顧${def.nameZh}中');
    await close(tester);
  });

  testWidgets('ten pictures are decoded in under 6 MB', (tester) async {
    await open(tester, size: const Size(430, 3000));
    final pictures = [
      for (final i in tester.widgetList<Image>(find.byType(Image)))
        if (i.image case final ResizeImage r)
          if ((r.imageProvider as AssetImage).assetName.endsWith('card.webp')) r.width!,
    ];
    expect(pictures, hasLength(10));
    expect(pictures.fold<int>(0, (sum, w) => sum + w * w * 4), lessThan(6 * 1024 * 1024));
    await close(tester);
  });

  testWidgets('two columns, or one on a narrow phone or with large text; nothing overflows', (tester) async {
    for (final (size, text, columns) in [
      (const Size(360, 640), 1.0, 2),
      (const Size(360, 640), 1.3, 1),
      (const Size(320, 640), 1.0, 1),
    ]) {
      await open(tester, size: size, text: text);
      final a = tester.getTopLeft(find.byKey(const Key('friend-lumia')));
      final second = friendSpecs.keys.elementAt(1);
      await tester.scrollUntilVisible(find.byKey(Key('friend-$second')), 100,
          scrollable: find.descendant(of: find.byKey(const Key('friend-list')), matching: find.byType(Scrollable)));
      final b = tester.getTopLeft(find.byKey(Key('friend-$second')));
      expect(b.dx > a.dx, columns == 2, reason: '$size at $text');
      expect((await listed(tester)).length, 10);
      expect(tester.takeException(), isNull);
      await close(tester);
    }
  });
}
