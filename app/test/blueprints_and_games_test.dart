// Layout blueprints (nothing owned may ever change), the two one-minute games,
// the welcome gift, and the v6 migration that stores them.

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/blueprints.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/minigames.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
BuildingDef first(String category, int w) => catalog.defs.firstWhere((d) => d.category == category && d.w == w);

void main() {
  late TestEnv env;
  late Database db;
  late Clock clock;
  late IslandRepo island;
  late EconomyRepo eco;
  late BlueprintRepo plans;

  setUp(() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    await openAround24(db);
    clock = Clock(DateTime(2026, 12, 22, 10));
    island = IslandRepo(db, catalog, clock: clock.call);
    eco = EconomyRepo(db, catalog, clock: clock.call);
    plans = BlueprintRepo(eco);
    await island.load();
    await eco.arrive();
  });
  tearDown(() async {
    await db.close();
    await env.dispose();
  });

  Future<void> own(String id, int n) =>
      db.execute('INSERT OR REPLACE INTO island_inventory(building_def_id, owned_count, unlocked_at) VALUES(?, ?, 0)', [id, n]);
  Future<void> level(int id, int l) => db.update('island_placements', {'level': l}, where: 'id = ?', whereArgs: [id]);

  /// Everything that must survive any switch: owned counts and every level.
  Future<String> wealth() async {
    final inv = [for (final r in await db.query('island_inventory', orderBy: 'building_def_id')) '${r['building_def_id']}x${r['owned_count']}'];
    final lv = [
      for (final t in ['island_placements', 'stored_levels'])
        for (final r in await db.query(t, where: 'level > ?', whereArgs: [1])) '${r['building_def_id']}:${r['level']}',
    ]..sort();
    return '$inv $lv';
  }

  Future<Set<String>> layout() async => {
    for (final p in (await db.query('island_placements')).map(Placement.fromRow)) '${p.defId}@${p.x},${p.y}${p.flipped ? 'f' : ''}:${p.level}',
  };

  group('blueprints', () {
    final house = first('cloud_homes', 2), garden = first('garden', 2), lamp = first('lighting', 1), path = first('paths', 1);

    test('three layouts can be switched back and forth without losing anything', () async {
      await own(house.id, 2);
      await own(garden.id, 1);
      await own(lamp.id, 6);
      final a = await island.place(house.id, 14, 14);
      await level(a.id, 4);
      final b = await island.place(house.id, 20, 14);
      await level(b.id, 2);
      final g = await island.place(garden.id, 14, 20, flipped: true);
      await level(g.id, 3);
      for (var i = 0; i < 6; i++) {
        await island.place(lamp.id, 24 + i, 24);
      }
      final before = await wealth(), first = await layout();
      expect(await plans.save(1, '  日常　花園  '), 9);

      // a second, quite different island
      await island.store(b.id);
      await island.move(a.id, 30, 30);
      await island.store(g.id);
      expect(await plans.save(2, ''), 7);
      final second = await layout();
      expect(await wealth(), before);

      for (var i = 0; i < 3; i++) {
        final r1 = await plans.apply(1);
        expect((r1.placed, r1.stored, r1.missing), (9, 0, 0));
        expect(await layout(), first, reason: 'levels come back to the same places');
        expect(await wealth(), before);
        final r2 = await plans.apply(2);
        expect((r2.placed, r2.stored, r2.missing), (7, 2, 0));
        expect(await layout(), second);
        expect(await wealth(), before);
      }
      // the way back
      await plans.apply(kUndoSlot);
      expect(await layout(), first);
      await plans.apply(kUndoSlot);
      expect(await layout(), second, reason: 'undo can be undone');
      final all = await plans.all();
      expect((all[1]!.name, all[2]!.name), ('日常 花園', '星空燈節'));
      expect(await wealth(), before);
    });

    test('what stood ready is harvested, never lost', () async {
      await own(garden.id, 1);
      await own(path.id, 1);
      final g = await island.place(garden.id, 20, 20);
      await island.place(path.id, 18, 18);
      await plans.save(1, 'a');
      await island.store(g.id);
      await plans.save(2, 'b');
      await plans.apply(1);
      clock.now = clock.now.add(const Duration(hours: 2, minutes: 5));
      final r = await plans.apply(2);
      expect(r.harvested[Res.dew], greaterThanOrEqualTo(6));
      expect((await eco.load()).stock[Res.dew], r.harvested[Res.dew]);
    });

    test('a hundred random islands: owned buildings and levels never change', () async {
      final rng = Random(5);
      final defs = [house, garden, lamp, path, first('observatory', 2), first('rest', 1)];
      for (final d in defs) {
        await own(d.id, 1 + rng.nextInt(4));
      }
      final want = <int, Set<String>>{};
      String? rich;
      for (var step = 0; step < 100; step++) {
        final now = (await db.query('island_placements')).map(Placement.fromRow).toList();
        switch (rng.nextInt(5)) {
          case 0 || 1:
            try {
              await island.place(defs[rng.nextInt(defs.length)].id, 12 + rng.nextInt(24), 12 + rng.nextInt(24), flipped: rng.nextBool());
            } on IslandError catch (_) {}
          case 2:
            if (now.isNotEmpty) await island.store(now[rng.nextInt(now.length)].id);
          case 3:
            if (now.isNotEmpty) {
              await level(now[rng.nextInt(now.length)].id, 1 + rng.nextInt(5));
              rich = null;
            }
          case 4:
            final slot = 1 + rng.nextInt(3);
            if (rng.nextBool() || !want.containsKey(slot)) {
              if (now.isEmpty) continue;
              await plans.save(slot, 'x');
              want[slot] = {for (final l in await layout()) l.split(':').first};
            } else {
              final before = await wealth();
              final r = await plans.apply(slot);
              expect(await wealth(), before, reason: 'step $step');
              expect(r.missing, 0);
              expect({for (final l in await layout()) l.split(':').first}, want[slot]);
            }
        }
        rich ??= await wealth();
      }
      // no two buildings share a cell
      final grid = IslandGrid(catalog: catalog, unlocked: {...kStartZones});
      for (final p in (await db.query('island_placements')).map(Placement.fromRow)) {
        expect(grid.check(catalog[p.defId]!, p.x, p.y), PlaceProblem.none);
        grid.add(p);
      }
    });

    test('damaged or impossible drawings place what they can and break nothing', () async {
      await own(house.id, 1);
      final h = await island.place(house.id, 20, 20);
      await level(h.id, 3);
      final before = await wealth();
      await db.insert('island_blueprints', {
        'slot': 3, 'name': '怪', 'saved_at': 1, //
        'layout_json': '[["${house.id}",21,21,0,3],["${house.id}",30,30,0,1],["no_such",15,15,0,1],["${lamp.id}",2,2,0,1],["${house.id}"],7]',
      });
      final r = await plans.apply(3);
      expect((r.placed, r.stored, r.missing), (1, 0, 3));
      expect(await layout(), {'${house.id}@21,21:3'});
      expect(await wealth(), before);
      await expectLater(plans.apply(2), throwsA(isA<IslandError>()));
      await expectLater(plans.save(4, 'x'), throwsA(isA<IslandError>()));
      await plans.clear(3);
      expect((await plans.all()).keys, [kUndoSlot]);
      expect(BlueprintRepo.cleanName('一二三四五六七八九十一二三四', 1).length, kBlueprintNameLength);
      expect(BlueprintRepo.cleanName("'; DROP TABLE notes;--", 1), "'; DROP TABL", reason: 'only ever a parameter');
    });
  });

  group('welcome', () {
    test('the gift comes once per island, however often the guide is replayed', () async {
      expect(await eco.welcomeWaiting, isTrue);
      expect(await eco.claimWelcome(), same(welcomeGift));
      expect((await eco.claimWelcome()).isEmpty, isTrue);
      expect(await eco.welcomeWaiting, isFalse);
      expect((await eco.load()).stock[Res.starlight], welcomeGift[Res.starlight]);
    });
  });

  group('mini-games', () {
    test('shooting stars: a full round, catching and constellations', () {
      final g = StargazeRound(Random(3));
      var seen = 0;
      while (!g.over) {
        g.update(1 / 30);
        expect(g.stars.length, lessThanOrEqualTo(StargazeRound.kAtOnce + 1));
        for (final s in g.stars) {
          expect(s.x, inInclusiveRange(-0.05, 1.05));
          expect(s.y, lessThan(g.height), reason: 'never leaves the screen');
          expect(s.glow, inInclusiveRange(0, 1));
        }
        final bright = g.stars.where((s) => s.glow > 0.9).firstOrNull;
        if (bright != null) {
          seen++;
          expect(g.tap(bright.x + 0.05, bright.y - 0.05), isNotNull, reason: 'a near touch is good enough');
        }
      }
      expect(g.time, closeTo(kRoundSeconds, 0.05));
      expect(g.caught, seen);
      expect(g.caught, inInclusiveRange(40, 75));
      expect(g.finished, greaterThanOrEqualTo(4));
      final n = g.caught;
      expect(g.tap(0.5, 0.5), isNull, reason: 'the round is over');
      expect(g.caught, n);
    });

    test('shooting stars: doing nothing or tapping beside them costs nothing', () {
      final g = StargazeRound(Random(9));
      while (!g.over) {
        g.update(0.1);
        g.tap(0.5, 0.02);
      }
      expect((g.caught, g.finished), (0, 0));
      final r = rewardFor(Minigame.stargaze, 0, 0, 0);
      expect(r.bundle[Res.starlight], greaterThan(0), reason: 'just looking at the sky is fine too');
    });

    test('constellations are drawn inside their frame and fully connected', () {
      for (final c in constellations) {
        expect(c.points, hasLength(6));
        for (final (x, y) in c.points) {
          expect([x, y], everyElement(inInclusiveRange(0, 1)), reason: c.name);
        }
        expect({for (final (a, b) in c.lines) ...[a, b]}, hasLength(6), reason: c.name);
      }
    });

    test('greenhouse: flowers grow with water, wait forever and are picked in bloom', () {
      final g = GreenhouseRound(Random(2));
      final f = g.flowers[4];
      final stage = f.stage;
      for (var i = 0; i < 100; i++) {
        g.update(0.2);
      }
      expect(g.flowers[4], same(f));
      expect(f.stage, stage, reason: 'nothing dries out');
      final log = <TouchResult>{};
      while (g.harvested == 0) {
        log.add(g.touch(4, 0.34));
        g.update(0.1);
      }
      expect(log, containsAll([TouchResult.water, TouchResult.bloom]));
      expect(g.flowers[4].stage, Growth.seed);
      expect(g.touch(-1, 1), TouchResult.nothing);
      expect(g.touch(99, 1), TouchResult.nothing);
    });

    test('greenhouse: a lively minute brings a sensible harvest, moonflowers stay rare', () {
      var moons = 0, picked = 0;
      for (var seed = 0; seed < 40; seed++) {
        final g = GreenhouseRound(Random(seed));
        var pot = 0;
        while (!g.over) {
          g.update(1 / 20);
          g.touch(pot, GreenhouseRound.flow / 20);
          if (g.flowers[pot].rest > 0) pot = (pot + 1) % 9;
        }
        expect(g.harvested, inInclusiveRange(12, 40), reason: 'seed $seed');
        moons += g.moons;
        picked += g.harvested;
      }
      expect(moons / picked, inInclusiveRange(0.04, 0.13));
    });

    test('rewards: three generous rounds a day, then smaller ones, never none', () async {
      final seen = <bool>[];
      for (var i = 0; i < 5; i++) {
        final r = await eco.finishMinigame(Minigame.stargaze, 30 + i, 3);
        seen.add(r.reward.big);
        expect(r.reward.bundle[Res.starlight], greaterThan(0));
        expect(r.record, i > 0);
      }
      expect(seen, [true, true, true, false, false]);
      var rec = await eco.minigameRecord(Minigame.stargaze);
      expect((rec.plays, rec.best, rec.today), (5, 34, 5));
      final s = await eco.load();
      expect(s.stock[Res.shard], 6);
      clock.now = clock.now.add(const Duration(days: 1));
      expect((await eco.finishMinigame(Minigame.stargaze, 1, 0)).reward.big, isTrue, reason: 'a new day, no streak needed');
      rec = await eco.minigameRecord(Minigame.stargaze);
      expect((rec.plays, rec.best, rec.today), (6, 34, 1));

      final g = await eco.finishMinigame(Minigame.greenhouse, 21, 5);
      expect((g.reward.bundle[Res.dew], g.reward.petals), (9, 2));
      await expectLater(eco.tradePetals(), throwsA(isA<NotEnough>()));
      await eco.finishMinigame(Minigame.greenhouse, 21, 5);
      await eco.finishMinigame(Minigame.greenhouse, 21, 5);
      final before = (await eco.load()).stock;
      expect(await eco.tradePetals(), same(petalTrade));
      final after = await eco.load();
      expect(after.goods[kPetal], 1);
      expect(after.stock[Res.shard], before[Res.shard] + 2);
      // absurd numbers are capped
      expect(rewardFor(Minigame.stargaze, 99999, 99999, 0).bundle[Res.starlight], lessThanOrEqualTo(110));
    });
  });

  test('v5 -> v6 adds two tables and leaves every row alone; both are part of the backup', () async {
    await db.close();
    await env.dispose();
    env = await TestEnv.create();
    db = await env.open(5);
    await db.insert('notes', {'title': '今天', 'content': '雲很軟', 'created_at': 1, 'updated_at': 1});
    await db.insert('island_placements', {'building_def_id': 'cream_cloud_house', 'grid_x': 20, 'grid_y': 20, 'placed_at': 1, 'level': 4, 'last_collected_at': 5});
    // tables and columns that exist now; later versions may only add some
    final tables = {for (final r in await db.query('sqlite_master', where: 'type = ?', whereArgs: ['table'])) r['name'] as String};
    Future<Map<String, List<Map<String, Object?>>>> snap() async => {
      for (final t in backupTables)
        if (tables.contains(t)) t: await db.query(t),
    };
    final before = await snap();
    await db.close();
    db = await env.open(8);
    expect(await db.getVersion(), 8);
    final after = await snap();
    for (final t in before.keys) {
      expect(after[t], hasLength(before[t]!.length), reason: t);
      for (final (i, row) in before[t]!.indexed) {
        for (final e in row.entries) {
          expect(after[t]![i][e.key], e.value, reason: '$t row $i ${e.key}');
        }
      }
    }
    await db.close();
    db = await env.open(kDbVersion); // the move to the large island: big_island_test.dart
    eco = EconomyRepo(db, catalog, clock: clock.call);
    await BlueprintRepo(eco).save(1, '日常');
    await eco.finishMinigame(Minigame.greenhouse, 5, 0);
    final prefs = await testPrefs();
    final data = await exportData(db, prefs);
    await db.delete('island_blueprints');
    await db.delete('minigame_records');
    await importData(db, prefs, (data as Map).cast<String, dynamic>());
    expect((await BlueprintRepo(eco).all())[1]!.items.single.level, 4);
    expect((await eco.minigameRecord(Minigame.greenhouse)).plays, 1);
  });
}
