import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../data.dart' show heirOf;
import 'land.dart';

/// Current database schema version. Bump it only together with a new entry in
/// [lumiMigrations]; never edit or remove an old migration.
const kDbVersion = 11;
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
  const Migration(4, '1.3.0', '星光手札、雲海空島（區域、建築收藏、擺放）、毛球空島狀態', _v4),
  const Migration(5, '1.4.0', '中度經營：四種資源、建築等級、工坊、訂單、駐點、驚喜掉落、漂浮信箱、學院等級', _v5),
  Migration(6, '1.4.0', '空島藍圖（三組擺設快照）與小遊戲紀錄', _v6),
  Migration(7, '1.4.0', '毛球每幾分鐘掉落的星光與素材', _v7),
  Migration(8, '1.4.0', '地形與臺地、步道層、主題系列、開局小廣場', _v8),
  Migration(9, '1.4.0', '空島擴大成 26 區的圓形浮島，舊島整塊移到中央', _v9),
  Migration(10, '1.5.0', '好感小擺飾、四季節慶與分享碼訪友的資料表', _v10),
  Migration(11, '1.6.0', '小店長、市集收藏、迷你小窩、穿搭與小願望的資料表', _v11),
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
  'med': 'nimo',
  'water': 'chichiro',
  'meal': 'puffy',
  'exercise': 'milulu',
  'sleep': 'yulian',
  'care': 'doris',
  'study': 'noah',
  'work': 'lumia',
  'important': 'fiona',
  'custom': 'vera',
};

/// Frozen: what migration v3 wrote when it shipped in 1.2.0. Never edit.
const _v3Companion = <String, String>{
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
  // Only placeholders are joined here; every value travels as an argument.
  final cases = List.filled(_v3Companion.length, 'WHEN ? THEN ?').join(' ');
  await db.execute('''UPDATE reminders SET companion = CASE
      (SELECT key FROM categories c WHERE c.id = reminders.category_id) $cases ELSE companion END
      WHERE companion = 'puff' ''', [for (final e in _v3Companion.entries) ...[e.key, e.value]]);
  await db.execute('''INSERT OR REPLACE INTO progress(key, value)
      SELECT 'stardust', MAX(COALESCE((SELECT value FROM progress WHERE key = 'stardust'), 0), COUNT(*) * 10)
      FROM reminder_logs WHERE status = 'done' ''');
  await db.execute('''INSERT OR IGNORE INTO creature_bonds(creature, affinity, updated_at)
      SELECT r.companion, COUNT(*), ? FROM reminder_logs l JOIN reminders r ON r.id = l.reminder_id
      WHERE l.status = 'done' GROUP BY r.companion''', [DateTime.now().millisecondsSinceEpoch]);
}

/// Frozen with migration v4: the island of databases 4 to 8 was 48 x 48 cells, 4 x 4
/// zones, and began with its 24 x 24 heart. Migration v9 moves all of it.
const kStartZones = ['zone_1_1', 'zone_1_2', 'zone_2_1', 'zone_2_2'];
const kIslandSize = 48;

/// Where each creature first appears on the island (inside the open zones).
const creatureHomeCells = <String, List<int>>{
  'doris': [20, 22],
  'fiona': [25, 17],
  'yulian': [29, 21],
  'puffy': [17, 28],
  'nimo': [24, 29],
  'chichiro': [31, 27],
  'lumia': [22, 18],
  'noah': [28, 24],
  'milulu': [20, 26],
  'vera': [27, 30],
};

