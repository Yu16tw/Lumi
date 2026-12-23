import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/data.dart';

import 'support.dart';

/// The first six friends hand over to the new ten without losing anything.
void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.dispose());

  /// A device that already ran a v4 build with the first six friends.
  Future<void> seedOldCast() async {
    final db = await env.open(4, migrations: lumiMigrations); // explicit migrations: no hand-over yet
    final now = DateTime(2026, 12, 20).millisecondsSinceEpoch;
    for (final (i, old) in heirOf.keys.indexed) {
      await db.insert('creature_bonds', {'creature': old, 'affinity': 10 + i, 'updated_at': now});
      await db.insert('creature_states',
          {'creature_id': old, 'grid_x': 14 + i, 'grid_y': 30, 'state': 'walk', 'interact_count_today': 1});
      await db.insert('notes', {'title': '手札$i', 'content': '內容', 'mood_creature_id': old, 'created_at': now, 'updated_at': now});
    }
    await db.delete('creature_states', where: 'creature_id IN (?, ?)', whereArgs: ['doris', 'fiona']);
    await db.update('island_state', {'active_companion_id': 'misty', 'camera_x': 11.0});
    await db.insert('island_placements', {'building_def_id': 'moon_lamp', 'grid_x': 20, 'grid_y': 20, 'placed_at': now});
    await db.close();
  }

  test('opening the updated app hands friendship, notes and places over once', () async {
    await seedOldCast();
    var r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir);
    expect(r.ok, isTrue, reason: '${r.error}');
    var db = r.db!;
    expect(r.backupPath, anyOf(contains('before-friends10'), contains('before-v')) /* the version upgrade already made a copy */);
    expect(File(r.backupPath!).existsSync(), isTrue, reason: 'a copy is kept before anything is touched');

    final bonds = {for (final b in await db.query('creature_bonds')) b['creature']: b['affinity']};
    for (final (i, e) in heirOf.entries.indexed) {
      expect(bonds[e.key], 10 + i, reason: 'the old row stays');
      expect(bonds[e.value], 10 + i, reason: '${e.value} takes over from ${e.key}');
    }
    expect({for (final n in await db.query('notes')) n['mood_creature_id']}, heirOf.values.toSet());
    expect((await db.query('notes')).length, heirOf.length);
    final st = (await db.query('island_state')).single;
    expect(st['active_companion_id'], 'chichiro');
    expect(st['camera_x'], 11.0 + 12);
    expect(await db.query('island_placements'), hasLength(1));
    final pos = {for (final s in await db.query('creature_states')) s['creature_id']: s['grid_x']};
    expect(pos['doris'], 14 + 12, reason: 'stands where puff stood');

    // friendship earned afterwards is never overwritten by a second start
    await db.update('creature_bonds', {'affinity': 99}, where: 'creature = ?', whereArgs: ['doris']);
    await db.close();
    r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir);
    db = r.db!;
    expect(r.backupPath, isNull, reason: 'nothing left to hand over');
    expect((await db.query('creature_bonds', where: 'creature = ?', whereArgs: ['doris'])).single['affinity'], 99);
    await db.close();
  });

  test('a backup made with the first six friends restores into the new cast', () async {
    await seedOldCast();
    final prefs = await testPrefs();
    var db = await env.open(4, migrations: lumiMigrations);
    final data = jsonDecode(jsonEncode(await exportData(db, prefs))) as Map<String, dynamic>;
    await db.close();
    final other = await TestEnv.create();
    db = (await openLumiDb(factory: other.factory, path: other.dbPath, backupDir: other.backupDir)).db!;
    await importData(db, prefs, data);
    final bonds = {for (final b in await db.query('creature_bonds')) b['creature']: b['affinity']};
    for (final (i, e) in heirOf.entries.indexed) {
      expect(bonds[e.value], 10 + i);
    }
    expect({for (final n in await db.query('notes')) n['mood_creature_id']}, heirOf.values.toSet());
    expect({for (final s in await db.query('creature_states')) s['creature_id']}, containsAll([for (final c in creatures) c.id]));
    await db.close();
    await other.dispose();
  });

  test('every old id still resolves to a friend', () {
    for (final e in heirOf.entries) {
      expect(creatureById(e.key).id, e.value);
    }
    expect(creatures.map((c) => c.id).toSet(), hasLength(10));
    expect(categoryCompanion.values.toSet().difference({for (final c in creatures) c.id}), isEmpty);
    expect(creatureHomeCells.keys.toSet(), {for (final c in creatures) c.id});
  });
}
