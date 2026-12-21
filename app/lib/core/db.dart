import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Current database schema version. Bump it only together with a new entry in
/// [lumiMigrations]; never edit or remove an old migration.
const kDbVersion = 3;
const kDbFile = 'lumi.db';

typedef MigrationStep = Future<void> Function(DatabaseExecutor db);

class Migration {
  final int version;
  final String release;
  final String summary;
  final MigrationStep up;
  const Migration(this.version, this.release, this.summary, this.up);
}

/// The full schema history. A fresh install runs every step from 0, so the
/// upgrade path is exercised by every single install, not only by updates.
final lumiMigrations = <Migration>[
  const Migration(1, '1.0.0', '星光委託所：提醒、時間、分類、藥物資訊、完成紀錄', _v1),
  const Migration(2, '1.1.0', '通知方式、音效、延後提醒、藥物庫存與服藥紀錄', _v2),
  const Migration(3, '1.2.0', '陪伴角色、星光收藏與成就', _v3),
];

const builtinCategories = <List<Object>>[
  // key, name, icon, color
  ['med', '藥物提醒', 'pill', 0xFFF6D3E1],
  ['water', '喝水提醒', 'water', 0xFFD3E5F6],
  ['meal', '飲食提醒', 'meal', 0xFFF6D6C6],
  ['exercise', '運動提醒', 'run', 0xFFD5EBD9],
  ['sleep', '睡眠提醒', 'moon', 0xFFDCD0F4],
  ['care', '保養提醒', 'spa', 0xFFF7DDE9],
  ['study', '學習提醒', 'book', 0xFFF8E7B4],
  ['work', '工作提醒', 'work', 0xFFE2DCF2],
  ['important', '重要事項', 'star', 0xFFFBE3A6],
  ['custom', '自訂分類', 'letter', 0xFFEDE6F6],
];

/// Which creature keeps you company for each built-in category.
const categoryCompanion = <String, String>{
  'med': 'fluff',
  'water': 'misty',
  'meal': 'mushie',
  'exercise': 'puff',
  'sleep': 'luna',
  'care': 'fluff',
  'study': 'stella',
  'work': 'stella',
  'important': 'stella',
  'custom': 'puff',
};

Future<void> _v1(DatabaseExecutor db) async {
  await db.execute('CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT)');
  await db.execute('''CREATE TABLE categories(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    key TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    icon TEXT NOT NULL,
    color INTEGER NOT NULL,
    builtin INTEGER NOT NULL DEFAULT 0,
    sort INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE reminders(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    uid TEXT NOT NULL UNIQUE,
    title TEXT NOT NULL,
    description TEXT,
    category_id INTEGER NOT NULL REFERENCES categories(id),
    icon TEXT NOT NULL DEFAULT 'star',
    repeat TEXT NOT NULL DEFAULT 'daily',
    interval_days INTEGER NOT NULL DEFAULT 2,
    weekdays INTEGER NOT NULL DEFAULT 0,
    month_day INTEGER NOT NULL DEFAULT 1,
    start_date TEXT NOT NULL,
    end_date TEXT,
    enabled INTEGER NOT NULL DEFAULT 1,
    notes TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER)''');
  await db.execute('''CREATE TABLE reminder_times(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    reminder_id INTEGER NOT NULL REFERENCES reminders(id),
    minute INTEGER NOT NULL,
    UNIQUE(reminder_id, minute))''');
  await db.execute('''CREATE TABLE medications(
    reminder_id INTEGER PRIMARY KEY REFERENCES reminders(id),
    name TEXT NOT NULL,
    dosage TEXT,
    unit TEXT,
    instructions TEXT)''');
  await db.execute('''CREATE TABLE reminder_logs(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    reminder_id INTEGER NOT NULL REFERENCES reminders(id),
    occurrence TEXT NOT NULL,
    status TEXT NOT NULL,
    acted_at INTEGER NOT NULL,
    UNIQUE(reminder_id, occurrence))''');
  await db.execute('CREATE INDEX idx_logs_occurrence ON reminder_logs(occurrence)');
  final now = DateTime.now().millisecondsSinceEpoch;
  for (var i = 0; i < builtinCategories.length; i++) {
    final c = builtinCategories[i];
    await db.insert('categories', {
      'key': c[0], 'name': c[1], 'icon': c[2], 'color': c[3], 'builtin': 1, 'sort': i, 'created_at': now, //
    });
  }
}

Future<void> _v2(DatabaseExecutor db) async {
  await db.execute("ALTER TABLE reminders ADD COLUMN notify_style TEXT NOT NULL DEFAULT 'sound_vibrate'");
  await db.execute("ALTER TABLE reminders ADD COLUMN sound TEXT NOT NULL DEFAULT 'chime'");
  await db.execute('ALTER TABLE reminders ADD COLUMN snooze_minutes INTEGER NOT NULL DEFAULT 10');
  await db.execute('ALTER TABLE reminder_logs ADD COLUMN snooze_until INTEGER');
  await db.execute('ALTER TABLE medications ADD COLUMN stock INTEGER');
  await db.execute('''CREATE TABLE med_intakes(
    log_id INTEGER PRIMARY KEY REFERENCES reminder_logs(id),
    name TEXT NOT NULL,
    dosage TEXT,
    unit TEXT,
    taken_at INTEGER NOT NULL)''');
  await backfillV2(db);
}