Future<void> _v4(DatabaseExecutor db) async {
  await db.execute('''CREATE TABLE notes(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL DEFAULT '',
    content TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL DEFAULT 'idea',
    color_tag TEXT NOT NULL DEFAULT 'cream',
    mood_creature_id TEXT,
    linked_reminder_id INTEGER REFERENCES reminders(id) ON DELETE SET NULL,
    is_pinned INTEGER NOT NULL DEFAULT 0,
    is_archived INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL)''');
  await db.execute('CREATE INDEX idx_notes_list ON notes(is_archived, is_pinned, updated_at)');
  await db.execute('CREATE INDEX idx_notes_reminder ON notes(linked_reminder_id)');
  await db.execute('''CREATE TABLE island_state(
    id INTEGER PRIMARY KEY CHECK (id = 1),
    map_width INTEGER NOT NULL DEFAULT 48,
    map_height INTEGER NOT NULL DEFAULT 48,
    unlocked_zones_json TEXT NOT NULL DEFAULT '[]',
    active_companion_id TEXT NOT NULL DEFAULT 'puff',
    camera_x REAL NOT NULL DEFAULT 24,
    camera_y REAL NOT NULL DEFAULT 24,
    camera_zoom REAL NOT NULL DEFAULT 1.0,
    updated_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE island_inventory(
    building_def_id TEXT PRIMARY KEY,
    owned_count INTEGER NOT NULL DEFAULT 0 CHECK (owned_count >= 0),
    unlocked_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE island_placements(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    building_def_id TEXT NOT NULL,
    grid_x INTEGER NOT NULL CHECK (grid_x >= 0 AND grid_x < 48),
    grid_y INTEGER NOT NULL CHECK (grid_y >= 0 AND grid_y < 48),
    is_flipped INTEGER NOT NULL DEFAULT 0,
    placed_at INTEGER NOT NULL)''');
  await db.execute('CREATE INDEX idx_placements_cell ON island_placements(grid_x, grid_y)');
  await db.execute('''CREATE TABLE creature_states(
    creature_id TEXT PRIMARY KEY,
    grid_x INTEGER NOT NULL,
    grid_y INTEGER NOT NULL,
    state TEXT NOT NULL DEFAULT 'idle',
    interact_count_today INTEGER NOT NULL DEFAULT 0,
    last_interacted_at INTEGER)''');
  await backfillV4(db);
}

/// Seeds the island for databases (or backups) that predate it. Idempotent:
/// an existing island, inventory or creature position is never touched.
Future<void> backfillV4(DatabaseExecutor db) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  await db.execute(
      'INSERT OR IGNORE INTO island_state(id, map_width, map_height, unlocked_zones_json, active_companion_id, '
      'camera_x, camera_y, camera_zoom, updated_at) VALUES(1, ?, ?, ?, ?, ?, ?, ?, ?)',
      [kIslandSize, kIslandSize, jsonEncode(kStartZones), 'doris', 24.0, 24.0, 1.0, now]);
  for (final e in creatureHomeCells.entries) {
    await db.execute(
        'INSERT OR IGNORE INTO creature_states(creature_id, grid_x, grid_y, state, interact_count_today) '
        'VALUES(?, ?, ?, ?, 0)',
        [e.key, e.value[0], e.value[1], 'idle']);
  }
  // Welcome gift so a brand-new island is never empty. INSERT OR IGNORE: an
  // existing collection row (even one the user already placed) is untouched,
  // and inventory rows are never deleted, so the gift is given exactly once.
  for (final id in kIslandWelcomeGifts) {
    await db.execute(
        'INSERT OR IGNORE INTO island_inventory(building_def_id, owned_count, unlocked_at) VALUES(?, 1, ?)', [id, now]);
  }
}

