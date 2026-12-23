import 'dart:convert';
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import 'economy/repo.dart';
import 'economy/rules.dart';
import 'island.dart';

const kBlueprintSlots = 3;

/// Slot 0 always holds the layout from before the last switch.
const kUndoSlot = 0;
const blueprintIdeas = ['日常花園', '星空燈節', '雲上市集'];
const kBlueprintNameLength = 12;

class BlueprintItem {
  final String defId;
  final int x, y, level;
  final bool flipped;
  const BlueprintItem(this.defId, this.x, this.y, this.flipped, this.level);

  List<Object> toJson() => [defId, x, y, flipped ? 1 : 0, level];
  static BlueprintItem? fromJson(Object? j) => switch (j) {
    [final String d, final num x, final num y, final num f, final num l] => BlueprintItem(d, x.toInt(), y.toInt(), f != 0, l.toInt().clamp(1, kMaxLevel)),
    _ => null,
  };
}

class Blueprint {
  final int slot, savedAt;
  final String name;
  final List<BlueprintItem> items;

  /// Terrain, terraces and paths; null in blueprints from before they existed.
  final IslandGround? ground;
  const Blueprint(this.slot, this.name, this.items, this.savedAt, [this.ground]);

  factory Blueprint.fromRow(Map<String, Object?> r) => Blueprint(
    r['slot'] as int,
    r['name'] as String,
    [for (final j in jsonDecode(r['layout_json'] as String) as List) ?BlueprintItem.fromJson(j)],
    r['saved_at'] as int,
    IslandGround.decode(r['ground_json'] as String?),
  );
}

class SwitchResult {
  /// Stands as drawn / went back into the collection / could not be placed.
  final int placed, stored, missing;
  final Bundle harvested;
  const SwitchResult(this.placed, this.stored, this.missing, this.harvested);
}

/// Three layouts of the whole island. Switching only moves buildings between
/// the grass and the collection: what is owned, and every level, stays exactly
/// the same, and whatever stood ready is harvested first.
class BlueprintRepo {
  BlueprintRepo(this.eco);
  final EconomyRepo eco;
  Database get db => eco.db;

  Future<Map<int, Blueprint>> all() async {
    final out = <int, Blueprint>{};
    for (final r in await db.query('island_blueprints', orderBy: 'slot')) {
      try {
        out[r['slot'] as int] = Blueprint.fromRow(r);
      } catch (_) {
        // a damaged drawing shows as an empty place; the row stays
      }
    }
    return out;
  }

