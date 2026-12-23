import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import 'db.dart';
import 'economy/first_loop.dart';
import 'economy/rules.dart';
import 'island.dart';

/// 學院小廣場: the first thing a new player sees. A house on a little terrace with
/// a spring beside it, a stone path down the steps to the arch, and the workshop
/// and the post office on either side.
///
/// Laid out once, by itself only for a brand-new game. Somebody who already has
/// an island is never touched; if nothing at all stands there yet, a button offers it.
class StarterLayout {
  /// Building, cell, mirrored.
  static const buildings = <(String, int, int, bool)>[
    ('cream_cloud_house', 22, 19, false),
    ('academy_gate', 23, 27, false),
    ('potion_lab', 27, 22, false),
    ('star_post_office', 19, 25, false),
    ('star_lantern', 22, 23, false),
    ('star_lantern', 24, 25, true),
  ];

  /// All numbers here belong to the first, small island. Where the square is laid
  /// today: at the south coast, or in the middle of an island from before.
  static (int, int) originOf(Set<String> unlocked) =>
      unlocked.containsAll(kFirstZones) && !unlocked.contains('zone_2_2') ? (kGrownBy, kGrownBy + kFirstSouth) : (kGrownBy, kGrownBy);

  static Map<int, GroundCell> groundAt((int, int) o) {
    final out = <int, GroundCell>{};
    void put(int x, int y, {Terrain? terrain, int? height, PathStyle? path}) {
      final k = IslandGround.index(x + o.$1, y + o.$2), was = out[k] ?? GroundCell.plain;
      out[k] = GroundCell(terrain ?? was.terrain, height ?? was.elevation, path ?? was.path);
    }

    for (var y = 18; y <= 21; y++) {
      for (var x = 20; x <= 25; x++) {
        put(x, y, height: 1, terrain: (x + y * 3) % 5 == 0 ? Terrain.flowers : null);
      }
    }
    for (final (x, y) in const [(26, 18), (27, 18), (26, 19), (27, 19), (28, 19), (26, 20), (27, 20)]) {
      put(x, y, terrain: Terrain.water);
    }
    for (var y = 21; y <= 26; y++) {
      put(23, y, path: PathStyle.stone);
    }
    for (var x = 20; x <= 28; x++) {
      put(x, 24, path: PathStyle.stone);
    }
    for (final (x, y) in const [(20, 22), (21, 22), (20, 23), (21, 23), (25, 26), (26, 26), (26, 25), (25, 27), (21, 26), (21, 27), (22, 26)]) {
      put(x, y, terrain: Terrain.flowers);
    }
    return out;
  }

  /// A new game that has not been laid out yet.
  static Future<bool> applyIfNew(IslandRepo repo) async {
    final r = await repo.db.query('island_state', columns: ['starter_layout_applied'], where: 'id = ?', whereArgs: [1]);
    if (r.isEmpty || r.first['starter_layout_applied'] != kStarterWaiting) return false;
    if (!await _empty(repo.db)) {
      // e.g. a backup was restored right after installing: theirs, not ours
      await repo.db.update('island_state', {'starter_layout_applied': kStarterNever}, where: 'id = ?', whereArgs: [1]);
      return false;
    }
    await apply(repo, firstRound: true);
    return true;
  }

  static Future<bool> _empty(DatabaseExecutor db) async => (Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM island_placements')) ?? 0) == 0;

  /// Whether the button may be shown: an old island without a single building.
  static Future<bool> canOffer(DatabaseExecutor db) async {
    final r = await db.query('island_state', columns: ['starter_layout_applied'], where: 'id = ?', whereArgs: [1]);
    return r.isNotEmpty && r.first['starter_layout_applied'] != kStarterDone && await _empty(db);
  }

  /// Everything or nothing, and free: the buildings are a present on top of the
  /// collection (what is in there stays free to place), starlight is not touched.
  /// Refused as soon as one building stands; possible once per game.
  ///
  /// [firstRound]: only for a game just created. The first house already has
  /// something ready, and the little guide through one round of play begins.
  static Future<void> apply(IslandRepo repo, {bool firstRound = false}) => repo.db.transaction((t) async {
        if (!await canOffer(t)) throw IslandError('島上已經有你的擺設了，小廣場不會去動它');
        final now = repo.clock().millisecondsSinceEpoch;
        final grid = await repo.gridIn(t);
        final o = originOf(grid.unlocked), ground = groundAt(o);
        for (final e in ground.entries) {
          final x = e.key % kGrid, y = e.key ~/ kGrid;
          // whatever somebody has painted already stays
          if (grid.ground.at(x, y) == GroundCell.plain && grid.isOpen(x, y)) grid.ground.set(x, y, e.value);
        }
        await grid.ground.save(t, now, only: ground.keys);
        for (final (id, x0, y0, flip) in buildings) {
          final d = repo.catalog[id]!, x = x0 + o.$1, y = y0 + o.$2;
          final pb = grid.check(d, x, y);
          if (pb != PlaceProblem.none) throw IslandError(placeProblemText[pb]!);
          await t.execute('INSERT OR IGNORE INTO island_inventory(building_def_id, owned_count, unlocked_at) VALUES(?, 0, ?)', [id, now]);
          await t.execute('UPDATE island_inventory SET owned_count = owned_count + 1 WHERE building_def_id = ?', [id]);
          final pid = await t.insert('island_placements', {
            'building_def_id': id, 'grid_x': x, 'grid_y': y, 'is_flipped': flip ? 1 : 0, 'placed_at': now, //
            'level': 1, 'last_collected_at': now, 'theme_series': d.series,
          });
          grid.add(Placement(id: pid, defId: id, x: x, y: y, flipped: flip));
          if (firstRound && id == 'cream_cloud_house') {
            // one full cycle has already passed
            final ripe = rateOf(Producer(placementId: pid, def: d, x: x, y: y, since: now)).cycleMs;
            await t.update('island_placements', {'last_collected_at': now - ripe}, where: 'id = ?', whereArgs: [pid]);
          }
        }
        if (firstRound) {
          await t.insert('economy_state', {'key': kFirstLoopKey, 'value': FirstStep.harvest.index}, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        // nobody ends up inside a wall
        final taken = <int>{};
        for (final r in await t.query('creature_states', orderBy: 'creature_id')) {
          final x = r['grid_x'] as int, y = r['grid_y'] as int;
          final spot = grid.standable(x, y) && taken.add(IslandGrid.cellIndex(x, y)) ? math.Point(x, y) : grid.nearestFree(x, y, reserved: taken);
          if (spot == null || (spot.x == x && spot.y == y)) continue;
          taken.add(IslandGrid.cellIndex(spot.x, spot.y));
          await t.update('creature_states', {'grid_x': spot.x, 'grid_y': spot.y}, where: 'creature_id = ?', whereArgs: [r['creature_id']]);
        }
        await t.update('island_state', {'starter_layout_applied': kStarterDone, 'updated_at': now}, where: 'id = ?', whereArgs: [1]);
      });
}
