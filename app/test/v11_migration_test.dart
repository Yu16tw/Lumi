// v11 only adds six tables. From v3 and from v10 every older row and column
// stays; a failure at any one of the new tables leaves a complete v10.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/data.dart' show heirOf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';
import 'update_acceptance_test.dart' show seedV1;

const newTables = [
  'shop_keepers',
  'cozy_trinkets',
  'cozy_unlocks',
  'room_items',
  'friend_outfits',
  'visitor_wishes',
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
    if (version == 10) {
      // a real v10 phone has long handed everything over to the new ten
      await db.transaction(adoptFriends);
      await db.insert('bond_rewards', {'creature_id': 'lumia', 'milestone': 20, 'unlocked_at': 5});
      await db.insert('friend_keepsakes', {'item_id': 'k', 'creature_id': 'lumia', 'obtained_at': 5, 'grid_x': 3, 'grid_y': 4});
      await db.insert('share_profile', {'id': 1, 'island_uid': 'u', 'island_name': '島', 'created_at': 5});
    }
    return db;
  }

  for (final from in [3, 10]) {
    test('v$from -> v11 keeps every row and column', () async {
      var db = await phone(from);
      final tables = await tablesOf(db);
      final before = await everything(db, tables);
      await db.close();

      db = await env.open(11);
      expect(await db.getVersion(), 11);
      final after = await everything(db, tables);
      for (final t in before.keys) {
        if (from == 10) {
          expect(after[t], before[t], reason: t);
          continue;
        }
        // from v3 the steps in between add columns and island rows of their own
        for (var i = 0; i < before[t]!.length; i++) {
          for (final e in before[t]![i].entries) {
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
    test('breaking at $table leaves a whole v10, and the next try works', () async {
      var db = await phone(10);
      final tables = await tablesOf(db);
      final before = await everything(db, tables);
      final schema = await schemaOf(db);
      await db.close();

      final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir, migrations: [
        for (final m in lumiMigrations)
          m.version != 11 ? m : Migration(11, m.release, 'breaks', (x) => m.up(_Breaks(x, table))),
      ]);
      expect(r.ok, isFalse);
      expect(File(r.backupPath!).existsSync(), isTrue);
      await r.readOnly!.close();

      db = await env.open(10);
      expect(await db.getVersion(), 10);
      expect(await schemaOf(db), schema);
      expect(await everything(db, tables), before);
      await db.close();
      db = await env.open(11);
      expect(await tablesOf(db), containsAll(newTables));
      await db.close();
    });
  }

  test('a fresh install has the same tables as an upgraded one', () async {
    var db = await phone(10);
    await db.close();
    db = await env.open(11);
    Future<List<Object?>> shape(Database d) async => [
          for (final r in await d.query('sqlite_master', orderBy: 'name'))
            if (newTables.contains(r['tbl_name'])) r['sql'],
        ];
    final upgraded = await shape(db);
    await db.close();
    final other = await TestEnv.create();
    final fresh = await other.open(11);
    expect(await shape(fresh), upgraded);
    await fresh.close();
    await other.dispose();
  });

  test('one keeper per building, one thing per spot, no half position', () async {
    final db = await env.open(11);
    final keeper = {'creature_id': 'lumia', 'placement_id': 1, 'building_def_id': 'a', 'since': 1};
    await db.insert('shop_keepers', keeper);
    await expectLater(db.insert('shop_keepers', {...keeper, 'creature_id': 'noah'}), throwsA(isA<DatabaseException>()));
    final spot = {'item_id': 'a', 'room_id': 'lumia', 'spot': 0};
    await db.insert('room_items', spot);
    await expectLater(db.insert('room_items', {...spot, 'item_id': 'b'}), throwsA(isA<DatabaseException>()));
    await expectLater(db.insert('room_items', {...spot, 'item_id': 'c', 'spot': -1}), throwsA(isA<DatabaseException>()));
    for (final bad in [
      {'grid_x': 1},
      {'grid_x': 72, 'grid_y': 0},
    ]) {
      await expectLater(
          db.insert('cozy_trinkets', {'item_id': 'x', 'theme': 't', 'obtained_at': 1, ...bad}), throwsA(isA<DatabaseException>()));
    }
    await db.close();
  });

  test('backups: the six tables travel; a v10 backup imports; newer is refused', () async {
    final db = await env.open(11);
    await db.insert('shop_keepers', {'creature_id': 'lumia', 'placement_id': 7, 'building_def_id': 'a', 'since': 5});
    await db.insert('cozy_trinkets', {'item_id': 't', 'theme': 'market', 'obtained_at': 5, 'grid_x': 3, 'grid_y': 4});
    await db.insert('cozy_unlocks', {'item_id': 'paper_sakura', 'kind': 'paper', 'obtained_at': 5});
    await db.insert('room_items', {'item_id': 't2', 'room_id': 'noah', 'spot': 2, 'is_flipped': 1});
    await db.insert('friend_outfits', {'creature_id': 'lumia', 'item_id': 'clip_star', 'updated_at': 5});
    await db.insert('visitor_wishes', {'creature_id': 'nimo', 'wish_id': 'w', 'arrived_at': 5});
    await db.insert('letters', {'kind': 'thanks', 'letter': 3, 'bundle_json': '{}', 'arrived_at': 5, 'opened_at': 5});
    final prefs = await testPrefs();
    final data = await exportData(db, prefs);
    final rows = await everything(db, [...newTables, 'letters']);

    for (final t in newTables) {
      await db.delete(t);
    }
    await importData(db, prefs, Map<String, dynamic>.from(data));
    expect(await everything(db, [...newTables, 'letters']), rows);

    final old = Map<String, dynamic>.from(data)
      ..remove('checksum')
      ..['db_schema'] = 10
      ..['tables'] = (Map<String, dynamic>.from(data['tables'] as Map)..removeWhere((k, _) => newTables.contains(k)));
    await importData(db, prefs, old);
    for (final t in newTables) {
      expect(await db.query(t), isEmpty, reason: t);
    }
    await expectLater(importData(db, prefs, {...data, 'db_schema': 12}), throwsA(isA<BackupError>()));
    await db.close();
  });

  test('no deleteDatabase and no UPSERT anywhere; v11 only creates', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final code = f.readAsStringSync().replaceAll(RegExp(r'//.*'), '');
      expect(code, isNot(contains('deleteDatabase(')), reason: f.path);
      expect(code.toUpperCase(), isNot(contains('DO UPDATE SET')), reason: f.path);
    }
    final src = File('lib/core/db.dart').readAsStringSync();
    final v11 = src.substring(src.indexOf('Future<void> _v11('), src.indexOf('Future<void> runMigrations('));
    for (final word in ['DROP', 'DELETE FROM', 'ALTER', '.delete(', '.update(', '.insert(']) {
      expect(v11, isNot(contains(word)));
    }
  });
}