  static String cleanName(String s, int slot) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) return slot >= 1 && slot <= blueprintIdeas.length ? blueprintIdeas[slot - 1] : '藍圖';
    return String.fromCharCodes(t.runes.take(kBlueprintNameLength));
  }

  Future<void> writeSlot(DatabaseExecutor t, int slot, String name, List<Placement> layout) async => t.insert('island_blueprints', {
    'slot': slot,
    'name': name,
    'layout_json': jsonEncode([for (final p in layout) BlueprintItem(p.defId, p.x, p.y, p.flipped, p.level).toJson()]),
    'ground_json': (await IslandGround.load(t)).encode(),
    'saved_at': eco.clock().millisecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<Placement>> _layout(DatabaseExecutor t) async => (await t.query('island_placements', orderBy: 'id')).map(Placement.fromRow).toList();

  void _checkSlot(int slot) {
    if (slot < 1 || slot > kBlueprintSlots) throw IslandError('只有三格藍圖');
  }

  /// Keeps the island as it stands right now.
  Future<int> save(int slot, String name) => db.transaction((t) async {
    _checkSlot(slot);
    final now = await _layout(t);
    if (now.isEmpty) throw IslandError('島上還沒有建築，先擺一棟再存藍圖吧');
    await writeSlot(t, slot, cleanName(name, slot), now);
    return now.length;
  });

  Future<void> rename(int slot, String name) async {
    _checkSlot(slot);
    await db.update('island_blueprints', {'name': cleanName(name, slot)}, where: 'slot = ?', whereArgs: [slot]);
  }

  /// Forgets the drawing; the buildings stay where they are.
  Future<void> clear(int slot) async {
    _checkSlot(slot);
    await db.delete('island_blueprints', where: 'slot = ?', whereArgs: [slot]);
  }

  /// Every upgraded level that exists, on the grass or in the collection.
  Future<List<String>> _levels(DatabaseExecutor t) async => [
    for (final table in const ['island_placements', 'stored_levels'])
      for (final r in await t.query(table, columns: ['building_def_id', 'level'], where: 'level > ?', whereArgs: [1])) '${r['building_def_id']}:${r['level']}',
  ]..sort();

  Future<Map<String, int>> _owned(DatabaseExecutor t) async => {
    for (final r in await t.query('island_inventory')) r['building_def_id'] as String: r['owned_count'] as int,
  };

  /// Rearranges the whole island. One transaction: it either ends up as drawn
  /// or stays as it was.
  Future<SwitchResult> apply(int slot) => db.transaction((t) async {
    final row = await t.query('island_blueprints', where: 'slot = ?', whereArgs: [slot]);
    if (row.isEmpty) throw IslandError('這一格還沒有藍圖');
    final Blueprint plan;
    try {
      plan = Blueprint.fromRow(row.first);
    } catch (_) {
      throw IslandError('這張藍圖讀不出來，可以重新存一張蓋過去');
    }
    final harvested = await eco.harvestAllIn(t);
    final owned = await _owned(t), levels = await _levels(t);
    final now = await _layout(t);
    final at = eco.clock().millisecondsSinceEpoch;

    // which drawn places are possible at all: open ground, inside, not overlapping
    final open = await IslandRepo.unlockedZonesIn(t);
    // an older drawing knows nothing of the ground: then the ground stays as it is
    final before = await IslandGround.load(t);
    final ground = plan.ground ?? before;
    final grid = IslandGrid(catalog: eco.catalog, unlocked: open, ground: ground.copy());
    final places = <BlueprintItem>[];
    var missing = 0;
    for (final i in plan.items) {
      final d = eco.catalog[i.defId];
      final used = places.where((p) => p.defId == i.defId).length;
      if (d == null || grid.check(d, i.x, i.y) != PlaceProblem.none || used >= (owned[i.defId] ?? 0)) {
        missing++;
        continue;
      }
      grid.add(Placement(id: -1 - places.length, defId: i.defId, x: i.x, y: i.y, flipped: i.flipped));
      places.add(i);
    }

    // buildings on the grass take the places of their own kind: first where they
    // already stand, then the one with the closest level
    final free = now.toList();
    final match = <BlueprintItem, Placement>{};
    for (final i in places) {
      final same = free.where((p) => p.defId == i.defId && p.x == i.x && p.y == i.y).firstOrNull;
      if (same != null) {
        match[i] = same;
        free.remove(same);
      }
    }
    for (final i in places.where((i) => !match.containsKey(i)).toList()..sort((a, b) => b.level.compareTo(a.level))) {
      final c = free.where((p) => p.defId == i.defId).toList()
        ..sort((a, b) => (a.level - i.level).abs().compareTo((b.level - i.level).abs()));
      if (c.isEmpty) continue;
      match[i] = c.first;
      free.remove(c.first);
    }

    for (final p in free) {
      if (p.level > 1) await t.insert('stored_levels', {'building_def_id': p.defId, 'level': p.level});
      await t.delete('island_placements', where: 'id = ?', whereArgs: [p.id]);
    }
    final taken = <String, int>{};
    for (final i in places) {
      final p = match[i];
      if (p != null) {
        await t.update('island_placements', {'grid_x': i.x, 'grid_y': i.y, 'is_flipped': i.flipped ? 1 : 0}, where: 'id = ?', whereArgs: [p.id]);
        continue;
      }
      // out of the collection, with the stored level that fits best
      final kept = (await t.query('stored_levels', where: 'building_def_id = ?', whereArgs: [i.defId])).toList()
        ..sort((a, b) => ((a['level'] as int) - i.level).abs().compareTo(((b['level'] as int) - i.level).abs()));
      final inside = (owned[i.defId] ?? 0) - now.where((p) => p.defId == i.defId).length - (taken[i.defId] ?? 0);
      taken[i.defId] = (taken[i.defId] ?? 0) + 1;
      // a Lv.1 building is taken only if there really is one in the collection
      final plain = inside - kept.length;
      final use = kept.isNotEmpty && (i.level > 1 || plain <= 0) ? kept.first : null;
      if (use != null) await t.delete('stored_levels', where: 'id = ?', whereArgs: [use['id']]);
      await t.insert('island_placements', {
        'building_def_id': i.defId, 'grid_x': i.x, 'grid_y': i.y, 'is_flipped': i.flipped ? 1 : 0, 'placed_at': at, //
        'level': use == null ? 1 : use['level'], 'last_collected_at': at, 'theme_series': eco.catalog[i.defId]!.series,
      });
    }
    await writeSlot(t, kUndoSlot, '切換前的擺設', now); // with the ground of before
    if (plan.ground != null) await ground.save(t, at);

    // the promise of this feature, checked before anything becomes permanent
    final after = await _owned(t);
    final counts = <String, int>{};
    for (final p in await _layout(t)) {
      counts[p.defId] = (counts[p.defId] ?? 0) + 1;
    }
    final kept = await _levels(t);
    final whole =
        after.length == owned.length &&
        owned.entries.every((e) => after[e.key] == e.value) &&
        counts.entries.every((e) => e.value <= math.max(0, after[e.key] ?? 0)) &&
        kept.join(',') == levels.join(',');
    if (!whole) throw StateError('blueprint would change what is owned');
    return SwitchResult(places.length, free.length, missing, harvested);
  });
}
