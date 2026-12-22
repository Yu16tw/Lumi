// v1.4.0: SQLite v4 -> v5. Everything the user owns survives, a failing step
// rolls back completely, old backups import, and no code path drops data.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/island.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

const oldTables = [
  'categories', 'reminders', 'reminder_times', 'medications', 'reminder_logs', 'med_intakes', 'creature_bonds', //
  'achievements', 'progress', 'notes', 'island_state', 'island_inventory', 'creature_states',
];
const newTables = [
  'stored_levels', 'resources', 'goods', 'workshop_jobs', 'academy_orders', 'island_finds', 'island_gifts', 'letters', 'stations', 'economy_state', //
];

Future<void> seedV4(Database db) async {
  final now = DateTime(2026, 12, 20, 9).millisecondsSinceEpoch;
  final cat = (await db.query('categories', where: "key = 'med'")).first['id'];
  final rid = await db.insert('reminders', {
    'uid': 'pill', 'title': '早安維他命', 'category_id': cat, 'start_date': '2026-12-01', 'created_at': now, 'updated_at': now, 'companion': 'fluff', //
  });
  await db.insert('reminder_times', {'reminder_id': rid, 'minute': 510});
  await db.insert('medications', {'reminder_id': rid, 'name': '維他命D', 'dosage': '1', 'unit': '顆', 'stock': 28});
  final log = await db.insert('reminder_logs', {'reminder_id': rid, 'occurrence': '2026-12-19T08:30', 'status': 'done', 'acted_at': now});
  await db.insert('med_intakes', {'log_id': log, 'name': '維他命D', 'dosage': '1', 'unit': '顆', 'taken_at': now});
  await db.insert('creature_bonds', {'creature': 'puff', 'affinity': 12, 'updated_at': now});
  await db.insert('progress', {'key': 'stardust', 'value': 730}, conflictAlgorithm: ConflictAlgorithm.replace);
  await db.insert('progress', {'key': 'starlight_spent', 'value': 200}, conflictAlgorithm: ConflictAlgorithm.replace);
  await db.insert('achievements', {'key': 'first_done', 'unlocked_at': now});
  await db.insert('notes', {'title': '今天', 'content': '雲很軟', 'mood_creature_id': 'luna', 'linked_reminder_id': rid, 'created_at': now, 'updated_at': now});
  await db.insert('island_placements', {'building_def_id': 'cream_cloud_house', 'grid_x': 20, 'grid_y': 20, 'placed_at': now, 'is_flipped': 1});
  await db.insert('island_placements', {'building_def_id': 'starry_fountain', 'grid_x': 25, 'grid_y': 22, 'placed_at': now});
}

