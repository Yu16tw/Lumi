// Acceptance test for LUMI's update guarantees (spec §7):
//   install v1.0 and create a full set of user data -> update to v1.1 ->
//   everything intact -> update to v1.2 -> everything intact, migrations ran,
//   notification schedule restored without duplicates.
//
// "Installing version X" = opening the same database file with the schema of
// that release (DB v1 = app 1.0.0, v2 = 1.1.0, v3 = 1.2.0), exactly what the
// app does on start-up after Android replaces the APK.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

Future<int> catId(Database db, String key) async =>
    (await db.query('categories', where: 'key = ?', whereArgs: [key])).first['id'] as int;

/// What a v1.0 user had: written with v1.0's own columns only.
Future<void> seedV1(Database db) async {
  const t0 = 1765000000000; // created long ago
  Future<int> rem(String uid, String title, String cat, String repeat, List<int> times,
      {int weekdays = 0, int monthDay = 1, int interval = 2, String start = '2026-12-01', String? end, int? deleted}) async {
    final id = await db.insert('reminders', {
      'uid': uid,
      'title': title,
      'description': '',
      'category_id': await catId(db, cat),
      'icon': 'star',
      'repeat': repeat,
      'interval_days': interval,
      'weekdays': weekdays,
      'month_day': monthDay,
      'start_date': start,
      'end_date': end,
      'enabled': 1,
      'notes': 'note-$uid',
      'created_at': t0,
      'updated_at': t0,
      'deleted_at': deleted,
    });
    for (final m in times) {
      await db.insert('reminder_times', {'reminder_id': id, 'minute': m});
    }
    return id;
  }

  final plant = await db.insert('categories', {
    'key': 'u_plant', 'name': '澆花', 'icon': 'leaf', 'color': 0xFFD5EBD9, 'builtin': 0, 'sort': 100, 'created_at': t0, //
  });
  final water = await rem('water', '喝水', 'water', 'daily', [540, 720, 900, 1080]);
  final med = await rem('med', '吃藥', 'med', 'daily', [510, 1230]);
  await db.insert('medications', {'reminder_id': med, 'name': '維他命D', 'dosage': '1', 'unit': '顆', 'instructions': '飯後'});
  await rem('run', '運動', 'exercise', 'weekdays', [1140], weekdays: 1 | 4 | 16);
  await rem('bill', '繳電話費', 'important', 'monthly', [720], monthDay: 5);
  await rem('once', '看牙醫', 'important', 'once', [600], start: '2027-01-15');
  await rem('pill3', '換藥膏', 'care', 'interval', [1260], interval: 3, end: '2027-02-28');
  final p = await rem('plant', '澆花', 'custom', 'weekly', [480]);
  await db.update('reminders', {'category_id': plant}, where: 'id = ?', whereArgs: [p]);
  final gone = await rem('gone', '舊提醒', 'work', 'daily', [600], deleted: t0 + 1000);

  Future<void> log(int r, String occ, String status) =>
      db.insert('reminder_logs', {'reminder_id': r, 'occurrence': occ, 'status': status, 'acted_at': t0 + 5000});
  await log(med, '2026-12-18T08:30', 'done');
  await log(med, '2026-12-18T20:30', 'done');
  await log(water, '2026-12-18T09:00', 'done');
  await log(water, '2026-12-18T12:00', 'skipped');
  await log(gone, '2026-12-17T10:00', 'done');
}

Future<Map<String, List<Map<String, Object?>>>> snapshot(Database db, List<String> tables) async => {
      for (final t in tables) t: await db.query(t, orderBy: 'rowid'),
    };