/// The same repair for the large island (database 9): whatever is missing is put
/// on land that is open, never under the clouds. Rows that exist are never
/// touched, and [backfillV4] stays as it is because migration v4 runs it.
Future<void> seedIslandV9(DatabaseExecutor db) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  final heart = [for (final z in kStartZones) _zoneV9(z)]..sort();
  // If the list of open squares itself is gone, the squares on which something
  // or somebody stands are opened too, so that nothing is left under the clouds.
  final used = {
    ...heart,
    for (final table in const ['island_placements', 'creature_states'])
      for (final r in await db.query(table, columns: ['grid_x', 'grid_y']))
        if (zoneNames.containsKey(zoneOfCell(r['grid_x'] as int, r['grid_y'] as int))) zoneOfCell(r['grid_x'] as int, r['grid_y'] as int),
  }.toList()..sort();
  await db.execute(
      'INSERT OR IGNORE INTO island_state(id, map_width, map_height, unlocked_zones_json, active_companion_id, '
      'camera_x, camera_y, camera_zoom, updated_at) VALUES(1, ?, ?, ?, ?, ?, ?, ?, ?)',
      [kGrid, kGrid, jsonEncode(used), 'doris', kGrid / 2, kGrid / 2, 1.0, now]);
  final have = {for (final r in await db.query('creature_states', columns: ['creature_id'])) r['creature_id']};
  final missing = [for (final e in creatureHomeCells.entries) if (!have.contains(e.key)) e];
  if (missing.isNotEmpty) {
    final st = (await db.query('island_state', columns: ['unlocked_zones_json'], where: 'id = ?', whereArgs: [1])).single;
    var open = {
      for (final z in jsonDecode(st['unlocked_zones_json'] as String) as List)
        if (z is String && zoneNames.containsKey(z)) z,
    };
    if (open.isEmpty) open = heart.toSet();
    final taken = <(int, int)>{
      for (final r in await db.query('creature_states', columns: ['grid_x', 'grid_y'])) (r['grid_x'] as int, r['grid_y'] as int),
      // no building is larger than 4 x 4 cells, so this keeps clear of all of them
      for (final r in await db.query('island_placements', columns: ['grid_x', 'grid_y']))
        for (var dy = 0; dy < 4; dy++)
          for (var dx = 0; dx < 4; dx++) ((r['grid_x'] as int) + dx, (r['grid_y'] as int) + dy),
      for (final r in await db.query('island_terrain', columns: ['cell'], where: 'terrain_type = ?', whereArgs: ['water']))
        ((r['cell'] as int) % kGrid, (r['cell'] as int) ~/ kGrid),
    };
    // every cell of the open squares, the middle of each square first
    final cells = [
      for (final z in open.toList()..sort())
        for (var dy = 0; dy < kZoneCells; dy++)
          for (var dx = 0; dx < kZoneCells; dx++)
            (zoneXY(z).zx * kZoneCells + (dx + kZoneCells ~/ 2) % kZoneCells, zoneXY(z).zy * kZoneCells + (dy + kZoneCells ~/ 2) % kZoneCells),
    ];
    for (final e in missing) {
      final home = (e.value[0] + _by, e.value[1] + _by);
      final spot = open.contains(zoneOfCell(home.$1, home.$2)) && !taken.contains(home)
          ? home
          : cells.firstWhere((c) => !taken.contains(c), orElse: () => cells.first);
      taken.add(spot);
      await db.execute(
          'INSERT OR IGNORE INTO creature_states(creature_id, grid_x, grid_y, state, interact_count_today) '
          'VALUES(?, ?, ?, ?, 0)',
          [e.key, spot.$1, spot.$2, 'idle']);
    }
  }
  for (final id in kIslandWelcomeGifts) {
    await db.execute(
        'INSERT OR IGNORE INTO island_inventory(building_def_id, owned_count, unlocked_at) VALUES(?, 1, ?)', [id, now]);
  }
}

/// v1.4.0 light management. Only adds tables and columns; every older row stays
/// exactly as it was (see test/v5_migration_test.dart).
Future<void> _v5(DatabaseExecutor db) async {
  await db.execute('ALTER TABLE island_placements ADD COLUMN level INTEGER NOT NULL DEFAULT 1');
  await db.execute('ALTER TABLE island_placements ADD COLUMN last_collected_at INTEGER');
  // Levels of buildings that were put back into the collection.
  await db.execute('''CREATE TABLE stored_levels(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    building_def_id TEXT NOT NULL,
    level INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE resources(
    key TEXT PRIMARY KEY,
    amount INTEGER NOT NULL DEFAULT 0 CHECK (amount >= 0))''');
  await db.execute('''CREATE TABLE goods(
    recipe_id TEXT PRIMARY KEY,
    amount INTEGER NOT NULL DEFAULT 0 CHECK (amount >= 0))''');
  await db.execute('''CREATE TABLE workshop_jobs(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    recipe_id TEXT NOT NULL,
    started_at INTEGER NOT NULL,
    ready_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE academy_orders(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    kind TEXT NOT NULL,
    customer TEXT NOT NULL,
    wants_json TEXT NOT NULL,
    starlight INTEGER NOT NULL,
    xp INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    delivered_at INTEGER)''');
  await db.execute('''CREATE TABLE island_finds(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    res TEXT NOT NULL,
    amount INTEGER NOT NULL,
    rare INTEGER NOT NULL DEFAULT 0,
    grid_x INTEGER NOT NULL,
    grid_y INTEGER NOT NULL,
    spawned_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE island_gifts(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    kind TEXT NOT NULL,
    creature_id TEXT NOT NULL,
    bundle_json TEXT NOT NULL,
    event INTEGER,
    arrived_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE letters(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    kind TEXT NOT NULL,
    letter INTEGER,
    bundle_json TEXT NOT NULL DEFAULT '{}',
    order_id INTEGER REFERENCES academy_orders(id) ON DELETE SET NULL,
    arrived_at INTEGER NOT NULL,
    opened_at INTEGER)''');
  await db.execute('''CREATE TABLE stations(
    creature_id TEXT PRIMARY KEY,
    since INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE economy_state(
    key TEXT PRIMARY KEY,
    value INTEGER NOT NULL)''');
  await backfillV5(db);
}

