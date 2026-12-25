import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'backup_code.dart';
import 'db.dart';
import 'models.dart';
import 'prefs.dart';
import 'undo_store.dart';
import 'version.dart';

/// Tables in parent -> child order (insert order; deletes run in reverse).
const backupTables = [
  'categories',
  'reminders',
  'reminder_times',
  'medications',
  'reminder_logs',
  'med_intakes',
  'creature_bonds',
  'achievements',
  'progress',
  'notes',
  'island_state',
  'island_inventory',
  'island_placements',
  'creature_states',
  'stored_levels',
  'resources',
  'goods',
  'workshop_jobs',
  'academy_orders',
  'island_finds',
  'island_gifts',
  'letters',
  'stations',
  'economy_state',
  'island_blueprints',
  'minigame_records',
  'friend_drops',
  'island_terrain',
  'island_paths',
  'island_styles',
  'bond_rewards',
  'friend_keepsakes',
  'festival_log',
  'festival_recipes',
  'festival_souvenirs',
  'share_profile',
  'visited_islands',
  'visit_hearts',
  'shop_keepers',
  'cozy_trinkets',
  'cozy_unlocks',
  'room_items',
  'friend_outfits',
  'visitor_wishes',
];

/// The data is in, but something after it did not work.
class BackupPartly extends BackupError {
  BackupPartly(super.message);
}

class BackupError implements Exception {
  final String message;
  BackupError(this.message);
  @override
  String toString() => message;
}

