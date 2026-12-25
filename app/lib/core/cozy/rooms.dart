/// 迷你小窩: one room for each friend, all on the same plan. Ten fixed places
/// for ornaments (table `room_items`). An ornament is in one place only: in a
/// room, on the island, or put away.
library;

import 'package:sqflite/sqflite.dart';

import '../bonds.dart';
import '../decor.dart';
import '../festival.dart';
import '../noel.dart';
import 'items.dart';

enum SpotKind {
  floor('地板'),
  shelf('層架'),
  desk('桌面'),
  sill('窗台');

  final String nameZh;
  const SpotKind(this.nameZh);
}

/// `room_items.spot` is a position in this list. Stored: never reorder.
const kRoomSpots = <SpotKind>[
  SpotKind.floor, SpotKind.floor, SpotKind.floor, SpotKind.floor, SpotKind.floor, SpotKind.floor, //
  SpotKind.shelf, SpotKind.shelf,
  SpotKind.desk,
  SpotKind.sill,
];

/// What an ornament is called, on the island and in a room.
String decorName(DecorItem d, [BondBook? book]) => switch (d.source) {
      DecorSource.keepsake => book?.keepsakeName(d.owner) ?? '小擺飾',
      DecorSource.souvenir => noelName(d.id) ?? Festival.values.asNameMap()[d.owner]?.souvenirZh ?? '節慶紀念',
      DecorSource.trinket => cozyItem(d.id)?.nameZh ?? '小擺飾',
    };

/// Where an ornament stands when it is in a room.
class RoomPlace {
  final String room;
  final int spot;
  final bool flipped;
  const RoomPlace(this.room, this.spot, {this.flipped = false});
}

class RoomRepo {
  RoomRepo(this.db);
  final Database db;

  /// Item id -> where it stands, over all ten rooms. A spot this version does
  /// not have is left alone.
  Future<Map<String, RoomPlace>> places() async => {
        for (final r in await db.query('room_items'))
          if ((r['spot'] as int) < kRoomSpots.length)
            r['item_id'] as String: RoomPlace(r['room_id'] as String, r['spot'] as int, flipped: r['is_flipped'] == 1),
      };

  /// Sets [d] on a spot of [room], in one transaction: it leaves the island and
  /// whatever room it was in, and whatever stood on the spot is put away.
  Future<void> put(String room, int spot, DecorItem d) {
    if (spot < 0 || spot >= kRoomSpots.length) throw ArgumentError('no such spot: $spot');
    return db.transaction((t) async {
      final owned = await t.update(d.source.table, {'grid_x': null, 'grid_y': null}, where: 'item_id = ?', whereArgs: [d.id]);
      if (owned != 1) throw StateError('no such ornament: ${d.id}');
      await t.delete('room_items', where: 'item_id = ? OR (room_id = ? AND spot = ?)', whereArgs: [d.id, room, spot]);
      await t.insert('room_items', {'item_id': d.id, 'room_id': room, 'spot': spot, 'is_flipped': d.flipped ? 1 : 0});
    });
  }

  Future<void> flip(String itemId) =>
      db.rawUpdate('UPDATE room_items SET is_flipped = 1 - is_flipped WHERE item_id = ?', [itemId]);

  Future<void> remove(String itemId) => db.delete('room_items', where: 'item_id = ?', whereArgs: [itemId]);
}