/// Starts the economy for databases (or backups) that predate it. Idempotent:
/// existing stocks, levels, orders and letters are never touched.
Future<void> backfillV5(DatabaseExecutor db) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final r in const ['dew', 'cloud', 'shard']) {
    await db.execute('INSERT OR IGNORE INTO resources(key, amount) VALUES(?, 0)', [r]);
  }
  // Buildings placed long ago start producing from now on, not from 1970.
  await db.execute('UPDATE island_placements SET last_collected_at = ? WHERE last_collected_at IS NULL', [now]);
  final seed = now & 0x3fffffff;
  for (final e in {'seed': seed, 'beat_find': now, 'beat_gift': now, 'beat_mail': now, 'board_due': 0, 'next_letter': 0, 'xp': 0, 'xp_stardust': 0}.entries) {
    await db.execute('INSERT OR IGNORE INTO economy_state(key, value) VALUES(?, ?)', [e.key, e.value]);
  }
  // Starlight earned by real-life care already counts towards the academy level.
}

/// Three named snapshots of the island (slot 0 keeps the layout from before the
/// last switch) and the mini-game records. Adds two tables, touches nothing else.
Future<void> _v6(DatabaseExecutor db) async {
  await db.execute('''CREATE TABLE island_blueprints(
    slot INTEGER PRIMARY KEY CHECK (slot BETWEEN 0 AND 3),
    name TEXT NOT NULL,
    layout_json TEXT NOT NULL,
    saved_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE minigame_records(
    game TEXT PRIMARY KEY,
    plays INTEGER NOT NULL DEFAULT 0,
    best INTEGER NOT NULL DEFAULT 0,
    day TEXT NOT NULL DEFAULT '',
    day_plays INTEGER NOT NULL DEFAULT 0)''');
}

/// What the friends let fall and nobody has picked up yet. One new table.
Future<void> _v7(DatabaseExecutor db) => db.execute('''CREATE TABLE friend_drops(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    creature_id TEXT NOT NULL,
    res TEXT NOT NULL,
    amount INTEGER NOT NULL,
    grid_x INTEGER NOT NULL,
    grid_y INTEGER NOT NULL,
    dropped_at INTEGER NOT NULL)''');

/// Ground, heights and paths, the theme of every placed building, and whether the
/// little opening square has been laid out. New tables and columns only: an island
/// that already exists keeps its grass and every building exactly where it is.
Future<void> _v8(DatabaseExecutor db) async {
  await db.execute('''CREATE TABLE island_terrain(
    cell INTEGER PRIMARY KEY CHECK (cell >= 0 AND cell < 2304),
    terrain_type TEXT NOT NULL DEFAULT 'grass',
    elevation INTEGER NOT NULL DEFAULT 0 CHECK (elevation IN (0, 1)))''');
  await db.execute('''CREATE TABLE island_paths(
    cell INTEGER PRIMARY KEY CHECK (cell >= 0 AND cell < 2304),
    path_type TEXT NOT NULL,
    placed_at INTEGER NOT NULL)''');
  // Path styles that have been bought; the first one is free for everybody.
  await db.execute('''CREATE TABLE island_styles(
    style_id TEXT PRIMARY KEY,
    unlocked_at INTEGER NOT NULL)''');
  await db.execute('ALTER TABLE island_placements ADD COLUMN theme_series TEXT');
  await db.execute('ALTER TABLE island_blueprints ADD COLUMN ground_json TEXT');
  await db.execute('ALTER TABLE island_state ADD COLUMN starter_layout_applied INTEGER NOT NULL DEFAULT 0');
}

