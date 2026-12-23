// Friends that let something fall every five to eight minutes, and workshop
// goods that turn into starlight directly.

import 'dart:io';
import 'dart:math';

import 'package:flame/extensions.dart' show Vector2;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/drops.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/screens/workshop.dart';
import 'package:lumi/widgets/comfort.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'management_screens.dart';
import 'support.dart';

const minute = 60000;

void main() {
  group('rules', () {
    test('five to eight minutes, spread over the whole range', () {
      final rng = Random(1);
      final d = [for (var i = 0; i < 4000; i++) nextDropDelayMs(rng) / minute];
      expect(d.reduce(min), inInclusiveRange(5, 5.05));
      expect(d.reduce(max), inInclusiveRange(7.95, 8));
      expect(d.reduce((a, b) => a + b) / d.length, closeTo(6.5, 0.05));
    });

    test('Yulian and Noah: always 3-8 starlight', () {
      for (final id in ['yulian', 'noah']) {
        final rng = Random(2);
        final seen = {for (var i = 0; i < 500; i++) rollDrop(id, rng)};
        expect(seen.map((d) => d.res).toSet(), {Res.starlight});
        expect(seen.map((d) => d.amount).toSet(), {3, 4, 5, 6, 7, 8});
      }
    });

    test('the other eight: mostly their own material, sometimes a little starlight', () {
      expect(dropFavourite.keys.toSet(), friendSpecs.keys.toSet());
      for (final id in friendSpecs.keys.where((k) => dropFavourite[k] != Res.starlight)) {
        final rng = Random(3);
        final n = <Res, int>{};
        for (var i = 0; i < 4000; i++) {
          final d = rollDrop(id, rng);
          n.update(d.res, (v) => v + 1, ifAbsent: () => 1);
          expect(d.amount, d.res == Res.starlight ? inInclusiveRange(2, 4) : (d.res == Res.shard ? 1 : inInclusiveRange(1, 3)));
        }
        expect(n.keys, containsAll(Res.values), reason: id);
        expect(n[dropFavourite[id]]! / 4000, closeTo(0.62, 0.03), reason: id);
        expect(n[Res.starlight]! / 4000, closeTo(0.14, 0.02), reason: id);
      }
      expect(dropFavourite['puffy'], Res.dew);
      expect(dropFavourite['nimo'], Res.cloud);
      expect(dropFavourite['milulu'], Res.shard);
    });

    test('planning: not before its time, never more than three, sane after a long sleep', () {
      final rng = Random(4);
      const now = 100000 * minute;
      final first = planDrops(due: 0, now: now, lying: 0, room: 30, rng: rng);
      expect(first.fall, 0);
      expect((first.nextAt - now) / minute, inInclusiveRange(5, 8));
      expect(planDrops(due: now + 5, now: now, lying: 0, room: 30, rng: rng).fall, 0);
      final one = planDrops(due: now - 1, now: now, lying: 0, room: 30, rng: rng);
      expect(one.fall, 1);
      expect(one.nextAt, greaterThan(now));
      final week = planDrops(due: now - 7 * 24 * 60 * minute, now: now, lying: 0, room: 30, rng: rng);
      expect(week.fall, 3);
      expect((week.nextAt - now) / minute, inInclusiveRange(5, 8), reason: 'the backlog is gone, not waiting');
      expect(planDrops(due: now - 60 * minute, now: now, lying: 2, room: 30, rng: rng).fall, 1);
      expect(planDrops(due: now - 60 * minute, now: now, lying: 3, room: 30, rng: rng).fall, 0);
      expect(planDrops(due: now - 60 * minute, now: now, lying: 0, room: 1, rng: rng).fall, 1);
      // the phone's clock was set back by a day
      final back = planDrops(due: now + 24 * 60 * minute, now: now, lying: 0, room: 30, rng: rng);
      expect((back.nextAt - now) / minute, inInclusiveRange(5, 8));
    });
  });

  group('on the island', () {
    late TestEnv env;
    late Database db;
    late Clock clock;
    late EconomyRepo eco;

    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
      await openAround24(db);
      clock = Clock(DateTime(2026, 12, 22, 10));
      await IslandRepo(db, catalog, clock: clock.call).load();
      eco = EconomyRepo(db, catalog, clock: clock.call);
      await eco.arrive();
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });
    void later(int ms) => clock.now = clock.now.add(Duration(milliseconds: ms));
    Future<List<FoundItem>> drops() async => (await eco.load()).finds.where((f) => f.friend != null).toList();

    test('falls beside the friend, on free grass, one cell each', () async {
      final at = {for (final (i, id) in friendSpecs.keys.indexed) id: Point(16 + 2 * (i % 5), 18 + 5 * (i ~/ 5))};
      expect(await eco.friendDrops(at: at), 0, reason: 'only plans the first ones');
      later(8 * minute);
      expect(await eco.friendDrops(at: at), greaterThanOrEqualTo(10));
      final d = await drops();
      expect(d.map((f) => f.friend).toSet(), friendSpecs.keys.toSet());
      for (final f in d) {
        final home = at[f.friend]!;
        expect(max((f.x - home.x).abs(), (f.y - home.y).abs()), inInclusiveRange(1, 3), reason: f.friend);
      }
      expect({for (final f in d) (f.x, f.y)}, hasLength(d.length));
    });

    test('three per friend, thirty in all, also after a week away; then it goes on', () async {
      await eco.friendDrops();
      later(7 * 24 * 60 * minute);
      expect(await eco.friendDrops(), 30);
      for (var i = 0; i < 20; i++) {
        later(8 * minute);
        expect(await eco.friendDrops(), 0, reason: 'full: friends simply wait');
      }
      final d = await drops();
      expect(d, hasLength(30));
      for (final id in friendSpecs.keys) {
        expect(d.where((f) => f.friend == id), hasLength(3));
      }
      final noah = d.firstWhere((f) => f.friend == 'noah');
      final before = (await eco.load()).stock[Res.starlight];
      final b = await eco.pickUpDrop(noah.id);
      expect(b[Res.starlight], inInclusiveRange(3, 8));
      expect((await eco.load()).stock[Res.starlight], before + b[Res.starlight]);
      expect((await eco.pickUpDrop(noah.id)).isEmpty, isTrue, reason: 'a double tap pays once');
      later(8 * minute);
      expect(await eco.friendDrops(), 1);
    });

    test('an hour of watching: about nine per friend, collected as they fall', () async {
      await eco.friendDrops();
      final n = <String, int>{};
      for (var i = 0; i < 120; i++) {
        later(30000);
        await eco.friendDrops();
        for (final f in await drops()) {
          n.update(f.friend!, (v) => v + 1, ifAbsent: () => 1);
          await eco.pickUpDrop(f.id);
        }
      }
      for (final id in friendSpecs.keys) {
        expect(n[id], inInclusiveRange(7, 12), reason: id);
      }
    });

    test('v6 -> v7 adds one table; drops are part of the backup', () async {
      expect(backupTables, contains('friend_drops'));
      final e = await TestEnv.create();
      var old = await e.open(6);
      await old.insert('notes', {'title': '今天', 'content': '雲很軟', 'created_at': 1, 'updated_at': 1});
      final before = await old.query('notes');
      await old.close();
      old = await e.open(kDbVersion);
      expect(await old.query('notes'), before);
      await old.insert('friend_drops', {'creature_id': 'noah', 'res': 'starlight', 'amount': 5, 'grid_x': 20, 'grid_y': 20, 'dropped_at': 1});
      final prefs = await testPrefs();
      final data = (await exportData(old, prefs) as Map).cast<String, dynamic>();
      await old.delete('friend_drops');
      await importData(old, prefs, data);
      expect(await old.query('friend_drops'), hasLength(1));
      await old.close();
      await e.dispose();
    });

    test('direct exchange: pays the listed price, all or nothing', () async {
      await db.insert('goods', {'recipe_id': 'cloud_candy', 'amount': 3});
      await db.insert('goods', {'recipe_id': 'glass_lantern', 'amount': 1});
      await db.insert('goods', {'recipe_id': kPetal, 'amount': 9});
      final before = await eco.load();
      expect(await eco.exchange({'cloud_candy': 2, 'glass_lantern': 1}), 2 * 25 + 350);
      final after = await eco.load();
      expect(after.stock[Res.starlight], before.stock[Res.starlight] + 400);
      expect((after.goods['cloud_candy'], after.goods['glass_lantern'], after.goods[kPetal]), (1, 0, 9));
      expect(after.xp, greaterThan(before.xp));
      await expectLater(eco.exchange({'cloud_candy': 1, 'glass_lantern': 1}), throwsA(isA<NotEnough>()));
      expect((await eco.load()).goods['cloud_candy'], 1, reason: 'rolled back');
      expect(await eco.exchange({kPetal: 3, 'no_such': 2, 'cloud_candy': 0}), 0);
    });
  });

  test('prices: 25 to 350, rising, advanced ones worth more; orders always pay more', () {
    expect(recipes, hasLength(10));
    expect(recipes.where((r) => r.advanced).map((r) => r.nameZh), ['極光果凍', '星圖餅乾', '夢境枕', '彩虹蜜露', '琉璃小夜燈']);
    expect(recipes.where((r) => r.advanced).map((r) => r.level), [6, 10, 14, 18, 23]);
    expect((recipes.first.price, recipes.last.price), (25, 350));
    for (var i = 1; i < recipes.length; i++) {
      expect(recipes[i].price, greaterThan(recipes[i - 1].price));
    }
    final rng = Random(9);
    for (var i = 0; i < 2000; i++) {
      final o = draftOrder(rng, 1 + i % 30, kind: i.isEven ? OrderKind.normal : OrderKind.urgent);
      final f = o.starlight / directValue(o.wants);
      expect(f, i.isEven ? inInclusiveRange(kOrderFactorMin, kOrderFactorMax + 0.05) : inInclusiveRange(2.1, 3.65));
    }
  });

  test('ten rendered pictures, 256 px with transparency, packed into the app', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/items/'));
    for (final r in recipes) {
      final b = File(r.picture).readAsBytesSync();
      expect(String.fromCharCodes(b.sublist(8, 12)), 'WEBP', reason: r.id);
      expect(String.fromCharCodes(b.sublist(12, 16)), 'VP8X', reason: '${r.id} has alpha');
      expect(b[20] & 0x10, 0x10, reason: '${r.id} has alpha');
      int size(int i) => 1 + b[i] + (b[i + 1] << 8) + (b[i + 2] << 16);
      expect((size(24), size(27)), (256, 256), reason: r.id);
      expect(b.length, greaterThan(6000), reason: '${r.id} is a real picture');
    }
  });

  for (final text in [1.0, 1.5]) {
    testWidgets('workshop: exchange one, exchange all but keep what orders need (text x$text)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final w = World();
      await w.open(tester, xp: xpForLevel(24));
      await tester.runAsync(() async {
        final db = Services.store.db;
        await db.delete('academy_orders');
        await db.insert('academy_orders', {'kind': 'normal', 'customer': 'doris', 'wants_json': '{"moon_tea":2}', 'starlight': 180, 'xp': 9, 'created_at': 1});
        await db.insert('goods', {'recipe_id': 'moon_tea', 'amount': 3});
        await db.insert('goods', {'recipe_id': 'glass_lantern', 'amount': 2});
        await w.life.refresh();
      });
      await tester.pumpWidget(MaterialApp(builder: (_, c) => Comfort(child: c!), home: WorkshopScreen(life: w.life)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(w.life.spare, {'moon_tea': 1, 'glass_lantern': 2});
      Finder k(String s) => find.byKey(Key(s));
      Future<void> until(bool Function() ok) async {
        for (var i = 0; i < 100 && !ok(); i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(ok(), isTrue);
      }

      final page = find.byType(Scrollable).first;
      final before = w.life.snap.stock[Res.starlight];
      await tester.scrollUntilVisible(k('sell-glass_lantern'), 160, scrollable: page);
      await tester.ensureVisible(k('sell-glass_lantern'));
      await tester.pump();
      await tester.tap(k('sell-glass_lantern'));
      await until(() => w.life.snap.goods['glass_lantern'] == 1);
      expect(w.life.snap.stock[Res.starlight], before + 350);
      await tester.pump(const Duration(seconds: 3));

      await tester.scrollUntilVisible(k('sell-all'), 160, scrollable: page);
      await tester.ensureVisible(k('sell-all'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(k('sell-all'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('幫你留著'), findsOneWidget);
      await tester.tap(k('sell-all-yes'));
      await until(() => w.life.snap.goods['glass_lantern'] == 0);
      expect(w.life.snap.goods['moon_tea'], 2, reason: 'the order still gets its tea');
      expect(w.life.snap.stock[Res.starlight], before + 350 + 350 + 60);
      await tester.pump(const Duration(seconds: 3));
      await w.close(tester);
    });
  }

  testWidgets('a friend keeps its drops: one little light, nothing on the ground', (tester) async {
    final w = World();
    await w.open(tester);
    final snap = (await tester.runAsync(() => IslandRepo(Services.store.db, catalog, clock: w.clock.call).load()))!;
    final g = IslandGame(catalog: catalog, snapshot: snap, onPersistCamera: (_, _, _) {}, onCreatureMoved: (_, _, _) {}, onInteract: (_, _) async => false);
    g.onGameResize(Vector2(360, 760));
    final who = g.actors.first.id;
    g.showFinds([FoundItem(1, Res.dew, 2, 22, 22, false, who), FoundItem(2, Res.dew, 1, 23, 22, false, who), const FoundItem(3, Res.cloud, 1, 24, 22, false)]);
    expect(g.paintedForTest.whereType<FoundItem>(), isEmpty);
    expect(g.keptBy(who), 2);
    for (final z in [kMinZoom, 1.0, kMaxZoom]) {
      g.zoom = z;
      expect(g.keepBubbles.single.count, 2);
      final at = g.keepBubbles.single.at;
      for (final off in const [Offset(21, 0), Offset(-21, 0), Offset(0, 21), Offset(0, -21)]) {
        expect(g.keeperAt(at + off)?.id, who, reason: '44 dp at zoom $z');
      }
    }
    for (final hide in <void Function(bool)>[(v) => g.photoMode = v, (v) => g.buildMode = v, (v) => g.sightseeing = v]) {
      hide(true);
      expect(g.keepBubbles, isEmpty);
      hide(false);
    }
    await w.close(tester);
  });

  test('the basket takes every find and every kept drop, once, with nothing lost', () async {
    final env = await TestEnv.create();
    final db = await env.open(kDbVersion);
    await openAround24(db);
    final clock = Clock(DateTime(2026, 12, 22, 10));
    await IslandRepo(db, catalog, clock: clock.call).load();
    final eco = EconomyRepo(db, catalog, clock: clock.call);
    await eco.arrive();
    await eco.friendDrops();
    clock.now = clock.now.add(const Duration(days: 7));
    await eco.arrive();
    expect(await eco.friendDrops(), kDropsTotal, reason: 'the offline catch-up is what it was');
    var s = await eco.load();
    Bundle worth(Iterable<FoundItem> all) => all.fold(Bundle.empty, (sum, f) => sum + Bundle({f.res: f.amount}));
    final before = s.stock, mine = s.finds.where((f) => f.friend == 'noah').toList();
    expect(mine, hasLength(kDropsPerFriend));

    final fromNoah = await eco.pickUpFrom('noah');
    expect(fromNoah[Res.starlight], worth(mine)[Res.starlight]);
    expect((await eco.pickUpFrom('noah')).isEmpty, isTrue, reason: 'a double tap pays once');

    s = await eco.load();
    final rest = worth(s.finds);
    final got = await eco.emptyBasket();
    s = await eco.load();
    expect(s.finds, isEmpty);
    for (final r in Res.values) {
      expect(got[r], rest[r]);
      expect(s.stock[r], before[r] + fromNoah[r] + got[r]);
    }
    expect((await eco.emptyBasket()).isEmpty, isTrue);
    await db.close();
    await env.dispose();
  });
}
