// The island grows from 4 x 4 to 26 squares (database 8 -> 9). Whoever has built
// something finds all of it again, exactly as it stood, in the middle of the new land.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/blueprints.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/land.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
const oldTables = ['island_state', 'island_inventory', 'island_placements', 'creature_states', 'island_terrain', 'island_paths', 'island_styles', 'island_blueprints', 'island_finds', 'friend_drops', 'stored_levels', 'resources', 'economy_state', 'progress', 'reminders', 'notes'];

/// A well-loved island of database 8, with things in every corner of it.
Future<void> liveOn(Database db) async {
  await db.update('island_state', {
    'unlocked_zones_json': jsonEncode(['zone_0_0', 'zone_0_1', 'zone_1_1', 'zone_1_2', 'zone_2_1', 'zone_2_2', 'zone_3_2', 'zone_3_3']),
    'active_companion_id': 'vera', 'camera_x': 11.5, 'camera_y': 40.25, 'camera_zoom': 0.7,
  });
  var id = 3;
  for (final (d, x, y, f, l) in const [('cream_cloud_house', 0, 0, 0, 1), ('moon_lamp', 47, 47, 1, 5), ('library_rotunda', 12, 20, 0, 3), ('potion_lab', 30, 14, 1, 2), ('starry_fountain', 44, 30, 0, 4)]) {
    await db.insert('island_placements', {'id': id += 2, 'building_def_id': d, 'grid_x': x, 'grid_y': y, 'is_flipped': f, 'placed_at': 1000 + id, 'level': l, 'last_collected_at': 2000 + id, 'theme_series': 'academy'});
    await db.insert('island_inventory', {'building_def_id': d, 'owned_count': 2, 'unlocked_at': 9}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
  await db.insert('island_placements', {'id': 99, 'building_def_id': 'moon_lamp', 'grid_x': 5, 'grid_y': 5, 'placed_at': 1});
  await db.delete('island_placements', where: 'id = ?', whereArgs: [99]); // number 99 has been used
  for (final (x, y, t, e) in const [(0, 0, 'water', 0), (47, 47, 'snow', 1), (20, 21, 'grass', 1), (21, 21, 'flowers', 1), (47, 0, 'cloud', 0), (0, 47, 'moss', 0)]) {
    await db.insert('island_terrain', {'cell': y * 48 + x, 'terrain_type': t, 'elevation': e});
  }
  for (final (x, y, p) in const [(20, 21, 'stone'), (20, 22, 'stone'), (47, 1, 'sakura')]) {
    await db.insert('island_paths', {'cell': y * 48 + x, 'path_type': p, 'placed_at': 77});
  }
  await db.insert('island_finds', {'res': 'dew', 'amount': 3, 'rare': 1, 'grid_x': 13, 'grid_y': 14, 'spawned_at': 5});
  await db.insert('friend_drops', {'creature_id': 'noah', 'res': 'shard', 'amount': 1, 'grid_x': 46, 'grid_y': 2, 'dropped_at': 6});
  await db.update('creature_states', {'grid_x': 2, 'grid_y': 45, 'interact_count_today': 3}, where: 'creature_id = ?', whereArgs: ['nimo']);
  await db.insert('island_blueprints', {
    'slot': 2, 'name': '雲上市集', 'saved_at': 8,
    'layout_json': jsonEncode([['cream_cloud_house', 0, 0, 1, 2], ['moon_lamp', 47, 47, 0, 5]]),
    'ground_json': jsonEncode([[3, 'water', 0, null], [47 * 48 + 47, 'grass', 1, 'stone']]),
  });
  await db.insert('island_blueprints', {'slot': 1, 'name': '很早以前', 'saved_at': 4, 'layout_json': jsonEncode([['moon_lamp', 20, 20, 0, 1]]), 'ground_json': null});
}

Future<Map<String, List<Map<String, Object?>>>> all(Database db) async => {for (final t in oldTables) t: await db.query(t)};
int moved(int cell) => (cell ~/ 48 + 12) * 72 + cell % 48 + 12;

/// Compares every row and column with what the move makes of it.
void expectMoved(Map<String, List<Map<String, Object?>>> before, Map<String, List<Map<String, Object?>>> after) {
  for (final t in oldTables) {
    if (const {'island_state', 'island_blueprints'}.contains(t)) continue;
    expect(after[t], hasLength(before[t]!.length), reason: t);
    // cells keep their order, so the rows do as well
    for (final (i, row) in before[t]!.indexed) {
      for (final e in row.entries) {
        final want = switch (e.key) {
          'grid_x' || 'grid_y' => (e.value as int) + 12,
          'cell' => moved(e.value as int),
          _ => e.value,
        };
        expect(after[t]![i][e.key], want, reason: '$t row $i ${e.key}');
      }
    }
  }
  final s0 = before['island_state']!.single, s1 = after['island_state']!.single;
  expect((jsonDecode(s1['unlocked_zones_json'] as String) as List).toSet(), {'zone_1_1', 'zone_1_2', 'zone_2_2', 'zone_2_3', 'zone_3_2', 'zone_3_3', 'zone_4_3', 'zone_4_4'});
  expect((s1['camera_x'], s1['camera_y'], s1['camera_zoom'], s1['active_companion_id'], s1['starter_layout_applied']), ((s0['camera_x'] as double) + 12, (s0['camera_y'] as double) + 12, 0.7, 'vera', s0['starter_layout_applied']));
  expect((s1['map_width'], s1['map_height']), (72, 72));
  final b = {for (final r in after['island_blueprints']!) r['slot']: r};
  expect(jsonDecode(b[2]!['layout_json'] as String), [['cream_cloud_house', 12, 12, 1, 2], ['moon_lamp', 59, 59, 0, 5]]);
  expect(jsonDecode(b[2]!['ground_json'] as String), [[moved(3), 'water', 0, null], [moved(47 * 48 + 47), 'grass', 1, 'stone']]);
  expect((b[2]!['name'], b[2]!['saved_at']), ('雲上市集', 8));
  expect(jsonDecode(b[1]!['layout_json'] as String), [['moon_lamp', 32, 32, 0, 1]]);
  expect(b[1]!['ground_json'], isNull);
}

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.dispose());

  test('every building, cell, find, friend and blueprint moves by 12, and nothing else changes', () async {
    var db = await env.open(8);
    await liveOn(db);
    final before = await all(db);
    await db.close();
    final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir);
    expect(r.ok, isTrue, reason: '${r.error}');
    expect((r.fromVersion, File(r.backupPath!).existsSync()), (8, true));
    db = r.db!;
    expectMoved(before, await all(db));
    expect((await db.rawQuery('PRAGMA integrity_check')).single.values.single, 'ok');
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    // the old tables are still there, untouched
    for (final t in const ['island_placements', 'island_terrain', 'island_paths']) {
      expect(await db.query('${t}_48'), before[t], reason: t);
    }
    // all of it stands on open land, and the island works
    final repo = IslandRepo(db, catalog), s = await repo.load(), grid = await repo.gridIn(db);
    expect(s.placements, hasLength(5));
    for (final p in s.placements) {
      expect(grid.isOpen(p.x, p.y), isTrue, reason: p.defId);
    }
    expect(grid.ground.at(32, 33), const GroundCell(Terrain.grass, 1, PathStyle.stone));
    await db.update('resources', {'amount': 0});
    final p = await repo.place('cream_cloud_house', 28, 28);
    expect(p.id, 100, reason: 'numbers go on after the last one ever used');
    // the far corners of the new land accept things too
    await db.insert('island_placements', {'building_def_id': 'moon_lamp', 'grid_x': 71, 'grid_y': 20, 'placed_at': 1});
    await expectLater(db.insert('island_placements', {'building_def_id': 'moon_lamp', 'grid_x': 72, 'grid_y': 20, 'placed_at': 1}), throwsA(isA<DatabaseException>()));
    await db.close();
  });

  test('a power cut in the middle of the move leaves the old island complete', () async {
    var db = await env.open(8);
    await liveOn(db);
    final before = await all(db), schema = await db.query('sqlite_master', orderBy: 'name');
    await db.close();
    final steps = [
      for (final m in lumiMigrations)
        m.version != 9
            ? m
            : Migration(9, m.release, 'breaks at the very end', (x) async {
                await m.up(x);
                throw StateError('power lost');
              }),
    ];
    final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir, migrations: steps);
    expect(r.ok, isFalse);
    await r.readOnly!.close();
    db = await env.open(8);
    expect(await all(db), before);
    expect(await db.query('sqlite_master', orderBy: 'name'), schema);
    await db.close();
  });

  test('a backup of the small island is restored on the large one in the same way', () async {
    var db = await env.open(8);
    await liveOn(db);
    final before = await all(db), prefs = await testPrefs();
    final file = jsonDecode(encodeBackup(await exportData(db, prefs))) as Map<String, dynamic>;
    expect(file['db_schema'], 8);
    await db.close();
    final other = await TestEnv.create();
    db = await other.open(kDbVersion); // a phone where the new version has just been installed
    await importData(db, prefs, file);
    expectMoved(before, await all(db));
    // a backup of the large island is taken as it is
    final now = await all(db);
    final again = jsonDecode(encodeBackup(await exportData(db, prefs))) as Map<String, dynamic>;
    await importData(db, prefs, again);
    expect(await all(db), now);
    await db.close();
    await other.dispose();
  });

  test('a backup from before there was an island gets the old heart in the middle, not a new game', () async {
    var db = await env.open(3);
    final prefs = await testPrefs();
    final file = jsonDecode(encodeBackup(await exportData(db, prefs))) as Map<String, dynamic>;
    await db.close();
    final other = await TestEnv.create();
    db = await other.open(kDbVersion);
    await importData(db, prefs, file);
    final s = await IslandRepo(db, catalog).load();
    expect(s.unlocked, {'zone_2_2', 'zone_2_3', 'zone_3_2', 'zone_3_3'});
    for (final c in s.creatures.values) {
      expect(s.unlocked, contains(zoneOfCell(c.x, c.y)), reason: c.id);
    }
    await db.close();
    await other.dispose();
  });

  test('an old blueprint is laid out again at its new place', () async {
    var db = await env.open(8);
    await liveOn(db);
    await db.close();
    db = await env.open(kDbVersion);
    final eco = EconomyRepo(db, catalog);
    await BlueprintRepo(eco).apply(2);
    final s = await IslandRepo(db, catalog).load();
    expect({for (final p in s.placements) (p.defId, p.x, p.y)}, {('cream_cloud_house', 12, 12), ('moon_lamp', 59, 59)});
    expect(s.ground!.heightAt(59, 59), 1);
    expect(s.ground!.pathAt(59, 59), PathStyle.stone);
    await db.close();
  });

  // ------------------------------------------------ repairing what is missing

  test('a friend who is missing from a large island appears on open land, never under the clouds', () async {
    final db = await env.open(kDbVersion);
    final rows = await db.query('creature_states');
    await db.delete('creature_states', where: 'creature_id IN (?, ?)', whereArgs: ['doris', 'vera']);
    final s = await IslandRepo(db, catalog).load();
    expect(s.creatures, hasLength(rows.length));
    for (final c in s.creatures.values) {
      expect(s.unlocked, contains(zoneOfCell(c.x, c.y)), reason: c.id);
    }
    expect(s.unlocked, kFirstZones.toSet(), reason: 'repairing opens nothing');
    // those who were there have not moved
    for (final r in rows.where((r) => r['creature_id'] != 'doris' && r['creature_id'] != 'vera')) {
      expect((s.creatures[r['creature_id']]!.x, s.creatures[r['creature_id']]!.y), (r['grid_x'], r['grid_y']));
    }
    await db.close();
  });

  test('the repaired friend keeps clear of buildings and water', () async {
    final db = await env.open(kDbVersion);
    await db.delete('creature_states');
    await db.insert('island_placements', {'building_def_id': 'moon_lamp', 'grid_x': 30, 'grid_y': 54, 'placed_at': 1});
    await db.insert('island_terrain', {'cell': 63 * 72 + 30, 'terrain_type': 'water', 'elevation': 0});
    final s = await IslandRepo(db, catalog).load();
    final at = {for (final c in s.creatures.values) (c.x, c.y)};
    expect(at, hasLength(s.creatures.length), reason: 'no two on one cell');
    expect(at, isNot(contains((30, 54))));
    expect(at, isNot(contains((30, 63))));
    await db.close();
  });

  for (final lost in const ['island_state', 'creature_states']) {
    test('a large backup without $lost is completed on land', () async {
      var db = await env.open(kDbVersion);
      final prefs = await testPrefs();
      final file = jsonDecode(encodeBackup(await exportData(db, prefs))) as Map<String, dynamic>;
      (file['tables'] as Map).remove(lost);
      await importData(db, prefs, file);
      final st = (await db.query('island_state')).single;
      expect((st['map_width'], st['map_height']), (72, 72));
      final open = (jsonDecode(st['unlocked_zones_json'] as String) as List).cast<String>();
      for (final z in open) {
        expect(kLand, contains(z));
      }
      final friends = await db.query('creature_states');
      expect(friends, hasLength(creatureHomeCells.length));
      for (final r in friends) {
        expect(open, contains(zoneOfCell(r['grid_x'] as int, r['grid_y'] as int)), reason: '${r['creature_id']}');
      }
      await db.close();
    });
  }

  test('an island with all 16 old squares keeps exactly 16, and the next one costs 810', () async {
    var db = await env.open(8);
    await db.update('island_state', {
      'unlocked_zones_json': jsonEncode([for (var y = 0; y < 4; y++) for (var x = 0; x < 4; x++) 'zone_${x}_$y']),
      'starter_layout_applied': kStarterNever,
    });
    await db.close();
    db = await env.open(kDbVersion);
    final s = await IslandRepo(db, catalog).load();
    expect(s.unlocked, {for (var y = 1; y < 5; y++) for (var x = 1; x < 5; x++) 'zone_${x}_$y'});
    expect(zoneCost('zone_2_0', s.unlocked), 810);
    expect(s.starter, kStarterNever, reason: 'an old player is never laid out for');
    await db.close();
  });

  test('the middle of the old island is as far from everything as before', () {
    // a move keeps every distance: the check that no two things can collide
    final rng = math.Random(1);
    for (var i = 0; i < 200; i++) {
      final a = rng.nextInt(2304), b = rng.nextInt(2304);
      final (na, nb) = (moved(a), moved(b));
      expect((nb % 72 - na % 72, nb ~/ 72 - na ~/ 72), (b % 48 - a % 48, b ~/ 48 - a ~/ 48));
      expect(cellV9(a), na);
    }
  });
}