/// The island grows from 4 x 4 to 6 x 6 squares, 26 of them land. The old island
/// is moved as one piece into the middle, 12 cells in both directions: every
/// building, path, terrace, find, friend, blueprint, opened square and the camera.
///
/// Three tables only accept cells of the old size. They get new ones with the same
/// name, and every row with every column and id is copied over. The old tables stay
/// behind under another name: nothing is dropped, nothing is deleted. All of it
/// happens inside the one transaction of the update; an error leaves everything as
/// it was.
Future<void> _v9(DatabaseExecutor db) async {
  Future<void> anew(String table, String create, String cell) async {
    final old = '${table}_48';
    await db.execute('ALTER TABLE $table RENAME TO $old');
    await db.execute(create);
    final cols = [for (final r in await db.rawQuery('PRAGMA table_info($old)')) r['name'] as String];
    await db.execute('INSERT INTO $table(${cols.join(', ')}) SELECT ${cols.map((c) => c == 'cell' ? cell : c).join(', ')} FROM $old');
    final before = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $old'));
    final after = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $table'));
    if (before != after) throw StateError('$table: $after of $before rows copied');
  }

  const moved = '(cell / 48 + 12) * 72 + cell % 48 + 12';
  await anew('island_placements', '''CREATE TABLE island_placements(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    building_def_id TEXT NOT NULL,
    grid_x INTEGER NOT NULL CHECK (grid_x >= 0 AND grid_x < 72),
    grid_y INTEGER NOT NULL CHECK (grid_y >= 0 AND grid_y < 72),
    is_flipped INTEGER NOT NULL DEFAULT 0,
    placed_at INTEGER NOT NULL,
    level INTEGER NOT NULL DEFAULT 1,
    last_collected_at INTEGER,
    theme_series TEXT)''', moved);
  await db.execute('CREATE INDEX idx_placements_cell_72 ON island_placements(grid_x, grid_y)');
  // numbers of buildings that were put away long ago are not given out again
  await db.execute("UPDATE sqlite_sequence SET seq = (SELECT seq FROM sqlite_sequence WHERE name = 'island_placements_48') "
      "WHERE name = 'island_placements' AND EXISTS (SELECT 1 FROM sqlite_sequence WHERE name = 'island_placements_48')");
  await db.execute("INSERT INTO sqlite_sequence(name, seq) SELECT 'island_placements', seq FROM sqlite_sequence "
      "WHERE name = 'island_placements_48' AND NOT EXISTS (SELECT 1 FROM sqlite_sequence WHERE name = 'island_placements')");
  await anew('island_terrain', '''CREATE TABLE island_terrain(
    cell INTEGER PRIMARY KEY CHECK (cell >= 0 AND cell < 5184),
    terrain_type TEXT NOT NULL DEFAULT 'grass',
    elevation INTEGER NOT NULL DEFAULT 0 CHECK (elevation IN (0, 1)))''', moved);
  await anew('island_paths', '''CREATE TABLE island_paths(
    cell INTEGER PRIMARY KEY CHECK (cell >= 0 AND cell < 5184),
    path_type TEXT NOT NULL,
    placed_at INTEGER NOT NULL)''', moved);
  await moveToTheMiddle(db);
}

const _by = 12; // frozen with v9, like everything it uses

/// The number of a cell of the small island on the large one.
int cellV9(int c) => (c ~/ 48 + _by) * 72 + c % 48 + _by;
String _zoneV9(String z) {
  final p = z.split('_');
  return 'zone_${int.parse(p[1]) + 1}_${int.parse(p[2]) + 1}';
}

