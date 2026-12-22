// LUMI 1.3.0 (DB v4): the v3 -> v4 upgrade keeps every byte of 1.2.0 data,
// backs the file up first, rolls back completely on failure, and the new
// 星光手札 repository is parameterised, searchable and part of the backup.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/data.dart';
import 'package:lumi/core/notes.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

const t0 = 1765000000000;

/// A 1.2.0 user: a reminder with times, a medication, a log, bonds, progress.
Future<int> seedV3(Database db) async {
  final cat = (await db.query('categories', where: 'key = ?', whereArgs: ['med'])).first['id'] as int;
  final id = await db.insert('reminders', {
    'uid': 'med-1', 'title': '吃藥', 'description': '', 'category_id': cat, 'icon': 'pill', 'repeat': 'daily', //
    'interval_days': 1, 'weekdays': 0, 'month_day': 1, 'start_date': '2026-12-01', 'enabled': 1, 'notes': '',
    'created_at': t0, 'updated_at': t0,
  });
  await db.insert('reminder_times', {'reminder_id': id, 'minute': 510});
  await db.insert('medications', {'reminder_id': id, 'name': '維他命D', 'dosage': '1', 'unit': '顆', 'instructions': '飯後'});
  await db.insert('creature_bonds', {'creature': 'puff', 'affinity': 7, 'updated_at': t0});
  await db.execute('INSERT OR REPLACE INTO progress(key, value) VALUES(?, ?)', ['stardust', 123]);
  return id;
}

