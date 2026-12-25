// v10 only adds eight tables. From v3 and from v9 every older row and column
// stays; a failure at any one of the new tables leaves a complete v9.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/data.dart' show heirOf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';
import 'update_acceptance_test.dart' show seedV1;

const newTables = [
  'bond_rewards',
  'friend_keepsakes',
  'festival_log',
  'festival_recipes',
  'festival_souvenirs',
  'share_profile',
  'visited_islands',
  'visit_hearts',
];

Future<List<String>> tablesOf(Database db) async => [
      for (final r in await db.query('sqlite_master',
          where: "type = 'table' AND name NOT LIKE 'sqlite_%' AND name <> 'android_metadata'", orderBy: 'name'))
        r['name'] as String,
    ];

/// Every row of every table except `meta`, which records each migration.
Future<Map<String, List<Map<String, Object?>>>> everything(Database db, List<String> tables) async => {
      for (final t in tables)
        if (t != 'meta') t: await db.query(t, orderBy: 'rowid'),
    };

Future<List<Object?>> schemaOf(Database db) async =>
    [for (final r in await db.query('sqlite_master', orderBy: 'name')) r['sql']];

/// Fails when [table] is about to be created.
class _Breaks implements DatabaseExecutor {
  final DatabaseExecutor db;
  final String table;
  _Breaks(this.db, this.table);

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) {
    if (sql.startsWith('CREATE TABLE $table(')) throw StateError('power lost at $table');
    return db.execute(sql, arguments);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.dispose());

  Future<Database> phone(int version) async {
    var db = await env.open(1);
    await seedV1(db);
    await db.close();
    for (var v = 2; v < version; v++) {
      await (await env.open(v)).close();
    }
    db = await env.open(version);
    // a real v9 phone has long handed everything over to the new ten
    if (version == 9) await db.transaction(adoptFriends);
    return db;
  }

  for (final from in [3, 9]) {
    test('v$from -> v10 keeps every row and column', () async {
      var db = await phone(from);
      final tables = await tablesOf(db);
      final before = await everything(db, tables);
      await db.close();

      db = await env.open(10);
      expect(await db.getVersion(), 10);
      // v10 is no longer the newest, so this open leaves the hand-over to the test
      if (from == 3) await db.transaction(adoptFriends);
      final after = await everything(db, tables);
      // from v3 the steps in between add columns and island rows of their own
      for (final t in before.keys) {
        if (from == 9) {
          expect(after[t], before[t], reason: t);
          continue;
        }
        for (var i = 0; i < before[t]!.length; i++) {
          for (final e in before[t]![i].entries) {
            // the first friends hand their reminders to their heirs
            final want = t == 'reminders' && e.key == 'companion' ? (heirOf[e.value] ?? e.value) : e.value;
            expect(after[t]![i][e.key], want, reason: '$t.${e.key}');
          }
        }
      }
      expect(await tablesOf(db), containsAll(newTables));
      for (final t in newTables) {
        expect(await db.query(t), isEmpty, reason: t);
      }
      expect((await db.rawQuery('PRAGMA integrity_check')).single.values.single, 'ok');
      await db.close();
    });
  }

  for (final table in newTables) {
    test('breaking at $table leaves a whole v9, and the next try works', () async {
      var db = await phone(9);
      final tables = await tablesOf(db);
      final before = await everything(db, tables);
      final schema = await schemaOf(db);
      await db.close();

      final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir, migrations: [
        for (final m in lumiMigrations)
          m.version != 10 ? m : Migration(10, m.release, 'breaks', (x) => m.up(_Breaks(x, table))),
      ]);
      expect(r.ok, isFalse);
      expect(File(r.backupPath!).existsSync(), isTrue);
      await r.readOnly!.close();

      db = await env.open(9);
      expect(await schemaOf(db), schema);
      expect(await everything(db, tables), before);
      await db.close();
      db = await env.open(10);
      expect(await tablesOf(db), containsAll(newTables));
      await db.close();
    });
  }

  test('a fresh install has the same tables as an upgraded one', () async {
    var db = await phone(9);
    await db.close();
    db = await env.open(10);
    Future<List<Object?>> shape(Database d) async => [
          for (final t in newTables) (await d.rawQuery('PRAGMA table_info($t)')).toString(),
        ];
    final upgraded = await shape(db);
    await db.close();
    final other = await TestEnv.create();
    final fresh = await other.open(10);
    expect(await shape(fresh), upgraded);
    await fresh.close();
    await other.dispose();
  });

  test('half a position, off the island and a second heart are refused', () async {
    final db = await env.open(10);
    for (final t in ['friend_keepsakes', 'festival_souvenirs']) {
      final base = {'item_id': 'x', 'obtained_at': 1, t == 'friend_keepsakes' ? 'creature_id' : 'festival': 'a'};
      for (final bad in [
        {'grid_x': 1},
        {'grid_x': 72, 'grid_y': 0},
        {'grid_x': 0, 'grid_y': -1},
      ]) {
        await expectLater(db.insert(t, {...base, ...bad}), throwsA(isA<DatabaseException>()), reason: '$t $bad');
      }
    }
    final heart = {'direction': 'in', 'heart_id': 'h', 'island_uid': 'u', 'sticker': 's', 'friend_id': 'f', 'made_at': 1};
    await db.insert('visit_hearts', heart);
    await expectLater(db.insert('visit_hearts', heart), throwsA(isA<DatabaseException>()));
    await db.close();
  });

  test('the new tables travel in a backup; v9 and newer backups are handled', () async {
    final db = await env.open(10);
    await db.insert('bond_rewards', {'creature_id': 'lumia', 'milestone': 20, 'unlocked_at': 5});
    await db.insert('friend_keepsakes', {'item_id': 'k', 'creature_id': 'lumia', 'obtained_at': 5, 'grid_x': 3, 'grid_y': 4});
    await db.insert('festival_log', {'season_key': 'winter_2026', 'festival': 'winter', 'joined_at': 5});
    final prefs = await testPrefs();
    final data = await exportData(db, prefs);
    final rows = await everything(db, newTables);

    await db.delete('bond_rewards');
    await importData(db, prefs, Map<String, dynamic>.from(data));
    expect(await everything(db, newTables), rows);

    final old = Map<String, dynamic>.from(data)
      ..remove('checksum')
      ..['db_schema'] = 9
      ..['tables'] = (Map<String, dynamic>.from(data['tables'] as Map)..removeWhere((k, _) => newTables.contains(k)));
    await importData(db, prefs, old);
    for (final t in newTables) {
      expect(await db.query(t), isEmpty, reason: t);
    }
    await expectLater(importData(db, prefs, {...data, 'db_schema': kDbVersion + 1}), throwsA(isA<BackupError>()));
    await db.close();
  });

  test('prefs 3 -> 4 adds four values and keeps the rest', () async {
    final prefs = await testPrefs({'prefs_version': 3, 'nickname': '小米', 'haptics': false});
    expect((prefs.nickname, prefs.haptics), ('小米', false));
    expect((prefs.weatherMode, prefs.ambienceOn, prefs.festivalOn, prefs.textSize), ('auto', true, true, 100));
    await prefs.importAll({'weather_mode': 'storm', 'text_size': 900, 'festival_on': 'yes'});
    expect((prefs.weatherMode, prefs.textSize, prefs.festivalOn), ('auto', 100, true));
  });

  test('no deleteDatabase and no UPSERT anywhere; v10 only creates', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final code = f.readAsStringSync().replaceAll(RegExp(r'//.*'), '');
      expect(code, isNot(contains('deleteDatabase(')), reason: f.path);
      expect(code.toUpperCase(), isNot(contains('DO UPDATE SET')), reason: f.path);
    }
    final src = File('lib/core/db.dart').readAsStringSync();
    final v10 = src.substring(src.indexOf('Future<void> _v10('), src.indexOf('Future<void> _v11('));
    for (final word in ['DROP', 'DELETE FROM', 'ALTER', '.delete(', '.update(', '.insert(']) {
      expect(v10, isNot(contains(word)));
    }
  });
}
