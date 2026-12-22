// 雲海空島 rules: 48x48 grid in 4x4 zones, adjacency unlocks with starlight,
// lossless build mode, creatures pushed aside, 100-building catalog.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/data.dart';
import 'package:lumi/core/island.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalogJson = File('assets/world/buildings_catalog.json').readAsStringSync();
final catalog = BuildingCatalog.parse(catalogJson);

const start = {'zone_1_1', 'zone_1_2', 'zone_2_1', 'zone_2_2'};

void main() {
  group('zones', () {
    test('4 start, 8 outer ring, 4 secret corners with the spec prices', () {
      final tiers = {for (final z in allZones()) z: zoneTier(z)};
      expect(tiers.length, 16);
      expect(tiers.entries.where((e) => e.value == ZoneTier.start).map((e) => e.key).toSet(), start);
      final outer = tiers.entries.where((e) => e.value == ZoneTier.outer).map((e) => e.key).toList();
      final corner = tiers.entries.where((e) => e.value == ZoneTier.corner).map((e) => e.key).toSet();
      expect(outer, hasLength(8));
      expect(corner, {'zone_0_0', 'zone_0_3', 'zone_3_0', 'zone_3_3'});
      for (final z in outer) {
        expect(zoneCosts[z], inInclusiveRange(300, 650), reason: z);
      }
      for (final z in corner) {
        expect(zoneCosts[z], inInclusiveRange(1000, 1600), reason: z);
      }
      expect(zoneNames['zone_0_0'], '晨霧林間');
      expect(zoneNames['zone_0_3'], '晨露秘境');
      expect(zoneNames['zone_3_0'], '星願高台');
      expect(zoneNames['zone_3_3'], '極光花園');
      expect(zoneOfCell(0, 0), 'zone_0_0');
      expect(zoneOfCell(47, 47), 'zone_3_3');
      expect(zoneOfCell(12, 35), 'zone_1_2');
    });

    test('a zone unlocks only next to an unlocked one', () {
      expect(canUnlockZone('zone_0_1', start), isTrue);
      expect(canUnlockZone('zone_0_0', start), isFalse, reason: 'corners touch only outer zones');
      expect(canUnlockZone('zone_0_0', {...start, 'zone_0_1'}), isTrue);
      expect(canUnlockZone('zone_1_1', start), isFalse, reason: 'already open');
    });
  });

  group('catalog', () {
    test('exactly 100 unique buildings, 10 per category, render specs', () {
      final m = jsonDecode(catalogJson) as Map<String, dynamic>;
      final list = (m['buildings'] as List).cast<Map<String, dynamic>>();
      expect(list, hasLength(100));
      expect(list.map((b) => b['id']).toSet(), hasLength(100));
      final perCat = <String, int>{};
      for (final b in list) {
        perCat[b['category'] as String] = (perCat[b['category']] ?? 0) + 1;
      }
      expect(perCat.length, 10);
      expect(perCat.values.every((n) => n == 10), isTrue, reason: '$perCat');
      for (final d in catalog.defs) {
        expect(d.frames, inInclusiveRange(12, 16), reason: d.id);
        expect(d.res, {1: 512, 2: 768, 3: 1024}[d.w], reason: d.id);
        expect(d.w, d.h);
        expect(d.framePath(0), 'assets/world/buildings/${d.id}/base_00.webp');
        if (d.hasEmissive) expect(d.emitPath(d.frames - 1), endsWith('emit_${d.frames - 1}.webp'));
      }
      expect(catalog['starry_fountain']!.w, 2);
      expect(catalog['cream_cloud_house']!.frames, 12);
      expect(catalog['magic_greenhouse']!.w, 3);
    });

    test('every outer and corner zone grants an existing building', () {
      expect(catalog.zoneGrants.keys.toSet(), zoneCosts.keys.toSet());
      for (final e in catalog.zoneGrants.entries) {
        final d = catalog[e.value];
        expect(d, isNotNull, reason: e.value);
        expect(d!.unlockZone, e.key);
        expect(d.isZoneReward, isTrue);
      }
      for (final g in kIslandWelcomeGifts) {
        expect(catalog[g]!.isZoneReward, isFalse);
      }
    });
  });

  group('grid', () {
    final house = catalog['cream_cloud_house']!; // 2x2
    final path = catalog['stepping_stones']!; // 1x1 walkable
    IslandGrid grid([List<Placement> p = const []]) => IslandGrid(catalog: catalog, unlocked: start, placements: p);
    Placement at(int id, BuildingDef d, int x, int y) => Placement(id: id, defId: d.id, x: x, y: y, placedAt: 0);

    test('cloud, out of bounds and overlap are refused', () {
      final g = grid([at(1, house, 20, 20)]);
      expect(g.check(house, 12, 12), PlaceProblem.none);
      expect(g.check(house, 11, 12), PlaceProblem.cloud, reason: 'x=11 is in a locked zone');
      expect(g.check(house, 34, 34), PlaceProblem.none, reason: 'cells 34-35 are the last open ones');
      expect(g.check(house, 35, 34), PlaceProblem.cloud);
      expect(g.check(house, 47, 47), PlaceProblem.outOfBounds);
      expect(g.check(house, -1, 20), PlaceProblem.outOfBounds);
      expect(g.check(house, 21, 21), PlaceProblem.overlap);
      expect(g.check(house, 21, 21, ignoreId: 1), PlaceProblem.none, reason: 'moving onto itself');
      expect(g.occupantAt(21, 21), 1);
      expect(g.occupantAt(22, 22), isNull);
      for (final p in PlaceProblem.values.where((p) => p != PlaceProblem.none)) {
        expect(placeProblemText[p], isNotEmpty);
      }
    });

    test('a building dropped on a creature: it hops to the nearest free cell', () {
      final g = grid([at(1, house, 20, 20)]);
      expect(g.standable(20, 20), isFalse);
      final c = g.nearestFree(20, 20)!;
      expect(g.standable(c.x, c.y), isTrue);
      expect((c.x - 20).abs() <= 2 && (c.y - 20).abs() <= 2, isTrue);
      final c2 = g.nearestFree(20, 20, reserved: {IslandGrid.cellIndex(c.x, c.y)})!;
      expect(c2, isNot(c));
      // walkable buildings (paths) do not push anyone away
      final g2 = grid([at(2, path, 30, 30)]);
      expect(g2.standable(30, 30), isTrue);
      expect(g2.standable(5, 5), isFalse, reason: 'cloud');
    });

    test('walking routes around buildings and never over cloud', () {
      final wall = [for (var i = 0; i < 6; i++) at(i + 1, house, 18, 13 + 2 * i)]; // x 18-19, y 13-24
      final g = grid(wall);
      final route = g.path(const Point(16, 18), const Point(22, 18));
      expect(route, isNotEmpty);
      expect(route.last, const Point(22, 18));
      for (final c in route) {
        expect(g.standable(c.x, c.y), isTrue, reason: '$c');
      }
      expect(g.path(const Point(16, 18), const Point(5, 5)), isEmpty, reason: 'target in the cloud');
    });

    test('2,304 cells but placements stay sparse', () {
      final g = grid([at(1, house, 20, 20), at(2, path, 30, 30)]);
      expect(kGrid * kGrid, 2304);
      expect(g.placements, hasLength(2));
      g.remove(1);
      expect(g.occupantAt(20, 20), isNull);
      expect(g.placedCount(path.id), 1);
    });
  });

  group('IslandRepo', () {
    late TestEnv env;
    late Database db;
    late IslandRepo repo;
    late Clock clock;
    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
      clock = Clock(DateTime(2026, 12, 21, 10));
      repo = IslandRepo(db, catalog, clock: clock.call);
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });

    Future<void> earn(int n) =>
        db.execute('INSERT OR REPLACE INTO progress(key, value) VALUES(?, ?)', ['stardust', n]);

    test('fresh island: start zones, six creatures, welcome gifts', () async {
      final s = await repo.load();
      expect(s.unlocked, start);
      expect(s.creatures.keys.toSet(), {for (final c in creatures) c.id});
      for (final c in s.creatures.values) {
        expect(start, contains(zoneOfCell(c.x, c.y)), reason: c.id);
      }
      expect(s.inventory.keys.toSet(), kIslandWelcomeGifts.toSet());
    });

    test('not enough starlight: shows the shortfall, balance untouched, never negative', () async {
      await earn(50);
      try {
        await repo.unlockZone('zone_0_1');
        fail('should not unlock');
      } on InsufficientStarlight catch (e) {
        expect(e.needed, 300);
        expect(e.balance, 50);
        expect(e.shortfall, 250);
        expect(e.toString(), contains('還差 250 星光'));
      }
      expect(await IslandRepo.starlightOf(db), 50);
      expect((await repo.load()).unlocked, start);
      // spending can never take the balance below zero
      await db.execute('INSERT OR REPLACE INTO progress(key, value) VALUES(?, ?)', ['starlight_spent', 999]);
      expect(await IslandRepo.starlightOf(db), 0);
    });

    test('unlock pays, grants the theme building, corners need a neighbour', () async {
      await earn(2000);
      final granted = await repo.unlockZone('zone_0_1');
      expect(granted, catalog.zoneGrants['zone_0_1']);
      expect(await IslandRepo.starlightOf(db), 1700);
      final s = await repo.load();
      expect(s.unlocked, contains('zone_0_1'));
      expect(s.inventory[granted], 1);
      await expectLater(repo.unlockZone('zone_0_1'), throwsA(isA<IslandError>()));
      await expectLater(repo.unlockZone('zone_3_3'), throwsA(isA<IslandError>()));
      expect(await IslandRepo.starlightOf(db), 1700, reason: 'refusals cost nothing');
      expect(await repo.unlockZone('zone_0_0'), catalog.zoneGrants['zone_0_0']);
      expect(await IslandRepo.starlightOf(db), 700);
    });

    test('build mode is lossless: place, move, flip, store, place again', () async {
      final p = await repo.place('cream_cloud_house', 14, 14);
      await expectLater(repo.place('cream_cloud_house', 20, 20), throwsA(isA<IslandError>()),
          reason: 'only one owned');
      await expectLater(repo.place('starry_fountain', 15, 15), throwsA(isA<IslandError>()), reason: 'overlap');
      await expectLater(repo.place('starry_fountain', 2, 2), throwsA(isA<IslandError>()), reason: 'cloud');
      await repo.move(p.id, 30, 30, flipped: true);
      var row = (await db.query('island_placements')).single;
      expect([row['id'], row['grid_x'], row['grid_y'], row['is_flipped']], [p.id, 30, 30, 1]);
      await expectLater(repo.move(p.id, 46, 46), throwsA(isA<IslandError>()));
      row = (await db.query('island_placements')).single;
      expect([row['grid_x'], row['grid_y']], [30, 30], reason: 'a refused move changes nothing');
      await repo.store(p.id);
      expect(await db.query('island_placements'), isEmpty);
      expect((await repo.load()).inventory['cream_cloud_house'], 1, reason: 'stored, not lost');
      await repo.place('cream_cloud_house', 14, 14);
    });

    test('buying: zone rewards need their zone first', () async {
      await earn(500);
      final reward = catalog.zoneGrants['zone_3_1']!;
      await expectLater(repo.buy(reward), throwsA(isA<IslandError>()));
      final plain = catalog.defs.firstWhere((d) => !d.isZoneReward && !kIslandWelcomeGifts.contains(d.id));
      await repo.buy(plain.id);
      expect((await repo.load()).inventory[plain.id], 1);
      expect(await IslandRepo.starlightOf(db), 500 - plain.cost);
    });

    test('landmarks wait for a cleared cloud zone, legends for a secret corner', () async {
      await earn(20000);
      await expectLater(repo.buy('library_rotunda'), throwsA(isA<IslandError>()));
      await repo.unlockZone('zone_0_1');
      await repo.buy('library_rotunda');
      await expectLater(repo.buy('dream_carousel'), throwsA(isA<IslandError>()));
      await repo.unlockZone('zone_0_0');
      await repo.buy('dream_carousel');
      expect((await repo.load()).inventory['dream_carousel'], 1);
    });

    test('playing adds a little friendship, capped per day; camera and companion persist', () async {
      var gained = 0;
      for (var i = 0; i < 10; i++) {
        if (await repo.interact('doris')) gained++;
      }
      expect(gained, kDailyBondFromPlay);
      clock.now = clock.now.add(const Duration(days: 1));
      expect(await repo.interact('doris'), isTrue, reason: 'a new day');
      await repo.saveCamera(10.5, 33.25, 0.6);
      await repo.setCompanion('chichiro');
      await repo.moveCreature('chichiro', 25, 25, state: 'walk');
      final s = await repo.load();
      expect([s.camX, s.camY, s.zoom], [10.5, 33.25, 0.6]);
      expect(s.companion, 'chichiro');
      expect([s.creatures['chichiro']!.x, s.creatures['chichiro']!.y], [25, 25]);
    });
  });
}