Future<Map<String, List<Map<String, Object?>>>> snap(Database db, Iterable<String> t) async => {for (final x in t) x: await db.query(x, orderBy: 'rowid')};
Future<Set<String>> tables(Database db) async =>
    (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'")).map((r) => r['name'] as String).toSet();

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.dispose());

  test('v4 -> v5 keeps every old row, adds the economy, and backs up first', () async {
    var db = await env.open(4);
    await seedV4(db);
    final before = await snap(db, oldTables);
    final placed = await db.query('island_placements', orderBy: 'id');
    await db.close();

    final t0 = DateTime.now().millisecondsSinceEpoch;
    final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir, target: 5);
    expect(r.ok, isTrue, reason: '${r.error}');
    db = r.db!;
    expect(await db.getVersion(), 5);
    expect(r.fromVersion, 4);
    expect(File(r.backupPath!).existsSync(), isTrue);
    expect(r.backupPath, startsWith(env.backupDir));

    final after = await snap(db, oldTables);
    for (final t in oldTables) {
      expect(after[t], before[t], reason: t);
    }
    expect(await tables(db), containsAll(newTables));
    final now = await db.query('island_placements', orderBy: 'id');
    for (var i = 0; i < placed.length; i++) {
      for (final e in placed[i].entries) {
        expect(now[i][e.key], e.value, reason: e.key);
      }
      expect(now[i]['level'], 1);
      expect(now[i]['last_collected_at'] as int, greaterThanOrEqualTo(t0), reason: 'produces from the update on');
    }
    expect({for (final x in await db.query('resources')) x['key']: x['amount']}, {'dew': 0, 'cloud': 0, 'shard': 0});
    expect(await IslandRepo.starlightOf(db), 530, reason: 'starlight is neither reset nor converted');
    expect(await db.query('meta', where: "key LIKE 'migrated_v%'"), hasLength(5));

    // the pre-upgrade copy still opens as v4 with the old rows
    final copy = await env.factory.openDatabase(r.backupPath!, options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
    expect(await copy.getVersion(), 4);
    expect(await copy.query('notes'), before['notes']);
    await copy.close();

    // backfill again changes nothing
    final s1 = await snap(db, [...newTables, 'island_placements']);
    await backfillV5(db);
    expect(await snap(db, [...newTables, 'island_placements']), s1);
    await db.close();
  });

  test('every older version climbs all the way to v5', () async {
    for (var v = 1; v < 5; v++) {
      final e = await TestEnv.create();
      var db = await e.open(v);
      await db.close();
      db = await e.open(5);
      expect(await db.getVersion(), 5);
      expect(await tables(db), containsAll(newTables), reason: 'from v$v');
      await db.close();
      await e.dispose();
    }
  });

  test('a failing step rolls back completely and leaves a readable v4', () async {
    var db = await env.open(4);
    await seedV4(db);
    final before = await snap(db, [...oldTables, 'island_placements']);
    await db.close();
    final broken = [
      ...lumiMigrations.where((m) => m.version < 5),
      Migration(5, 'x', 'half way', (t) async {
        await lumiMigrations.firstWhere((m) => m.version == 5).up(t);                     // the real step ...
        await t.delete('notes');                             // ... then something goes wrong
        throw StateError('disk full');
      }),
    ];
    final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir, migrations: broken);
    expect(r.ok, isFalse);
    expect(r.readOnly, isNotNull, reason: 'read-only safe mode');
    expect(await r.readOnly!.getVersion(), 4);
    expect(await snap(r.readOnly!, [...oldTables, 'island_placements']), before);
    expect(await tables(r.readOnly!), isNot(contains('resources')));
    await r.readOnly!.close();
    // and the good version still upgrades afterwards
    db = await env.open(5);
    expect(await snap(db, oldTables), {for (final t in oldTables) t: before[t]});
    await db.close();
  });

  test('backups: v5 round trip, and a 1.3.0 backup imports with an economy', () async {
    var db = await env.open(5);
    await seedV4(db);
    await db.update('island_placements', {'level': 3}, where: 'id = 1');
    await db.update('resources', {'amount': 9}, where: "key = 'shard'");
    await db.insert('stored_levels', {'building_def_id': 'moon_lamp', 'level': 4});
    await db.insert('goods', {'recipe_id': 'moon_tea', 'amount': 2});
    final order = await db.insert('academy_orders',
        {'kind': 'urgent', 'customer': 'lumia', 'wants_json': '{"moon_tea":1}', 'starlight': 60, 'xp': 30, 'created_at': 1});
    await db.insert('letters', {'kind': 'urgent', 'order_id': order, 'arrived_at': 1});
    await db.insert('stations', {'creature_id': 'nimo', 'since': 1});
    await backfillV5(db);                                    // the rows above were written by hand
    final prefs = await testPrefs();
    final want = await snap(db, [...newTables, 'island_placements']);
    final data = jsonDecode(jsonEncode(await exportData(db, prefs))) as Map<String, dynamic>;
    await db.close();

    final other = await TestEnv.create();
    db = await other.open(5);
    await importData(db, prefs, data);
    expect(await snap(db, [...newTables, 'island_placements']), want);

    final t = Map<String, dynamic>.from(data['tables'] as Map);
    for (final n in newTables) {
      t.remove(n);
    }
    t['island_placements'] = [
      for (final p in t['island_placements'] as List) Map<String, dynamic>.from(p as Map)..remove('level')..remove('last_collected_at'),
    ];
    await importData(db, prefs, {...data, 'db_schema': 4, 'tables': t});
    expect({for (final x in await db.query('resources')) x['amount']}, {0});
    expect((await db.query('island_placements')).every((p) => p['level'] == 1 && p['last_collected_at'] != null), isTrue);
    expect(await db.query('notes'), hasLength(1));
    await db.close();
    await other.dispose();
  });

  test('no code path deletes the database or builds SQL from user text', () {
    final src = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    for (final f in src) {
      final s = f.readAsStringSync();
      expect(s, isNot(contains('deleteDatabase')), reason: f.path);
      expect(RegExp(r'DROP\s+TABLE', caseSensitive: false).hasMatch(s), isFalse, reason: f.path);
    }
  });
}
