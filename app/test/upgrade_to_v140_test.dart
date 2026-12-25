// What a player of 1.2.0 (database v3) gets when 1.4.0 (database v9) is
// installed over it: v1 -> v2 -> v3, a year of use, then straight to the newest.
// Everything they wrote stays, the first friends' friendship goes to the new
// ten, the medicine stock keeps counting, and no alarm is doubled or lost.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/scheduler.dart';
import 'package:lumi/data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';
import 'update_acceptance_test.dart' show expectPreserved, seedV1, snapshot;

const v3Tables = ['categories', 'reminders', 'reminder_times', 'medications', 'reminder_logs', 'med_intakes', 'creature_bonds', 'progress'];

/// The way a 1.2.0 phone looks: every step really ran, one after the other.
Future<Database> phoneWith120(TestEnv env) async {
  var db = await env.open(1);
  await seedV1(db);
  await db.close();
  db = await env.open(2);
  await db.update('medications', {'stock': 12});
  await db.close();
  db = await env.open(3);
  var a = 21;
  for (final old in heirOf.keys) {
    await db.insert('creature_bonds', {'creature': old, 'affinity': a++, 'updated_at': 1766000000000}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
  await db.update('progress', {'value': 1230});
  return db;
}

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.dispose());

  test('v1 -> v2 -> v3 (1.2.0) -> latest: nothing is lost', () async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    await Prefs(sp).migrate();
    await sp.setString('nickname', '小米');
    await sp.setString('default_companion', 'stella');

    var db = await phoneWith120(env);
    expect(await db.getVersion(), 3);
    final tables = [for (final t in v3Tables) if ((await db.query('sqlite_master', where: 'type = ? AND name = ?', whereArgs: ['table', t])).isNotEmpty) t];
    expect(tables, containsAll(['reminders', 'medications', 'reminder_logs', 'med_intakes', 'creature_bonds', 'progress']));

    // the alarms 1.2.0 had set
    final backend = FakeBackend();
    final clock = Clock(DateTime(2026, 12, 21, 7, 0));
    final before = await snapshot(db, tables);
    await db.close();

    // ---- 1.4.0 is installed over it
    final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir);
    expect(r.ok, isTrue, reason: '${r.error}');
    expect(r.fromVersion, 3);
    expect(File(r.backupPath!).existsSync(), isTrue, reason: 'a copy was kept before the upgrade');
    db = r.db!;
    expect(await db.getVersion(), kDbVersion);
    expect(kDbVersion, 11);
    // the island of an existing player: plain grass, nothing laid out for them
    expect(await db.query('island_terrain'), isEmpty);
    expect(await db.query('island_paths'), isEmpty);
    expect(await db.query('island_placements'), isEmpty);
    expect((await db.query('island_state')).single['starter_layout_applied'], kStarterNever);
    expect((await db.rawQuery('PRAGMA integrity_check')).single.values.single, 'ok');
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);

    // every row and column of 1.2.0 is still there; only the companion of a
    // reminder now names the friend who took over
    final after = await snapshot(db, tables);
    final old = {
      for (final t in tables)
        t: [
          for (final row in before[t]!)
            {for (final e in row.entries) e.key: t == 'reminders' && e.key == 'companion' ? (heirOf[e.value] ?? e.value) : e.value},
        ],
    };
    final bonds = after.remove('creature_bonds')!;
    final oldBonds = old.remove('creature_bonds')!;
    expectPreserved(old, after);
    final now = {for (final b in bonds) b['creature']: b['affinity']};
    for (final b in oldBonds) {
      expect(now[b['creature']], b['affinity'], reason: 'the old row stays');
      expect(now[heirOf[b['creature']]], b['affinity'], reason: '${heirOf[b['creature']]} takes over from ${b['creature']}');
    }
    expect((await db.query('medications')).single['stock'], 12);
    expect((await db.query('progress')).single['value'], 1230);

    // ---- first start: names, reminders, stock and alarms
    final prefs = Prefs(sp);
    await prefs.migrate();
    expect(prefs.nickname, '小米');
    expect(creatures.map((c) => c.id), contains(prefs.defaultCompanion));
    final store = makeStore(db, prefs, backend, clock);
    await store.load();
    expect(store.reminders, hasLength(7));
    for (final x in store.reminders) {
      expect(creatures.map((c) => c.id), contains(x.companion), reason: x.title);
    }
    await store.syncNotifications();
    final med = store.reminders.firstWhere((x) => x.uid == 'med');
    expect(backend.forReminder(med.id!), isNotEmpty);
    final keys = backend.scheduled.values.map((s) => '${s.id ~/ kSlots}|${s.match}|${s.payload}|${s.at}').toList();
    expect(keys.toSet(), hasLength(keys.length), reason: 'no doubled alarm');
    final set = {...backend.scheduled.keys};
    backend.scheduled.clear(); // the phone was switched off and on
    await store.syncNotifications();
    expect(backend.scheduled.keys.toSet(), set);

    // taking the medicine: once from the stock, and back again on undo
    final dose = DateTime(2026, 12, 21, 8, 30);
    clock.now = DateTime(2026, 12, 21, 8, 31);
    await store.act(med, dose, OccStatus.done);
    await store.act(store.reminderById(med.id!)!, dose, OccStatus.done);
    expect(store.reminderById(med.id!)!.med!.stock, 11);
    await store.undo(store.reminderById(med.id!)!, dose);
    expect(store.reminderById(med.id!)!.med!.stock, 12);
    await db.close();

    // ---- and the next start changes nothing any more
    final again = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir);
    expect(again.ok, isTrue);
    expect(again.backupPath, isNull);
    expect((await again.db!.query('creature_bonds')).length, bonds.length);
    await again.db!.close();
  });

  for (final failing in [4, 5, 6, 7, 8, 9, 10, 11]) {
    test('if step v$failing breaks, the phone keeps its complete 1.2.0 data', () async {
      var db = await phoneWith120(env);
      final before = await snapshot(db, ['reminders', 'medications', 'reminder_logs', 'med_intakes', 'creature_bonds']);
      final schema = await db.query('sqlite_master', orderBy: 'name');
      await db.close();
      final steps = [
        for (final m in lumiMigrations)
          m.version != failing
              ? m
              : Migration(m.version, m.release, 'breaks half way', (x) async {
                  await m.up(x);
                  throw StateError('power lost');
                }),
      ];
      final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir, migrations: steps);
      expect(r.ok, isFalse);
      expect(File(r.backupPath!).existsSync(), isTrue);
      expect((await r.readOnly!.query('reminders')).length, before['reminders']!.length, reason: 'readable for export');
      await r.readOnly!.close();
      db = await env.open(3);
      expectPreserved(before, await snapshot(db, before.keys.toList()));
      expect((await db.query('sqlite_master', orderBy: 'name')).map((x) => x['sql']), schema.map((x) => x['sql']), reason: 'no half-made table is left');
      await db.close();
    });
  }
}