/// Every row/column that existed before must be unchanged after an update.
void expectPreserved(Map<String, List<Map<String, Object?>>> before, Map<String, List<Map<String, Object?>>> after) {
  for (final t in before.keys) {
    expect(after[t]!.length, before[t]!.length, reason: 'row count of $t');
    for (var i = 0; i < before[t]!.length; i++) {
      for (final e in before[t]![i].entries) {
        expect(after[t]![i][e.key], e.value, reason: '$t row $i column ${e.key}');
      }
    }
  }
}

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.dispose());

  const v1Tables = ['categories', 'reminders', 'reminder_times', 'medications', 'reminder_logs'];

  test('v1.0 -> v1.1 -> v1.2 keeps every piece of user data', () async {
    // ---- install v1.0, user sets things up
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    await Prefs(sp).migrate();
    await sp.setString('nickname', '小米');
    await sp.setString('default_companion', 'luna');
    await sp.setInt('default_snooze', 15);

    var db = await env.open(1);
    expect(await db.getVersion(), 1);
    await seedV1(db);
    final v1 = await snapshot(db, v1Tables);
    await db.close();

    // ---- update to v1.1
    db = await env.open(2);
    expect(await db.getVersion(), 2);
    expectPreserved(v1, await snapshot(db, v1Tables));
    final r = (await db.query('reminders', where: "uid = 'med'")).first;
    expect(r['notify_style'], 'sound_vibrate');
    expect(r['snooze_minutes'], 10);
    // medication intake history was created from the old done logs
    final intakes = await db.query('med_intakes');
    expect(intakes.length, 2);
    expect(intakes.first['name'], '維他命D');
    // a pre-upgrade copy of the database was kept
    expect(Directory(env.backupDir).listSync().where((f) => f.path.endsWith('.db')).length, 1);
    // the v1.1 user adds new kinds of data
    await db.update('medications', {'stock': 30});
    await db.insert('reminder_logs', {
      'reminder_id': r['id'],
      'occurrence': '2026-12-19T08:30',
      'status': 'snoozed',
      'acted_at': 1766100000000,
      'snooze_until': 1766100600000,
    });
    final v11Tables = [...v1Tables, 'med_intakes'];
    final v11 = await snapshot(db, v11Tables);
    await db.close();

    // ---- update to v1.2
    db = await env.open(3);
    expect(await db.getVersion(), 3);
    expectPreserved(v11, await snapshot(db, v11Tables));
    final comp = {
      for (final x in await db.query('reminders')) x['uid']: x['companion'],
    };
    expect(comp['water'], 'misty');
    expect(comp['med'], 'fluff');
    expect(comp['run'], 'puff');
    expect(comp['bill'], 'stella');
    // earned progress was credited: 4 completions -> 40 stardust
    expect((await db.query('progress')).first['value'], 40);
    expect(await db.query('meta', where: "key LIKE 'migrated_v%'"), hasLength(3));

    // ---- the app starts: prefs survive, data loads, alarms are restored
    final prefs = Prefs(sp);
    await prefs.migrate();
    expect(prefs.nickname, '小米');
    expect(prefs.defaultCompanion, 'yulian', reason: 'the old companion hands over to its heir');
    expect(sp.getString('default_companion'), 'luna', reason: 'the stored value itself is kept');
    expect(prefs.defaultSnooze, 15);

    final backend = FakeBackend();
    final clock = Clock(DateTime(2026, 12, 21, 7, 0));
    final store = makeStore(db, prefs, backend, clock);
    await store.load();
    expect(store.reminders.length, 7); // the deleted one stays hidden...
    expect(store.allReminders.length, 8); // ...but kept for history
    final med = store.reminders.firstWhere((x) => x.uid == 'med');
    expect(med.med!.name, '維他命D');
    expect(med.med!.stock, 30);
    expect(med.times, [510, 1230]);
    expect(store.categories.any((c) => c.key == 'u_plant'), isTrue);

    final n = await store.syncNotifications();
    expect(n, greaterThan(0));
    // no two alarms for the same reminder + time
    final keys = backend.scheduled.values.map((s) => '${s.id ~/ kSlots}|${s.match}|${s.payload}|${s.at}').toList();
    expect(keys.toSet().length, keys.length);
    expect(backend.forReminder(med.id!).map((s) => s.match).toSet(), {'time'});
    expect(backend.forReminder(store.allReminders.firstWhere((x) => x.uid == 'gone').id!), isEmpty);

    // Android cleared the alarms (e.g. a reboot before the boot receiver ran):
    // the next start rebuilds exactly the same schedule.
    final before = Map.of(backend.scheduled);
    backend.scheduled.clear();
    await store.syncNotifications();
    expect(backend.scheduled.keys.toSet(), before.keys.toSet());
    // syncing again changes nothing and cancels nothing
    final cancels = backend.cancels;
    await store.syncNotifications();
    expect(backend.cancels, cancels);
    expect(backend.scheduled.keys.toSet(), before.keys.toSet());
    await db.close();
  });

  test('skipping versions (v1.0 straight to v1.2) works the same', () async {
    var db = await env.open(1);
    await seedV1(db);
    final v1 = await snapshot(db, v1Tables);
    await db.close();
    db = await env.open(kDbVersion);
    expectPreserved(v1, await snapshot(db, v1Tables));
    expect((await db.query('med_intakes')).length, 2);
    expect((await db.query('progress')).first['value'], 40);
    await db.close();
  });

  test('a failing migration rolls back and leaves the old data untouched', () async {
    var db = await env.open(3);
    await seedV1(db);
    final before = await snapshot(db, v1Tables);
    await db.close();

    final broken = [
      ...lumiMigrations,
      Migration(4, '9.9.9', 'broken on purpose', (x) async {
        await x.execute('ALTER TABLE reminders ADD COLUMN half_done TEXT');
        await x.execute('DELETE FROM reminder_logs');
        throw StateError('boom');
      }),
    ];
    final res = await openLumiDb(
        factory: env.factory, path: env.dbPath, backupDir: env.backupDir, target: 4, migrations: broken);
    expect(res.ok, isFalse);
    expect(res.error.toString(), contains('boom'));
    expect(res.backupPath, isNotNull);
    expect(File(res.backupPath!).existsSync(), isTrue);
    expect(res.readOnly, isNotNull, reason: 'old data stays readable for export');
    expect((await res.readOnly!.query('reminder_logs')).length, 5);
    await res.readOnly!.close();

    db = await env.open(3);
    expect(await db.getVersion(), 3);
    expectPreserved(before, await snapshot(db, v1Tables));
    final cols = (await db.rawQuery('PRAGMA table_info(reminders)')).map((r) => r['name']);
    expect(cols, isNot(contains('half_done')));
    await db.close();
  });

  test('an older app never wipes newer data (downgrade refused)', () async {
    var db = await env.open(3);
    await seedV1(db);
    await db.close();
    final res = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir, target: 2);
    expect(res.ok, isFalse);
    expect(res.error, isA<DowngradeRefused>());
    await res.readOnly?.close();
    db = await env.open(3);
    expect((await db.query('reminders')).length, 8);
    await db.close();
  });

  test('fresh install runs the same migration chain', () async {
    final db = await env.open(kDbVersion);
    expect(await db.getVersion(), kDbVersion);
    expect((await db.query('categories')).length, builtinCategories.length);
    expect(await db.query('meta', where: "key LIKE 'migrated_v%'"), hasLength(kDbVersion));
    await db.close();
  });

  test('payload of a repeating alert maps back to the right occurrence', () {
    final t = ReminderScheduler.parse('{"r":7,"m":510}', DateTime(2026, 12, 21, 8, 31))!;
    expect(t.reminderId, 7);
    expect(occKey(t.occurrence), '2026-12-21T08:30');
    final late = ReminderScheduler.parse('{"r":7,"m":1380}', DateTime(2026, 12, 22, 0, 10))!;
    expect(occKey(late.occurrence), '2026-12-21T23:00');
  });
}