/// The data part of v9: turns the places of the small island into those of the
/// large one, except for the numbered cells of ground and paths ([cellV9]). Also
/// used for backups that were made on the small island.
Future<void> moveToTheMiddle(DatabaseExecutor db) async {
  for (final t in const ['island_placements', 'creature_states', 'island_finds', 'friend_drops']) {
    await db.execute('UPDATE $t SET grid_x = grid_x + ?, grid_y = grid_y + ?', [_by, _by]);
  }
  for (final r in await db.query('island_state')) {
    List<String> zones;
    try {
      zones = {...(jsonDecode(r['unlocked_zones_json'] as String) as List).cast<String>(), ...kStartZones}.map(_zoneV9).toList()..sort();
    } catch (_) {
      // the list is unreadable: open the squares on which something stands, so
      // that nothing is left under the clouds (rows are moved already)
      final used = <String>{...kStartZones};
      for (final table in const ['island_placements', 'creature_states']) {
        for (final row in await db.query(table, columns: ['grid_x', 'grid_y'])) {
          final x = ((row['grid_x'] as int) - _by) ~/ 12, y = ((row['grid_y'] as int) - _by) ~/ 12;
          if (x >= 0 && x < 4 && y >= 0 && y < 4) used.add('zone_${x}_$y');
        }
      }
      zones = used.map(_zoneV9).toList()..sort();
    }
    await db.update('island_state', {
      'map_width': 72, 'map_height': 72, 'unlocked_zones_json': jsonEncode(zones), //
      'camera_x': (r['camera_x'] as num) + _by, 'camera_y': (r['camera_y'] as num) + _by,
    }, where: 'id = ?', whereArgs: [r['id']]);
  }
  for (final r in await db.query('island_blueprints')) {
    final Map<String, Object?> moved;
    try {
      final layout = [
        for (final j in jsonDecode(r['layout_json'] as String) as List)
          if (j case [final Object id, final num x, final num y, ...final rest]) [id, x + _by, y + _by, ...rest] else j,
      ];
      final ground = r['ground_json'] as String?;
      moved = {
        'layout_json': jsonEncode(layout),
        if (ground != null)
          'ground_json': jsonEncode([
            for (final j in jsonDecode(ground) as List)
              if (j case [final int c, ...final rest]) [cellV9(c), ...rest] else j,
          ]),
      };
    } catch (_) {
      // a damaged drawing stays exactly as it is; it must not stop the update
      continue;
    }
    await db.update('island_blueprints', moved, where: 'slot = ?', whereArgs: [r['slot']]);
  }
}

/// Values of `island_state.starter_layout_applied`.
const kStarterNever = 0, kStarterDone = 1, kStarterWaiting = 2;

/// Only a database that is created right now is a new game. (An update never comes
/// through here, so nobody's island is ever laid out for them.)
Future<void> markNewGame(DatabaseExecutor db, int version) async {
  if (version < 8) return;
  await db.update('island_state', {'starter_layout_applied': kStarterWaiting}, where: 'id = ?', whereArgs: [1]);
  if (version < 9) return;
  // a new island begins at the south coast instead of the middle
  await db.update('island_state', {
    'unlocked_zones_json': jsonEncode(kFirstZones), 'camera_x': kFirstView.$1, 'camera_y': kFirstView.$2, 'camera_zoom': kFirstView.$3, //
  }, where: 'id = ?', whereArgs: [1]);
  await db.execute('UPDATE creature_states SET grid_y = grid_y + ?', [kFirstSouth]);
}

/// Hands everything the first six friends had over to the new ten: friendship,
/// reminder companions, note stickers, the island companion and their spots on
/// the island. Runs in one transaction, can run any number of times, and keeps
/// the old rows, so nothing the user earned is ever removed.
Future<void> adoptFriends(DatabaseExecutor db) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final e in heirOf.entries) {
    await db.execute(
        'INSERT OR IGNORE INTO creature_bonds(creature, affinity, updated_at) '
        'SELECT ?, affinity, ? FROM creature_bonds WHERE creature = ?',
        [e.value, now, e.key]);
    await db.execute('UPDATE reminders SET companion = ? WHERE companion = ?', [e.value, e.key]);
    await db.execute('UPDATE notes SET mood_creature_id = ? WHERE mood_creature_id = ?', [e.value, e.key]);
    await db.execute('UPDATE island_state SET active_companion_id = ? WHERE active_companion_id = ?', [e.value, e.key]);
    await db.execute(
        'INSERT OR IGNORE INTO creature_states(creature_id, grid_x, grid_y, state, interact_count_today, last_interacted_at) '
        'SELECT ?, grid_x, grid_y, ?, interact_count_today, last_interacted_at FROM creature_states WHERE creature_id = ?',
        [e.value, 'idle', e.key]);
  }
  await db.insert('meta', {'key': 'cast', 'value': 'friends10'}, conflictAlgorithm: ConflictAlgorithm.replace);
}