/// Medication intake records for every medication dose already marked done.
Future<void> backfillV2(DatabaseExecutor db) => db.execute('''INSERT OR IGNORE INTO med_intakes(log_id, name, dosage, unit, taken_at)
    SELECT l.id, m.name, m.dosage, m.unit, l.acted_at
    FROM reminder_logs l JOIN medications m ON m.reminder_id = l.reminder_id
    WHERE l.status = 'done' ''');

Future<void> _v3(DatabaseExecutor db) async {
  await db.execute("ALTER TABLE reminders ADD COLUMN companion TEXT NOT NULL DEFAULT 'puff'");
  await db.execute('''CREATE TABLE creature_bonds(
    creature TEXT PRIMARY KEY,
    affinity INTEGER NOT NULL DEFAULT 0,
    updated_at INTEGER NOT NULL)''');
  await db.execute('CREATE TABLE achievements(key TEXT PRIMARY KEY, unlocked_at INTEGER NOT NULL)');
  await db.execute('CREATE TABLE progress(key TEXT PRIMARY KEY, value INTEGER NOT NULL)');
  await backfillV3(db);
}

/// Gives existing reminders a companion and credits stardust / friendship for
/// everything already completed, so no earned progress is lost.
Future<void> backfillV3(DatabaseExecutor db) async {
  final cases = categoryCompanion.entries.map((e) => "WHEN '${e.key}' THEN '${e.value}'").join(' ');
  await db.execute('''UPDATE reminders SET companion = CASE
      (SELECT key FROM categories c WHERE c.id = reminders.category_id) $cases ELSE companion END
      WHERE companion = 'puff' ''');
  await db.execute('''INSERT OR REPLACE INTO progress(key, value)
      SELECT 'stardust', MAX(COALESCE((SELECT value FROM progress WHERE key = 'stardust'), 0), COUNT(*) * 10)
      FROM reminder_logs WHERE status = 'done' ''');
  final now = DateTime.now().millisecondsSinceEpoch;
  await db.execute('''INSERT OR IGNORE INTO creature_bonds(creature, affinity, updated_at)
      SELECT r.companion, COUNT(*), $now FROM reminder_logs l JOIN reminders r ON r.id = l.reminder_id
      WHERE l.status = 'done' GROUP BY r.companion''');
}

Future<void> runMigrations(DatabaseExecutor db, int from, int to, List<Migration> migrations) async {
  final steps = migrations.where((m) => m.version > from && m.version <= to).toList()
    ..sort((a, b) => a.version.compareTo(b.version));
  if (steps.isEmpty || steps.last.version != to) {
    throw StateError('No migration path from v$from to v$to');
  }
  for (final m in steps) {
    await m.up(db);
    await db.insert('meta', {'key': 'migrated_v${m.version}', 'value': DateTime.now().toIso8601String()},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

class DowngradeRefused implements Exception {
  final int from, to;
  DowngradeRefused(this.from, this.to);
  @override
  String toString() => '資料庫版本 v$from 比這個 App 支援的 v$to 新，為了保護資料不會降級。';
}

class DbOpenResult {
  final Database? db;
  final Object? error;
  final int fromVersion;
  final String? backupPath;

  /// When the upgrade failed: the untouched old database, opened read-only so
  /// the user can still export a backup.
  final Database? readOnly;

  const DbOpenResult({this.db, this.error, this.fromVersion = 0, this.backupPath, this.readOnly});
  bool get ok => db != null;
}

/// Opens (and if needed upgrades) the LUMI database without ever deleting it.
///
/// * Before an upgrade the database file is copied to [backupDir].
/// * Each migration runs inside sqflite's open transaction: if any step throws,
///   everything rolls back and the file stays at its old version.
/// * A downgrade (older app on newer data) is refused, never "fixed" by a wipe.
Future<DbOpenResult> openLumiDb({
  required DatabaseFactory factory,
  required String path,
  required String backupDir,
  int target = kDbVersion,
  List<Migration>? migrations,
}) async {
  final migs = migrations ?? lumiMigrations;
  var from = 0;
  String? backup;
  try {
    if (await factory.databaseExists(path)) {
      final peek = await factory.openDatabase(path, options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
      from = await peek.getVersion();
      await peek.close();
      if (from > 0 && from < target) backup = await backupDbFile(path, backupDir, 'v$from-before-v$target');
    }
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: target,
        singleInstance: false,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, v) => runMigrations(db, 0, v, migs),
        onUpgrade: (db, o, n) => runMigrations(db, o, n, migs),
        onDowngrade: (db, o, n) => throw DowngradeRefused(o, n),
      ),
    );
    return DbOpenResult(db: db, fromVersion: from, backupPath: backup);
  } catch (e) {
    Database? ro;
    try {
      if (await factory.databaseExists(path)) {
        ro = await factory.openDatabase(path, options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
      }
    } catch (_) {}
    return DbOpenResult(error: e, fromVersion: from, backupPath: backup, readOnly: ro);
  }
}

/// Copies the database (and its journal files) aside; keeps the newest 5.
Future<String> backupDbFile(String path, String backupDir, String tag) async {
  final dir = Directory(backupDir);
  await dir.create(recursive: true);
  final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
  final dest = p.join(backupDir, 'lumi-$tag-$stamp.db');
  await File(path).copy(dest);
  for (final ext in ['-wal', '-shm', '-journal']) {
    final f = File('$path$ext');
    if (await f.exists()) await f.copy('$dest$ext');
  }
  final olds = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.db')).toList()
    ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
  for (final f in olds.skip(5)) {
    for (final ext in ['', '-wal', '-shm', '-journal']) {
      final x = File('${f.path}$ext');
      if (x.existsSync()) x.deleteSync();
    }
  }
  return dest;
}