Future<Set<String>> _tables(DatabaseExecutor db) async =>
    (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'")).map((r) => r['name'] as String).toSet();

Future<Set<String>> _columns(DatabaseExecutor db, String table) async =>
    (await db.rawQuery('PRAGMA table_info($table)')).map((r) => r['name'] as String).toSet();

/// Everything the user owns, as one JSON document.
Future<Map<String, Object?>> exportData(Database db, Prefs prefs, {DateTime? now}) async {
  final have = await _tables(db);
  final data = <String, Object?>{
    'format': 'lumi-backup',
    'format_version': 2,
    'app_version': kAppVersion,
    'build': kBuildNumber,
    'db_schema': await db.getVersion(),
    'exported_at': (now ?? DateTime.now()).toIso8601String(),
    'prefs': prefs.exportAll(),
    'tables': {
      for (final t in backupTables)
        if (have.contains(t)) t: await db.query(t),
    },
  };
  return data..['checksum'] = checksumOf(data);
}

String encodeBackup(Map<String, Object?> data) => const JsonEncoder.withIndent(' ').convert(data);

/// Replaces the user's data with a backup, in one transaction: if anything
/// fails nothing changes. Backups from older versions are accepted (missing
/// columns take their defaults, then the same backfills as the migrations
/// run); backups from a newer schema are refused.
Future<void> importData(Database db, Prefs prefs, Map<String, dynamic> data) async {
  if (data['format'] != 'lumi-backup' || data['tables'] is! Map) throw BackupError('這不是 LUMI 的備份檔');
  final schema = (data['db_schema'] as num?)?.toInt() ?? 0;
  if (schema < 1) throw BackupError('備份檔缺少資料版本');
  if (schema > kDbVersion) throw BackupError('這份備份來自較新版本的 LUMI，請先更新 App 再匯入');
  final tables = (data['tables'] as Map).cast<String, dynamic>();
  if (tables['categories'] is! List || tables['reminders'] is! List) throw BackupError('備份檔內容不完整');
  // a table that is there but unreadable must not count as "empty"
  for (final t in backupTables) {
    final rows = tables[t];
    if (tables.containsKey(t) && (rows is! List || rows.any((r) => r is! Map))) throw BackupError('備份檔內容不完整');
  }

  // made before the island grew, and restored on a large one
  final largeHere = await db.getVersion() >= 9, smallIsland = schema < 9 && largeHere;
  await db.transaction((txn) async {
    final have = await _tables(txn);
    for (final t in backupTables.reversed) {
      if (have.contains(t)) await txn.delete(t);
    }
    for (final t in backupTables) {
      final rows = tables[t];
      if (!have.contains(t) || rows is! List) continue;
      final cols = await _columns(txn, t);
      for (final row in rows.cast<Map<String, dynamic>>()) {
        await txn.insert(t, {
          for (final e in row.entries)
            if (cols.contains(e.key)) e.key: smallIsland && e.key == 'cell' ? cellV9((e.value as num).toInt()) : e.value,
        });
      }
    }
    // Make sure every built-in category exists even in a hand-edited file.
    final keys = (await txn.query('categories', columns: ['key'])).map((r) => r['key']).toSet();
    for (var i = 0; i < builtinCategories.length; i++) {
      final c = builtinCategories[i];
      if (keys.contains(c[0])) continue;
      await txn.insert('categories', {
        'key': c[0], 'name': c[1], 'icon': c[2], 'color': c[3], 'builtin': 1, 'sort': i, //
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    }
    if (schema < 2) await backfillV2(txn);
    if (schema < 3) await backfillV3(txn);
    // Backups made with the first six friends: hand everything over.
    await adoptFriends(txn);
    // v1-v3 backups have no island: seed it (idempotent, keeps imported rows).
    // A large backup that lacks something is completed on the large island.
    if (largeHere && !smallIsland) {
      await seedIslandV9(txn);
    } else {
      await backfillV4(txn);
    }
    // Backups up to 1.3.0 have no economy yet.
    await backfillV5(txn);
    // Made on the small island: everything moves to its place on the large one.
    if (smallIsland) await moveToTheMiddle(txn);
    await _checkReadable(txn);
  });
  // notes and reminders were replaced: their extras go with them, the backup brings its own
  await prefs.clearNoteData();
  await prefs.clearReminderData();
  final pr = data['prefs'];
  if (pr is Map) {
    try {
      await prefs.importAll(pr.cast<String, dynamic>());
    } catch (_) {
      throw BackupPartly('資料已經匯入，但個人設定沒有套用，請到設定頁看一下');
    }
  }
}

/// Reads back, inside the import's transaction, what the app could not start
/// without; anything unreadable undoes the whole import.
Future<void> _checkReadable(DatabaseExecutor txn) async {
  final have = await _tables(txn);
  if (have.contains('island_state')) {
    for (final r in await txn.query('island_state', columns: ['unlocked_zones_json'])) {
      try {
        (jsonDecode(r['unlocked_zones_json'] as String) as List).cast<String>().toList();
      } catch (_) {
        throw BackupError('備份裡的空島資料讀不出來，沒有匯入任何東西');
      }
    }
  }
  // an unknown sound or alert style would leave a reminder silent
  await txn.rawUpdate('UPDATE reminders SET sound = ? WHERE sound NOT IN (${List.filled(notifySounds.length, '?').join(',')})',
      ['chime', ...notifySounds.keys]);
  await txn.rawUpdate('UPDATE reminders SET notify_style = ? WHERE notify_style NOT IN (${List.filled(notifyStyles.length, '?').join(',')})',
      ['sound_vibrate', ...notifyStyles.keys]);
}

/// The web version has no folder for this; there the user exports by hand.
bool get snapshotsPossible => !kIsWeb;

/// Daily automatic snapshot inside the app's private storage (also covered
/// by Android Auto Backup). Keeps the newest [keep] files.
Future<String?> autoSnapshot(Database db, Prefs prefs, String dir, {DateTime? now, int keep = 7}) async {
  final n = now ?? DateTime.now();
  final today = ymd(n);
  if (!snapshotsPossible) return null;
  if (prefs.lastAutoBackup == today) return null;
  final path = await writeSnapshot(db, prefs, dir, 'auto-$today', keep: keep);
  await prefs.setLastAutoBackup(today);
  return path;
}

/// Snapshots are kept by kind (the text before the last '-' group of digits), so
/// that several imports never push out the daily copies.
String _kind(String path) => p.basename(path).startsWith('before-import-') ? 'before-import' : 'auto';

Future<String> writeSnapshot(Database db, Prefs prefs, String dir, String name, {int keep = 7}) async {
  if (!snapshotsPossible) return '';
  return _writeFile(dir, name, encodeBackup(await exportData(db, prefs)), keep: keep);
}

Future<String> _writeFile(String dir, String name, String content, {required int keep}) async {
  final d = Directory(dir);
  await d.create(recursive: true);
  final f = File(p.join(dir, '$name.json'));
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString(content, flush: true);
  await tmp.rename(f.path);
  for (final x in listSnapshots(dir).where((x) => _kind(x.path) == _kind(f.path)).skip(keep)) {
    x.deleteSync();
  }
  return f.path;
}

/// Newest first; the time in the name breaks ties.
List<File> listSnapshots(String dir) {
  if (!snapshotsPossible) return [];
  final d = Directory(dir);
  if (!d.existsSync()) return [];
  return d.listSync().whereType<File>().where((x) => x.path.endsWith('.json')).toList()
    ..sort((a, b) {
      final t = b.statSync().modified.compareTo(a.statSync().modified);
      return t != 0 ? t : b.path.compareTo(a.path);
    });
}

/// The phone keeps the copies from before an import next to the daily ones.
class FileUndoStore implements UndoStore {
  FileUndoStore(this.dir);
  final String dir;

  List<File> get _files => listSnapshots(dir).where((x) => _kind(x.path) == 'before-import').toList()
    ..sort((a, b) => b.path.compareTo(a.path));

  @override
  Future<String?> read() async => _files.isEmpty ? null : _files.first.readAsString();

  @override
  Future<void> write(String json) async {
    final last = _files.isEmpty ? 0 : int.tryParse(p.basenameWithoutExtension(_files.first.path).split('-').last) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _writeFile(dir, 'before-import-${now > last ? now : last + 1}', json, keep: 3);
  }

  @override
  Future<void> discard() async {
    if (_files.isNotEmpty) _files.first.deleteSync();
  }
}