/// True while something still belongs to one of the first six friends.
Future<bool> needsAdoption(DatabaseExecutor db) async {
  final marks = List.filled(heirOf.length, '?').join(',');
  final old = heirOf.keys.toList();
  final done = (await db.query('meta', where: 'key = ?', whereArgs: ['cast'])).isNotEmpty;
  final n = Sqflite.firstIntValue(await db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM reminders WHERE companion IN ($marks)) + '
      '(SELECT COUNT(*) FROM notes WHERE mood_creature_id IN ($marks)) + '
      '(SELECT COUNT(*) FROM island_state WHERE active_companion_id IN ($marks)) + '
      '(SELECT COUNT(*) FROM creature_bonds WHERE ? = 0 AND creature IN ($marks))',
      [...old, ...old, ...old, done ? 1 : 0, ...old]));
  return (n ?? 0) > 0;
}

const kIslandWelcomeGifts = ['cream_cloud_house', 'starry_fountain'];

/// v1.5.0 "Living World". Only new tables: nothing older is changed, moved or
/// removed. Friend rewards, festivals and visits each write only their own.
Future<void> _v10(DatabaseExecutor db) async {
  // friends
  await db.execute('''CREATE TABLE bond_rewards(
    creature_id TEXT NOT NULL,
    milestone INTEGER NOT NULL,
    unlocked_at INTEGER NOT NULL,
    seen_at INTEGER,
    PRIMARY KEY(creature_id, milestone))''');
  await db.execute('''CREATE TABLE friend_keepsakes(
    item_id TEXT PRIMARY KEY,
    creature_id TEXT NOT NULL,
    obtained_at INTEGER NOT NULL,
    grid_x INTEGER CHECK (grid_x IS NULL OR (grid_x >= 0 AND grid_x < 72)),
    grid_y INTEGER CHECK (grid_y IS NULL OR (grid_y >= 0 AND grid_y < 72)),
    is_flipped INTEGER NOT NULL DEFAULT 0,
    CHECK ((grid_x IS NULL) = (grid_y IS NULL)))''');
  // festivals
  await db.execute('''CREATE TABLE festival_log(
    season_key TEXT PRIMARY KEY,
    festival TEXT NOT NULL,
    joined_at INTEGER NOT NULL,
    orders_done INTEGER NOT NULL DEFAULT 0 CHECK (orders_done >= 0),
    last_order_at INTEGER)''');
  await db.execute('''CREATE TABLE festival_recipes(
    recipe_id TEXT PRIMARY KEY,
    learned_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE festival_souvenirs(
    item_id TEXT PRIMARY KEY,
    festival TEXT NOT NULL,
    obtained_at INTEGER NOT NULL,
    grid_x INTEGER CHECK (grid_x IS NULL OR (grid_x >= 0 AND grid_x < 72)),
    grid_y INTEGER CHECK (grid_y IS NULL OR (grid_y >= 0 AND grid_y < 72)),
    is_flipped INTEGER NOT NULL DEFAULT 0,
    CHECK ((grid_x IS NULL) = (grid_y IS NULL)))''');
  // visits
  await db.execute('''CREATE TABLE share_profile(
    id INTEGER PRIMARY KEY CHECK (id = 1),
    island_uid TEXT NOT NULL,
    island_name TEXT NOT NULL,
    created_at INTEGER NOT NULL)''');
  await db.execute('''CREATE TABLE visited_islands(
    island_uid TEXT PRIMARY KEY,
    island_name TEXT NOT NULL,
    code TEXT NOT NULL,
    added_at INTEGER NOT NULL,
    last_visit_at INTEGER)''');
  await db.execute('''CREATE TABLE visit_hearts(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    direction TEXT NOT NULL CHECK (direction IN ('out', 'in')),
    heart_id TEXT NOT NULL,
    island_uid TEXT NOT NULL,
    sticker TEXT NOT NULL,
    friend_id TEXT NOT NULL,
    made_at INTEGER NOT NULL,
    UNIQUE(direction, heart_id))''');
}

