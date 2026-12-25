// The building drawer: who is on duty, what it makes, their mood and exactly one
// big button; the rest is under 「看更多」. 360 x 640 dp.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/keepers.dart';
import 'package:lumi/core/economy/live.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/screens/island_panels.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

const bigKeys = ['harvest-one', 'keeper-invite', 'building-play', 'keeper-hello'];

class Rig {
  late TestEnv env;
  late Clock clock;
  late EconomyRepo eco;
  late IslandLife life;
  late Placement placement;

  Future<void> open(WidgetTester tester, {String defId = 'cream_cloud_house'}) => tester.runAsync(() async {
        env = await TestEnv.create();
        clock = Clock(DateTime(2026, 12, 22, 10));
        final db = await env.open(kDbVersion);
        final now = clock.now.millisecondsSinceEpoch;
        final id = await db.insert('island_placements', {
          'building_def_id': defId, 'grid_x': 20, 'grid_y': 20, 'is_flipped': 0, 'placed_at': now, //
          'level': 1, 'last_collected_at': now, 'theme_series': catalog[defId]!.series,
        });
        placement = Placement(id: id, defId: defId, x: 20, y: 20, collectedAt: now);
        eco = EconomyRepo(db, catalog, clock: clock.call);
        life = IslandLife(eco, await testPrefs());
        await life.refresh();
      });

  Future<void> pump(WidgetTester tester, {VoidCallback? onPlay, bool building = false, double text = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 640 * 0.56),
            child: BuildingDrawer(
              life: life,
              placement: placement,
              def: catalog[placement.defId]!,
              onClose: () {},
              onMove: () {},
              onStore: () {},
              onHarvest: () {},
              onUpgrade: () {},
              onAssign: (_, _) async {},
              onPlay: onPlay,
              building: building,
            ),
          ),
        ),
      ),
    ));
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(Key(key)));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await eco.db.close();
      await env.dispose();
    });
  }
}

/// The one big button on show.
void expectBig(WidgetTester tester, String key) {
  for (final k in bigKeys) {
    expect(find.byKey(Key(k)), k == key ? findsOneWidget : findsNothing, reason: k);
  }
  expect(tester.widget<FilledButton>(find.byKey(Key(key))).onPressed, isNotNull);
}

String line(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('keeper-line'))).data!;

void main() {
  testWidgets('something ready: collect, whoever keeps it', (tester) async {
    final r = Rig();
    await r.open(tester);
    await tester.runAsync(() async {
      r.clock.now = r.clock.now.add(const Duration(hours: 5));
      await r.life.refresh();
    });
    await r.pump(tester, onPlay: () {});
    expectBig(tester, 'harvest-one');
    expect(find.textContaining('收下'), findsOneWidget);
    await r.close(tester);
  });

  testWidgets('nobody there: invite a friend, then say hello; the picker rests them', (tester) async {
    final r = Rig();
    await r.open(tester);
    await r.pump(tester);
    expectBig(tester, 'keeper-invite');
    expect(line(tester), '現在沒有夥伴顧店');
    // nothing but the four things at first sight
    for (final k in ['upgrade', 'move-placement', 'store-placement', 'building-flavor', 'keeper-change']) {
      expect(find.byKey(Key(k)), findsNothing, reason: k);
    }

    await r.tap(tester, 'keeper-invite');
    await r.tap(tester, 'keeper-puffy');
    expect(line(tester), startsWith('帕菲在顧店・'));
    expectBig(tester, 'keeper-hello');
    await r.tap(tester, 'keeper-hello');
    expect(line(tester), contains('揮揮手'));

    await r.tap(tester, 'drawer-more');
    expect(find.byKey(const Key('upgrade')), findsOneWidget);
    await r.tap(tester, 'keeper-change');
    await r.tap(tester, 'keeper-rest');
    expect(line(tester), '現在沒有夥伴顧店');
    expectBig(tester, 'keeper-invite');
    await r.close(tester);
  });

  testWidgets('a kept building with a game: play', (tester) async {
    final r = Rig();
    await r.open(tester, defId: 'magic_greenhouse');
    await tester.runAsync(() => assignKeeper(r.eco, 'puffy', r.placement.id));
    var played = 0;
    await r.pump(tester, onPlay: () => played++);
    expectBig(tester, 'building-play');
    expect(find.byKey(const Key('keeper-postcard')), findsNothing);
    await r.tap(tester, 'building-play');
    expect(played, 1);
    await r.close(tester);
  });

  testWidgets('build mode offers move and store right away', (tester) async {
    final r = Rig();
    await r.open(tester);
    await r.pump(tester, building: true);
    expect(find.byKey(const Key('move-placement')), findsOneWidget);
    expect(find.byKey(const Key('store-placement')), findsOneWidget);
    await r.tap(tester, 'drawer-more');
    expect(find.byKey(const Key('move-placement')), findsOneWidget);
    await r.close(tester);
  });

  testWidgets('text x1.3 does not overflow, unfolded or in the picker', (tester) async {
    final r = Rig();
    await r.open(tester, defId: 'nap_pod');
    await r.pump(tester, text: 1.3);
    await r.tap(tester, 'keeper-invite');
    await r.tap(tester, 'keeper-nimo');
    expect(find.byKey(const Key('keeper-postcard')), findsOneWidget);
    await r.tap(tester, 'drawer-more');
    expect(tester.takeException(), isNull);
    await r.close(tester);
  });
}