Future<Set<String>> tables(Database db) async =>
    (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'")).map((r) => r['name'] as String).toSet();

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.dispose());

  group('v3 -> v4 migration', () {
    test('keeps 1.2.0 data, adds the island tables and seeds them once', () async {
      var db = await env.open(3);
      final rid = await seedV3(db);
      final before = {
        for (final t in ['reminders', 'reminder_times', 'medications', 'creature_bonds', 'progress', 'categories'])
          t: await db.query(t, orderBy: 'rowid'),
      };
      await db.close();

      final r = await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir, target: 4);
      expect(r.ok, isTrue, reason: '${r.error}');
      db = r.db!;
      expect(await db.getVersion(), 4);
      expect(r.fromVersion, 3);
      // pre-upgrade copy in files/db_backups/
      expect(r.backupPath, isNotNull);
      expect(File(r.backupPath!).existsSync(), isTrue);
      expect(r.backupPath, startsWith(env.backupDir));

      for (final e in before.entries) {
        final now = await db.query(e.key, orderBy: 'rowid');
        if (e.key == 'creature_bonds') {
          expect(now.take(e.value.length), e.value, reason: 'old friendship rows are kept');
        } else {
          expect(now, e.value, reason: e.key);
        }
      }
      expect(await tables(db),
          containsAll(['notes', 'island_state', 'island_inventory', 'island_placements', 'creature_states']));
      final st = (await db.query('island_state')).single;
      expect(st['id'], 1);
      expect((jsonDecode(st['unlocked_zones_json'] as String) as List).toSet(),
          {'zone_1_1', 'zone_1_2', 'zone_2_1', 'zone_2_2'});
      expect(await db.query('creature_states'), hasLength(creatures.length));
      expect((await db.query('island_inventory')).map((e) => e['building_def_id']).toSet(), kIslandWelcomeGifts.toSet());
      expect((await db.query('reminders')).single['id'], rid);

      // backfill is idempotent: running it again changes nothing
      final snap = {for (final t in ['island_state', 'island_inventory', 'creature_states']) t: await db.query(t)};
      await backfillV4(db);
      for (final t in snap.keys) {
        expect(await db.query(t), snap[t], reason: t);
      }
      await db.close();
    });

    test('a failing v4 rolls back to an intact v3 and offers a read-only copy', () async {
      var db = await env.open(3);
      await seedV3(db);
      await db.close();
      final broken = [
        ...lumiMigrations.where((m) => m.version < 4),
        Migration(4, '1.3.0', 'broken', (txn) async {
          await txn.execute('CREATE TABLE notes(id INTEGER PRIMARY KEY)');
          throw StateError('disk full');
        }),
      ];
      final r = await openLumiDb(
          factory: env.factory, path: env.dbPath, backupDir: env.backupDir, target: 4, migrations: broken);
      expect(r.ok, isFalse);
      expect(r.readOnly, isNotNull, reason: 'safe mode keeps the data readable');
      expect((await r.readOnly!.query('reminders')).single['title'], '吃藥');
      await r.readOnly!.close();

      db = await env.open(3);
      expect(await db.getVersion(), 3);
      expect(await tables(db), isNot(contains('notes')), reason: 'the half-made table was rolled back');
      expect((await db.query('medications')).single['name'], '維他命D');
      await db.close();
      // and the real migration still succeeds afterwards
      db = await env.open(4);
      expect(await tables(db), contains('notes'));
      await db.close();
    });

    test('the migration code never drops or deletes anything', () {
      final src = File('lib/core/db.dart').readAsStringSync();
      expect(src, isNot(contains('deleteDatabase')));
      expect(RegExp(r'DROP\s+TABLE', caseSensitive: false).hasMatch(src), isFalse);
    });
  });

  group('星光手札', () {
    late Database db;
    late NotesRepo repo;
    late Clock clock;
    setUp(() async {
      db = await env.open(kDbVersion);
      clock = Clock(DateTime(2026, 12, 21, 9));
      repo = NotesRepo(db, clock: clock.call);
    });
    tearDown(() => db.close());

    Future<int> add(String title, String content,
        {String cat = 'idea', String color = 'cream', String? mood, bool pinned = false}) {
      clock.now = clock.now.add(const Duration(minutes: 1));
      return repo.save(Note(
          title: title, content: content, category: cat, colorTag: color, moodCreatureId: mood, isPinned: pinned));
    }

    test('save, edit, pin order, archive', () async {
      final a = await add('買花', '週末去市集買雛菊');
      final b = await add('讀書計畫', '每天讀二十頁', cat: 'study', color: 'lavender', mood: 'luna');
      final c = await add('', '只有內容的手札\n第二行', color: 'mint');
      expect((await repo.list()).map((n) => n.id), [c, b, a], reason: 'newest first');

      await repo.setPinned(a, true);
      expect((await repo.list()).first.id, a, reason: 'pinned first');

      final note = (await repo.byId(b))!;
      expect(note.colorTag, 'lavender');
      expect(note.moodCreatureId, 'luna');
      clock.now = clock.now.add(const Duration(hours: 1));
      await repo.save(note.copyWith(content: '每天讀三十頁'));
      final edited = (await repo.byId(b))!;
      expect(edited.content, '每天讀三十頁');
      expect(edited.createdAt, note.createdAt, reason: 'created time is kept');
      expect(edited.updatedAt, greaterThan(note.updatedAt));
      expect((await repo.byId(c))!.displayTitle, '只有內容的手札');

      await repo.setArchived(a, true);
      expect((await repo.list()).map((n) => n.id), isNot(contains(a)));
      expect((await repo.list(archived: true)).single.id, a);
      expect((await repo.byId(a))!.isPinned, isFalse, reason: 'archiving unpins');
      expect(await repo.count(), 2);
    });

    test('unknown colours and categories fall back instead of failing', () async {
      final id = await add('x', 'y', cat: 'nope', color: 'neon');
      final n = (await repo.byId(id))!;
      expect(n.category, 'idea');
      expect(n.colorTag, 'cream');
      expect(noteColors, hasLength(7));
    });

    test('full-text search: every term, Chinese substrings, filters', () async {
      await add('買花', '週末去市集買雛菊');
      await add('讀書計畫', '每天讀二十頁 數學', cat: 'study', mood: 'luna');
      await add('數學作業', '第三章習題', cat: 'study', mood: 'stella');
      expect((await repo.list(query: '數學')).map((n) => n.title).toSet(), {'讀書計畫', '數學作業'});
      expect((await repo.list(query: '數學  習題')).single.title, '數學作業');
      expect((await repo.list(query: '雛菊')).single.title, '買花');
      expect(await repo.list(query: '不存在'), isEmpty);
      expect((await repo.list(category: 'study')).length, 2);
      expect((await repo.list(creature: 'luna')).single.title, '讀書計畫');
    });

    test('search is parameterised: wildcards and SQL are plain text', () async {
      await add('打折', '全館 50% off');
      await add('一般', '沒有特價');
      expect((await repo.list(query: '50%')).single.title, '打折');
      expect(await repo.list(query: '%'), hasLength(1), reason: '% is a literal, not "match all"');
      expect(await repo.list(query: '_'), isEmpty);
      expect(await repo.list(query: "'; DROP TABLE notes; --"), isEmpty);
      expect(await repo.count(), 2, reason: 'table still there');
    });

    test('two-way link with a reminder', () async {
      final rid = await seedV3(db);
      final id = await add('藥要飯後吃', '記得配溫開水');
      await repo.link(id, rid);
      expect((await repo.byId(id))!.linkedReminderId, rid);
      expect((await repo.list(linkedReminderId: rid)).single.id, id, reason: 'reminder finds its notes');
      await repo.link(id, null);
      expect(await repo.list(linkedReminderId: rid), isEmpty);
    });

    test('delete removes only that note', () async {
      final a = await add('a', '1');
      final b = await add('b', '2');
      await repo.delete(a);
      expect((await repo.list()).single.id, b);
    });
  });

  group('backup', () {
    test('v4 backup carries notes and the island; v3 backups get an island on import', () async {
      final db = await env.open(kDbVersion);
      final prefs = await testPrefs();
      final repo = NotesRepo(db);
      await repo.save(const Note(title: '願望清單', content: '去看極光', category: 'wish', colorTag: 'blue'));
      await db.insert('island_placements',
          {'building_def_id': 'starry_fountain', 'grid_x': 20, 'grid_y': 20, 'is_flipped': 1, 'placed_at': t0});
      await db.update('island_state', {'unlocked_zones_json': jsonEncode(['zone_0_1', 'zone_1_1', 'zone_1_2', 'zone_2_1', 'zone_2_2'])});

      final data = jsonDecode(encodeBackup(await exportData(db, prefs))) as Map<String, dynamic>;
      final t = data['tables'] as Map<String, dynamic>;
      for (final name in ['notes', 'island_state', 'island_inventory', 'island_placements', 'creature_states']) {
        expect(t[name], isA<List>(), reason: name);
      }
      expect(data['db_schema'], kDbVersion);

      // wipe-and-restore: everything comes back
      await db.delete('notes');
      await db.delete('island_placements');
      await importData(db, prefs, data);
      expect((await repo.list()).single.content, '去看極光');
      final p = (await db.query('island_placements')).single;
      expect([p['grid_x'], p['grid_y'], p['is_flipped']], [20, 20, 1]);
      expect((await db.query('island_state')).single['unlocked_zones_json'], contains('zone_0_1'));

      // an older (1.2.0, schema 3) backup has no island or notes tables
      final oldTables = Map<String, dynamic>.from(t);
      for (final name in ['notes', 'island_state', 'island_inventory', 'island_placements', 'creature_states']) {
        oldTables.remove(name);
      }
      final old = Map<String, dynamic>.from(data)
        ..['db_schema'] = 3
        ..['tables'] = oldTables;
      await importData(db, prefs, old);
      expect(await repo.list(), isEmpty);
      expect(await db.query('island_state'), hasLength(1), reason: 'backfilled');
      expect(await db.query('creature_states'), hasLength(creatures.length));
      expect(await db.query('island_inventory'), hasLength(kIslandWelcomeGifts.length));
      await db.close();
    });

    test('a backup from a newer schema is refused and nothing changes', () async {
      final db = await env.open(kDbVersion);
      final prefs = await testPrefs();
      await NotesRepo(db).save(const Note(title: '留著'));
      final data = await exportData(db, prefs);
      data['db_schema'] = kDbVersion + 1;
      await expectLater(importData(db, prefs, data), throwsA(isA<BackupError>()));
      expect((await NotesRepo(db).list()).single.title, '留著');
      await db.close();
    });
  });
}
