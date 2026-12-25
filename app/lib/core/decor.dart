// Little ornaments that stand on the island or in a friend's room: keepsakes,
// festival souvenirs and market trinkets. They take one cell, block nothing and produce nothing. One that
// gets covered by a building or water simply waits until the cell is free.

import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import 'island.dart';

/// Each feature writes only its own table.
enum DecorSource {
  keepsake('friend_keepsakes', 'creature_id'),
  souvenir('festival_souvenirs', 'festival'),
  trinket('cozy_trinkets', 'theme');

  final String table, ownerColumn;
  const DecorSource(this.table, this.ownerColumn);
}

class DecorItem {
  final DecorSource source;
  final String id, owner;
  final int? x, y;
  final bool flipped;
  const DecorItem(this.source, this.id, this.owner, {this.x, this.y, this.flipped = false});
  bool get placed => x != null && y != null;
}

/// Whether an ornament can be seen and set down here.
bool decorFits(IslandGrid grid, int x, int y) =>
    grid.isOpen(x, y) && !grid.ground.isOpenWater(x, y) && grid.occupantAt(x, y) == null;

/// The free cell nearest to [from] for an ornament, or null on a full island.
math.Point<int>? decorSpot(IslandGrid grid, math.Point<int> from, Iterable<DecorItem> others) {
  final taken = {for (final d in others) if (d.placed) IslandGrid.cellIndex(d.x!, d.y!)};
  for (var r = 0; r < kGrid; r++) {
    for (var dy = -r; dy <= r; dy++) {
      for (var dx = -r; dx <= r; dx++) {
        if (math.max(dx.abs(), dy.abs()) != r) continue;
        final x = from.x + dx, y = from.y + dy;
        if (IslandGrid.inBounds(x, y) && decorFits(grid, x, y) && !taken.contains(IslandGrid.cellIndex(x, y))) {
          return math.Point(x, y);
        }
      }
    }
  }
  return null;
}

class DecorRepo {
  DecorRepo(this.db);
  final Database db;

  Future<List<DecorItem>> load() async => [
        for (final s in DecorSource.values)
          for (final r in await db.query(s.table, orderBy: 'obtained_at, item_id'))
            DecorItem(s, r['item_id'] as String, r[s.ownerColumn] as String,
                x: r['grid_x'] as int?, y: r['grid_y'] as int?, flipped: r['is_flipped'] == 1),
      ];

  Future<void> place(DecorItem d, int x, int y, {bool? flipped}) async {
    if (!IslandGrid.inBounds(x, y)) throw ArgumentError('off the island: $x,$y');
    // out of its room and onto the island, both or neither
    await db.transaction((t) async {
      await t.update(d.source.table, {'grid_x': x, 'grid_y': y, 'is_flipped': (flipped ?? d.flipped) ? 1 : 0},
          where: 'item_id = ?', whereArgs: [d.id]);
      await t.delete('room_items', where: 'item_id = ?', whereArgs: [d.id]);
    });
  }

  Future<void> putAway(DecorItem d) =>
      db.update(d.source.table, {'grid_x': null, 'grid_y': null}, where: 'item_id = ?', whereArgs: [d.id]);
}
