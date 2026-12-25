// 雲海釣星星: the rules, what a basket brings home, and the screen.

import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cozy/fishing_repo.dart';
import 'package:lumi/core/cozy/items.dart';
import 'package:lumi/core/cozy/market.dart' show kMarketTheme;
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/live.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/star_fishing.dart';
import 'package:lumi/screens/star_fishing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

final bottles = [
  for (var i = 1; i <= 24; i++) Bottle('bottle_${'$i'.padLeft(2, '0')}', '第 $i 則'),
];

void main() {
  late TestEnv env;
  late Database db;
  late EconomyRepo eco;
  late Clock clock;

  Future<void> open() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    clock = Clock(DateTime(2026, 12, 25, 10));
    eco = EconomyRepo(db, catalog, clock: clock.call);
  }

  Future<void> close() async {
    await db.close();
    await env.dispose();
  }

  Future<int> light() async => (await db.query('progress', where: "key = 'starlight_island'")).firstOrNull?['value'] as int? ?? 0;

  group('rules', () {
    test('a star lights within 2-6 s and waits ten minutes', () {
      for (var seed = 0; seed < 40; seed++) {
        final r = FishingRound(Random(seed));
        expect(r.pull(), isFalse, reason: 'an early touch does nothing');
        r.update(kStarWaitMin - 0.01);
        expect(r.phase, FishingPhase.waiting);
        r.update(kStarWaitMax - kStarWaitMin + 0.02);
        expect(r.phase, FishingPhase.lit);
        r.update(600);
        expect(r.pull(), isTrue);
        expect((r.caught, r.phase), (1, FishingPhase.waiting));
      }
    });

    test('ten stars fill the basket', () {
      final r = FishingRound(Random(1));
      while (!r.full) {
        r.update(kStarWaitMax);
        r.pull();
      }
      expect(r.caught, kBasketSize);
      r.update(100);
      expect(r.pull(), isFalse);
      expect(r.caught, kBasketSize);
    });

    test('three generous baskets a day, then smaller ones', () {
      expect(rewardFor(Minigame.starfishing, 7, 0, 0).bundle[Res.starlight], 15);
      expect(rewardFor(Minigame.starfishing, 10, 0, 2).bundle[Res.starlight], 18);
      expect(rewardFor(Minigame.starfishing, 10, 0, 3).bundle[Res.starlight], 5);
    });

    test('gift marks', () {
      expect(starGiftsPassed(0, 19), 0);
      expect(starGiftsPassed(19, 20), 1);
      expect(starGiftsPassed(20, 30), 0);
      expect(starGiftsPassed(0, 200), 4);
    });
  });

  group('basket', () {
    setUp(open);
    tearDown(close);

    test('24 full baskets give 24 different bottles; the 25th is fine', () async {
      final got = <String>[];
      for (var i = 0; i < 24; i++) {
        got.add((await finishFishing(eco, kBasketSize, bottles)).bottle!.id);
      }
      expect(got, [for (final b in bottles) b.id]);
      expect((await finishFishing(eco, kBasketSize, bottles)).bottle, isNull);
      expect(await foundBottles(db), got.toSet());
      expect((await eco.minigameRecord(Minigame.starfishing)).plays, 25);
    });

    test('a part basket is paid by its stars and brings no bottle', () async {
      final b = await finishFishing(eco, 4, bottles);
      expect((b.bundle[Res.starlight], b.bottle), (12, null));
      expect(await light(), 12);
      clock.now = clock.now.add(const Duration(days: 1));
      expect((await eco.minigameRecord(Minigame.starfishing)).today, 0);
    });

    test('ornaments at 20, 60, 120 and 200 stars, in market order', () async {
      final all = [for (final i in cozyItems) if (i.kind == CozyKind.trinket) i.id];
      // one of them was already bought
      await db.insert('cozy_trinkets', {'item_id': all.first, 'theme': kMarketTheme, 'obtained_at': 1});
      final at = <int, String>{};
      for (var i = 1; i <= 20; i++) {
        final b = await finishFishing(eco, kBasketSize, bottles);
        for (final t in b.trinkets) {
          at[i * kBasketSize] = t.id;
        }
        expect(b.extraLight, 0);
      }
      expect(at, {20: all[1], 60: all[2], 120: all[3], 200: all[4]});
    });

    test('with every ornament at home, starlight instead', () async {
      for (final i in cozyItems.where((i) => i.kind == CozyKind.trinket)) {
        await db.insert('cozy_trinkets', {'item_id': i.id, 'theme': kMarketTheme, 'obtained_at': 1});
      }
      await finishFishing(eco, kBasketSize, bottles);
      final b = await finishFishing(eco, kBasketSize, bottles);
      expect(b.extraLight, kStarGiftLight);
      expect(b.trinkets, isEmpty);
      expect(b.bundle[Res.starlight], 18 + kStarGiftLight);
    });

    test('a failure part way books nothing', () async {
      await db.execute("CREATE TRIGGER no_bottle BEFORE INSERT ON cozy_unlocks BEGIN SELECT RAISE(ABORT, 'x'); END");
      await expectLater(finishFishing(eco, kBasketSize, bottles), throwsA(isA<DatabaseException>()));
      expect(await light(), 0);
      expect((await eco.minigameRecord(Minigame.starfishing)).plays, 0);
      expect(await db.query('economy_state', where: 'key = ?', whereArgs: [kStarsCaughtKey]), isEmpty);
    });

    test('the bundled bottles: 24 different notes', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final all = await loadBottles();
      expect({for (final b in all) b.id}, hasLength(24));
      expect({for (final b in all) b.text}, hasLength(24));
    });
  });

  group('screen', () {
    late IslandLife life;

    Future<void> pump(WidgetTester tester, {bool still = false, double text = 1.3}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await open();
        life = IslandLife(eco, await testPrefs());
        await life.refresh();
      });
      addTearDown(() => tester.runAsync(close));
      await tester.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text), disableAnimations: still), child: child!),
        home: StarFishingScreen(life: life, rng: Random(5), bottles: bottles),
      ));
      await settle(tester);
    }

    Future<int> plays(WidgetTester tester) async =>
        (await tester.runAsync(() => eco.minigameRecord(Minigame.starfishing)))!.plays;

    StarFishingState state(WidgetTester tester) => tester.state(find.byType(StarFishingScreen));

    Future<void> catchOne(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 6100));
      await tester.tapAt(const Offset(180, 300));
      await tester.pump();
    }

    testWidgets('a lit star waits ten minutes and the frames stop', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('fishing-start')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 6100));
      expect(state(tester).round.phase, FishingPhase.lit);
      await tester.pump(const Duration(minutes: 10));
      expect(state(tester).moving, isFalse);
      await tester.tapAt(const Offset(180, 300));
      await tester.pump();
      expect(state(tester).round.caught, 1);
      expect(state(tester).moving, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a full basket settles by itself and shows the bottle', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('fishing-start')));
      await tester.pump();
      for (var i = 0; i < kBasketSize; i++) {
        await catchOne(tester);
      }
      await settle(tester);
      expect(await plays(tester), 1);
      expect(find.text('第 1 則'), findsOneWidget);
      expect(state(tester).moving, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('leaving part way settles once', (tester) async {
      await pump(tester, still: true);
      await tester.tap(find.byKey(const Key('fishing-start')));
      await tester.pump();
      await catchOne(tester);
      await tester.tap(find.byKey(const Key('fishing-leave')));
      await tester.runAsync(() => state(tester).finish());
      await settle(tester);
      expect(await plays(tester), 1);
      expect(find.byKey(const Key('fishing-reward')), findsOneWidget);
    });

    testWidgets('going to the background settles once and stops the frames', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('fishing-start')));
      await tester.pump();
      await catchOne(tester);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      expect(state(tester).moving, isFalse);
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await settle(tester);
      expect(await plays(tester), 1);
      expect(state(tester).moving, isFalse);
    });

    testWidgets('leaving with an empty basket books nothing', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('fishing-start')));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(state(tester).moving, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(state(tester).moving, isTrue);
      await tester.tap(find.byKey(const Key('fishing-leave')));
      await settle(tester);
      expect(await plays(tester), 0);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 300));
  }
}
