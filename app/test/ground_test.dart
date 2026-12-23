// Terrain, terraces, stairs, paths (auto-tile) and the opening square: rules,
// storage and what must never happen to an island that already exists.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/blueprints.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/starter.dart';
import 'package:lumi/core/themes.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
const high = GroundCell(Terrain.grass, 1, null), water = GroundCell(Terrain.water, 0, null);
GroundCell path(PathStyle p, {int h = 0, Terrain t = Terrain.grass}) => GroundCell(t, h, p);

IslandGrid gridWith(void Function(IslandGround g) draw, [List<Placement> placed = const []]) {
  final g = IslandGround();
  draw(g);
  return IslandGrid(catalog: catalog, unlocked: {...allZones()}, ground: g, placements: placed);
}

void main() {
  group('auto-tile', () {
    test('all sixteen neighbour patterns give the right shape', () {
      const shapes = {
        0: PathShape.single,
        1: PathShape.end, 2: PathShape.end, 4: PathShape.end, 8: PathShape.end,
        5: PathShape.straight, 10: PathShape.straight,
        3: PathShape.corner, 6: PathShape.corner, 9: PathShape.corner, 12: PathShape.corner,
        7: PathShape.tee, 11: PathShape.tee, 13: PathShape.tee, 14: PathShape.tee,
        15: PathShape.cross,
      };
      for (final e in shapes.entries) {
        final g = IslandGround()..set(10, 10, path(PathStyle.stone));
        for (var s = 0; s < 4; s++) {
          if (e.key >> s & 1 == 1) g.set(10 + kSides[s].$1, 10 + kSides[s].$2, path(PathStyle.stone));
        }
        expect(g.pathMask(10, 10), e.key);
        expect(g.pathShape(10, 10), e.value, reason: 'mask ${e.key}');
      }
    });

    test('only the same style connects, and taking a cell away updates the others', () {
      final g = IslandGround()
        ..set(10, 10, path(PathStyle.stone))
        ..set(11, 10, path(PathStyle.cobble))
        ..set(9, 10, path(PathStyle.stone));
      expect(g.pathShape(10, 10), PathShape.end);
      g.set(9, 10, GroundCell.plain);
      expect(g.pathShape(10, 10), PathShape.single);
    });
  });

  group('water and bridges', () {
    test('houses stay dry, fountains and bridges may stand in water', () {
      final g = gridWith((g) {
        for (var x = 20; x < 24; x++) {
          for (var y = 20; y < 24; y++) {
            g.set(x, y, water);
          }
        }
      });
      expect(g.check(catalog['cream_cloud_house']!, 20, 20), PlaceProblem.water);
      expect(g.check(catalog['starry_fountain']!, 20, 20), PlaceProblem.none);
      expect(g.check(catalog['cloud_bridge']!, 20, 20), PlaceProblem.none);
      expect(g.standable(21, 21), isFalse);
      expect(g.standable(21, 21, floating: true), isTrue);
      for (final p in PathStyle.values) {
        expect(g.checkGround(21, 21, path(p, t: Terrain.water)), p.bridge ? GroundProblem.none : GroundProblem.waterPath, reason: p.nameZh);
      }
      g.ground.set(21, 21, path(PathStyle.boardwalk, t: Terrain.water));
      expect(g.standable(21, 21), isTrue);
      expect(g.checkGround(22, 22, const GroundCell(Terrain.water, 1, null)), GroundProblem.waterHigh);
    });

    test('friends take the bridge, floating friends fly straight', () {
      final g = gridWith((g) {
        for (var y = 0; y < kGrid; y++) {
          g.set(20, y, water);
        }
        g.set(20, 30, path(PathStyle.glass, t: Terrain.water));
      });
      final walk = g.path(const math.Point(18, 25), const math.Point(22, 25));
      expect(walk, contains(const math.Point(20, 30)));
      final fly = g.path(const math.Point(18, 25), const math.Point(22, 25), floating: true);
      expect(fly.length, 5);
    });
  });

  group('terraces', () {
    IslandGrid terrace([void Function(IslandGround g)? more]) => gridWith((g) {
          for (var x = 20; x < 26; x++) {
            for (var y = 18; y < 22; y++) {
              g.set(x, y, high);
            }
          }
          more?.call(g);
        });

    test('a building needs even ground', () {
      final g = terrace(), house = catalog['cream_cloud_house']!;
      expect(g.check(house, 22, 19), PlaceProblem.none);
      expect(g.check(house, 25, 19), PlaceProblem.uneven);
      expect(g.check(house, 30, 30), PlaceProblem.none);
    });

    test('every side gets one flight of steps; a path decides where', () {
      final g = terrace();
      expect(g.stairs, hasLength(4));
      // the long front side (+y) has its steps in the middle: low cells y = 22, going up to -y
      expect([for (var x = 20; x < 26; x++) if (g.stairAt(x, 22, 3)) x], [23]);
      final p = terrace((g) {
        g
          ..set(21, 21, path(PathStyle.stone, h: 1))
          ..set(21, 22, path(PathStyle.stone));
      });
      expect([for (var x = 20; x < 26; x++) if (p.stairAt(x, 22, 3)) x], [21]);
    });

    test('walking friends use the steps, never the cliff', () {
      final g = terrace();
      final way = g.path(const math.Point(20, 25), const math.Point(20, 20));
      expect(way.last, const math.Point(20, 20));
      for (var i = 1; i < way.length; i++) {
        if (g.ground.heightAt(way[i].x, way[i].y) != g.ground.heightAt(way[i - 1].x, way[i - 1].y)) {
          expect(g.canStep(way[i - 1], way[i]), isTrue);
        }
        expect(g.canStep(way[i - 1], way[i]), isTrue, reason: '${way[i - 1]} -> ${way[i]}');
      }
      expect(g.canStep(const math.Point(20, 22), const math.Point(20, 21)), isFalse);
      expect(g.canStep(const math.Point(20, 22), const math.Point(20, 21), floating: true), isTrue);
    });

    test('height rises smoothly on the steps and nowhere else', () {
      final g = terrace();
      expect(g.heightUnder(23.5, 20.5), 1);
      expect(g.heightUnder(23.5, 22.99), 0);
      var last = 0.0;
      for (var y = 22.9; y > 22.0; y -= 0.05) {
        final h = g.heightUnder(23.5, y);
        expect(h, greaterThanOrEqualTo(last));
        expect(h - last, lessThan(0.12), reason: 'no jump');
        last = h;
      }
      expect(last, greaterThan(0.9));
      expect(g.heightUnder(20.5, 22.1), 0, reason: 'no steps in front of this cell');
    });

    test('steps disappear when a building stands in the way', () {
      final g = terrace()..add(const Placement(id: 1, defId: 'moon_lamp', x: 23, y: 22));
      expect(g.stairAt(23, 22, 3), isFalse);
      expect([for (var x = 20; x < 26; x++) if (g.stairAt(x, 22, 3)) x], hasLength(2), reason: 'both remaining stretches are reachable');
      expect(g.checkGround(23, 22, high), GroundProblem.building);
    });

    test('friends like to stay on a path', () {
      final g = gridWith((g) {
        for (var x = 14; x <= 24; x++) {
          g.set(x, 16, path(PathStyle.stone));
        }
      });
      final way = g.path(const math.Point(14, 14), const math.Point(24, 14));
      expect(way.where((c) => g.ground.pathAt(c.x, c.y) != null).length, greaterThan(8));
    });
  });

  group('storage', () {
    late TestEnv env;
    late Database db;
    late IslandRepo repo;
    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
      repo = IslandRepo(db, catalog);
      await openAround24(db);
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });
    int c(int x, int y) => IslandGround.index(x, y);

    test('a stroke is stored as a whole or not at all', () async {
      await repo.paint({c(20, 20): high, c(21, 20): path(PathStyle.stone, h: 1), c(30, 30): water});
      var g = await IslandGround.load(db);
      expect(g.heightAt(20, 20), 1);
      expect(g.pathAt(21, 20), PathStyle.stone);
      expect(g.isWater(30, 30), isTrue);
      await expectLater(repo.paint({c(22, 20): high, c(2, 2): high}), throwsA(isA<IslandError>()), reason: 'cloud sea');
      await expectLater(repo.paint({c(23, 20): path(PathStyle.glass)}), throwsA(isA<IslandError>()), reason: 'not bought yet');
      g = await IslandGround.load(db);
      expect(g.heightAt(22, 20), 0);
      await repo.paint({c(20, 20): GroundCell.plain});
      expect(await db.query('island_terrain', where: 'cell = ?', whereArgs: [c(20, 20)]), isEmpty, reason: 'plain grass needs no row');
    });

    test('path styles are paid once', () async {
      await expectLater(repo.buyStyle(PathStyle.glass), throwsA(isA<InsufficientStarlight>()));
      await db.transaction((t) => IslandRepo.earn(t, 1000));
      final before = await IslandRepo.starlightOf(db);
      await repo.buyStyle(PathStyle.glass);
      await repo.buyStyle(PathStyle.glass);
      expect(await IslandRepo.starlightOf(db), before - PathStyle.glass.price);
      await repo.paint({c(24, 24): path(PathStyle.glass)});
      expect((await repo.load()).styles, {PathStyle.stone, PathStyle.glass});
    });

    test('ground, styles and themes travel in a backup; an old backup gets plain grass', () async {
      await repo.paint({c(20, 20): high, c(24, 24): path(PathStyle.stone)});
      final prefs = await testPrefs();
      final data = await exportData(db, prefs);
      await repo.paint({c(20, 20): GroundCell.plain, c(25, 25): water});
      await importData(db, prefs, data.cast<String, dynamic>());
      var g = await IslandGround.load(db);
      expect((g.heightAt(20, 20), g.pathAt(24, 24), g.isWater(25, 25)), (1, PathStyle.stone, false));
      final old = {...data, 'db_schema': 7, 'tables': {...(data['tables'] as Map)}..removeWhere((k, _) => '$k'.startsWith('island_terrain') || '$k'.startsWith('island_paths') || '$k'.startsWith('island_styles'))};
      await importData(db, prefs, old.cast<String, dynamic>());
      g = await IslandGround.load(db);
      expect(g.cells, isEmpty);
    });

    test('a blueprint brings its ground with it, and the undo slot the one before', () async {
      final eco = EconomyRepo(db, catalog), prints = BlueprintRepo(eco);
      await repo.place('cream_cloud_house', 22, 19);
      await repo.paint({c(30, 20): high});
      await prints.save(1, '臺地');
      await repo.paint({c(30, 20): GroundCell.plain, c(28, 28): water});
      await prints.apply(1);
      var g = await IslandGround.load(db);
      expect((g.heightAt(30, 20), g.isWater(28, 28)), (1, false));
      await prints.apply(kUndoSlot);
      g = await IslandGround.load(db);
      expect((g.heightAt(30, 20), g.isWater(28, 28)), (0, true));
      // drawn before the ground existed: the ground stays
      await db.update('island_blueprints', {'ground_json': null}, where: 'slot = ?', whereArgs: [1]);
      await prints.apply(1);
      expect((await IslandGround.load(db)).isWater(28, 28), isTrue);
    });

    test('a path past the door helps a little, once', () async {
      final d = catalog['cream_cloud_house']!;
      final g = IslandGround();
      expect(touchesPath(g, d, 20, 20), isFalse);
      for (var x = 18; x < 26; x++) {
        g.set(x, 22, path(PathStyle.stone));
      }
      expect(touchesPath(g, d, 20, 20), isTrue);
      final p = Producer(placementId: 1, def: d, x: 20, y: 20, since: 0, byPath: true);
      expect(auraOn(p, [p]), kPathAura);
    });
  });

  group('opening square', () {
    late TestEnv env;
    setUp(() async => env = await TestEnv.create());
    tearDown(() => env.dispose());

    test('a new game starts with it, free, and only once', () async {
      final db = await env.open(kDbVersion), repo = IslandRepo(db, catalog);
      final light = await IslandRepo.starlightOf(db);
      expect(await StarterLayout.applyIfNew(repo), isTrue);
      expect(await StarterLayout.applyIfNew(repo), isFalse);
      final s = await repo.load();
      expect(s.placements.map((p) => p.defId), containsAll(['academy_gate', 'cream_cloud_house', 'potion_lab', 'star_post_office', 'star_lantern']));
      expect(s.starlight, light);
      expect(s.ground!.cells.values.where((c) => c.path == PathStyle.stone).length, greaterThan(10));
      expect(s.ground!.cells.values.any((c) => c.elevation == 1), isTrue);
      expect(s.starter, kStarterDone);
      // everybody can stand where they are, and can walk from the arch up to the house
      final g = await repo.gridIn(db);
      for (final c in s.creatures.values) {
        expect(g.standable(c.x, c.y), isTrue, reason: c.id);
      }
      expect({for (final c in s.creatures.values) (c.x, c.y)}, hasLength(s.creatures.length));
      final way = g.path(const math.Point(35, 68), const math.Point(35, 61));
      expect(way, isNotEmpty);
      expect(way.every((c) => g.ground.pathAt(c.x, c.y) != null || g.occupantAt(c.x, c.y) != null), isTrue, reason: 'the stone path leads up the steps');
      final placed = <String, int>{};
      for (final p in s.placements) {
        placed[p.defId] = (placed[p.defId] ?? 0) + 1;
      }
      for (final e in placed.entries) {
        expect(s.inventory[e.key], greaterThanOrEqualTo(e.value));
      }
      expect(s.inventory['cream_cloud_house'], placed['cream_cloud_house']! + 1, reason: 'the welcome house is still there for the first steps');
      await db.close();
    });

    test('an island from 1.4.0 is never laid out, not even an empty one, but may ask for it', () async {
      var db = await env.open(7);
      await db.insert('island_placements', {'building_def_id': 'moon_lamp', 'grid_x': 23, 'grid_y': 24, 'is_flipped': 0, 'placed_at': 5, 'last_collected_at': 5});
      await db.close();
      db = await env.open(kDbVersion);
      var repo = IslandRepo(db, catalog);
      expect(await StarterLayout.applyIfNew(repo), isFalse);
      expect(await StarterLayout.canOffer(db), isFalse);
      await expectLater(StarterLayout.apply(repo), throwsA(isA<IslandError>()));
      expect((await repo.load()).placements.single.defId, 'moon_lamp');
      expect((await db.query('island_placements')).single['theme_series'], 'moon_spring');
      expect(await db.query('island_terrain'), isEmpty);
      // the player puts it away: nothing happens by itself, the button appears
      await repo.store((await repo.load()).placements.single.id);
      expect(await StarterLayout.applyIfNew(repo), isFalse);
      expect(await StarterLayout.canOffer(db), isTrue);
      await StarterLayout.apply(repo);
      expect((await repo.load()).placements.length, StarterLayout.buildings.length);
      expect((await repo.load()).inventory['moon_lamp'], isNull);
      await db.close();
    });
  });

  group('themes', () {
    test('every building has one of twelve series, and no series is empty', () {
      final n = <ThemeSeries, int>{};
      for (final d in catalog.defs) {
        expect(ThemeSeries.values.map((t) => t.id), contains(d.series), reason: d.id);
        n[ThemeSeries.of(d.series)] = (n[ThemeSeries.of(d.series)] ?? 0) + 1;
      }
      expect(n, hasLength(12));
      expect(n.values.reduce((a, b) => a + b), 100);
    });

    test('three of a series within 6 x 6 cells make a district; two, or three far apart, do not', () {
      final f = catalog.defs.where((d) => d.series == 'spring' && d.w == 1).take(3).toList();
      List<Placement> at(List<(int, int)> c) => [for (var i = 0; i < c.length; i++) Placement(id: i + 1, defId: f[i % 3].id, x: c[i].$1, y: c[i].$2)];
      expect(districtsOf(at([(10, 10), (12, 10)]), catalog), isEmpty);
      expect(districtsOf(at([(10, 10), (20, 10), (30, 10)]), catalog), isEmpty);
      final d = districtsOf(at([(10, 10), (14, 12), (12, 15)]), catalog).single;
      expect((d.series, d.count), (ThemeSeries.spring, 3));
      expect(districtsOf(at([(10, 10), (12, 10), (14, 10), (16, 10), (18, 10)]), catalog), hasLength(1), reason: 'windows that overlap are one district');
      expect(districtsOf(at([(10, 10), (12, 10), (14, 10), (30, 30), (32, 30), (31, 32)]), catalog), hasLength(2));
    });
  });
}