/// Cozy v2. Six new tables and nothing else: no older row is read or written.
Future<void> _v11(DatabaseExecutor db) async {
  // who looks after which building
  await db.execute('''CREATE TABLE shop_keepers(
    creature_id TEXT PRIMARY KEY,
    placement_id INTEGER NOT NULL UNIQUE,
    building_def_id TEXT NOT NULL,
    since INTEGER NOT NULL)''');
  // ornaments of the market and of star fishing, shaped like friend_keepsakes
  await db.execute('''CREATE TABLE cozy_trinkets(
    item_id TEXT PRIMARY KEY,
    theme TEXT NOT NULL,
    obtained_at INTEGER NOT NULL,
    grid_x INTEGER CHECK (grid_x IS NULL OR (grid_x >= 0 AND grid_x < 72)),
    grid_y INTEGER CHECK (grid_y IS NULL OR (grid_y >= 0 AND grid_y < 72)),
    is_flipped INTEGER NOT NULL DEFAULT 0,
    CHECK ((grid_x IS NULL) = (grid_y IS NULL)))''');
  // kind: paper, sheet, headwear, bottle
  await db.execute('''CREATE TABLE cozy_unlocks(
    item_id TEXT PRIMARY KEY,
    kind TEXT NOT NULL,
    obtained_at INTEGER NOT NULL)''');
  // which ornament stands where in whose little room
  await db.execute('''CREATE TABLE room_items(
    item_id TEXT PRIMARY KEY,
    room_id TEXT NOT NULL,
    spot INTEGER NOT NULL CHECK (spot >= 0),
    is_flipped INTEGER NOT NULL DEFAULT 0,
    UNIQUE(room_id, spot))''');
  await db.execute('''CREATE TABLE friend_outfits(
    creature_id TEXT PRIMARY KEY,
    item_id TEXT NOT NULL,
    updated_at INTEGER NOT NULL)''');
  // granted_at NULL: still waiting. A wish never expires.
  await db.execute('''CREATE TABLE visitor_wishes(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    creature_id TEXT NOT NULL,
    wish_id TEXT NOT NULL,
    arrived_at INTEGER NOT NULL,
    granted_at INTEGER)''');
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

/// Puts a copy of the database aside before an upgrade; returns where.
typedef CopyAside = Future<String> Function(String path, String backupDir, String tag);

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
  CopyAside copyAside = backupDbFile,

  /// Browsers allow only one connection per database, shared by everyone.
  bool shared = false,
}) async {
  final migs = migrations ?? lumiMigrations;
  var from = 0;
  String? backup;
  try {
    if (await factory.databaseExists(path)) {
      final peek = await factory.openDatabase(path, options: OpenDatabaseOptions(readOnly: true, singleInstance: shared));
      from = await peek.getVersion();
      await peek.close();
      if (from > 0 && from < target) backup = await copyAside(path, backupDir, 'v$from-before-v$target');
    }
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: target,
        singleInstance: shared,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, v) async {
          await runMigrations(db, 0, v, migs);
          await markNewGame(db, v);
        },
        onUpgrade: (db, o, n) => runMigrations(db, o, n, migs),
        onDowngrade: (db, o, n) => throw DowngradeRefused(o, n),
      ),
    );
    if (migrations == null && target == kDbVersion && await needsAdoption(db)) {
      if (from > 0) backup ??= await copyAside(path, backupDir, 'before-friends10');
      await db.transaction((txn) => adoptFriends(txn));
    }
    return DbOpenResult(db: db, fromVersion: from, backupPath: backup);
  } catch (e) {
    Database? ro;
    try {
      if (await factory.databaseExists(path)) {
        ro = await factory.openDatabase(path, options: OpenDatabaseOptions(readOnly: true, singleInstance: shared));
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
