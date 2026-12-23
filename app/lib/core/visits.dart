import 'package:sqflite/sqflite.dart';

import 'tour_code.dart';

/// Friends' islands that may be kept; a thirteenth needs one of them to go.
const kMaxSavedIslands = 12;

class ShareProfile {
  final String uid, name;
  const ShareProfile(this.uid, this.name);
}

class SavedIsland {
  final String uid, name, code;
  const SavedIsland(this.uid, this.name, this.code);
  factory SavedIsland.fromRow(Map<String, Object?> r) => SavedIsland(r['island_uid'] as String, r['island_name'] as String, r['code'] as String);
}

/// A heart that was left (out) or received (in).
class Heart {
  final HeartNote note;
  final DateTime at;
  const Heart(this.note, this.at);
  factory Heart.fromRow(Map<String, Object?> r) => Heart(
      HeartNote(r['island_uid'] as String, r['heart_id'] as String, r['sticker'] as String, r['friend_id'] as String),
      DateTime.fromMillisecondsSinceEpoch(r['made_at'] as int));
}

/// The only writer of share_profile, visited_islands and visit_hearts. It gives
/// no starlight, friendship or reward of any kind. No UPSERT (Android 7).
class VisitsRepo {
  VisitsRepo(this.db, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final Database db;
  final DateTime Function() clock;
  int get _now => clock().millisecondsSinceEpoch;

  // ------------------------------------------------------------ my island

  /// The number and name my codes carry; made the first time it is needed.
  Future<ShareProfile> profile() => db.transaction((t) async {
        await t.rawInsert('INSERT OR IGNORE INTO share_profile(id, island_uid, island_name, created_at) VALUES(1, ?, ?, ?)',
            [newIslandUid(), kDefaultIslandName, _now]);
        final r = (await t.query('share_profile', where: 'id = 1')).first;
        return ShareProfile(r['island_uid'] as String, r['island_name'] as String);
      });

  Future<void> rename(String name) async {
    await profile();
    await db.update('share_profile', {'island_name': cleanIslandName(name)}, where: 'id = 1');
  }

  /// Hearts for the old number are no longer accepted.
  Future<ShareProfile> renewUid() async {
    await profile();
    await db.update('share_profile', {'island_uid': newIslandUid()}, where: 'id = 1');
    return profile();
  }

  // ------------------------------------------------------------ kept islands

  Future<List<SavedIsland>> saved() async =>
      (await db.query('visited_islands', orderBy: 'COALESCE(last_visit_at, added_at) DESC')).map(SavedIsland.fromRow).toList();

  /// Refreshes a kept island on a new visit; does nothing for any other.
  Future<void> touch(SavedIsland i) =>
      db.update('visited_islands', {'island_name': i.name, 'code': i.code, 'last_visit_at': _now}, where: 'island_uid = ?', whereArgs: [i.uid]);

  /// False when the shelf is full and [replacing] names nothing to take down.
  Future<bool> keep(SavedIsland i, {String? replacing}) => db.transaction((t) async {
        final have = await t.query('visited_islands', columns: ['island_uid']);
        if (!have.any((r) => r['island_uid'] == i.uid)) {
          if (have.length >= kMaxSavedIslands) {
            if (replacing == null || await t.delete('visited_islands', where: 'island_uid = ?', whereArgs: [replacing]) == 0) return false;
          }
          await t.insert('visited_islands', {'island_uid': i.uid, 'island_name': i.name, 'code': i.code, 'added_at': _now, 'last_visit_at': _now});
        } else {
          await t.update('visited_islands', {'island_name': i.name, 'code': i.code, 'last_visit_at': _now}, where: 'island_uid = ?', whereArgs: [i.uid]);
        }
        return true;
      });

  Future<void> forget(String uid) => db.delete('visited_islands', where: 'island_uid = ?', whereArgs: [uid]);

  // ------------------------------------------------------------ hearts

  Future<Heart?> _today(DatabaseExecutor t, String uid) async {
    final n = clock();
    final r = await t.query('visit_hearts',
        where: "direction = 'out' AND island_uid = ? AND made_at >= ? AND made_at < ?",
        whereArgs: [uid, DateTime(n.year, n.month, n.day).millisecondsSinceEpoch, DateTime(n.year, n.month, n.day + 1).millisecondsSinceEpoch]);
    return r.isEmpty ? null : Heart.fromRow(r.first);
  }

  Future<Heart?> leftToday(String islandUid) => _today(db, islandUid);

  /// One per island per day: a second try gives back the first.
  Future<Heart> leave(String islandUid, String sticker, String friendId) => db.transaction((t) async {
        final was = await _today(t, islandUid);
        if (was != null) return was;
        final h = Heart(HeartNote(islandUid, newIslandUid(), sticker, friendId), clock());
        await _insert(t, 'out', h.note);
        return h;
      });

  Future<void> _insert(DatabaseExecutor t, String direction, HeartNote h) => t.insert('visit_hearts',
      {'direction': direction, 'heart_id': h.heartId, 'island_uid': h.islandUid, 'sticker': h.sticker, 'friend_id': h.friendId, 'made_at': _now});

  /// Takes a friend's reply. Only for my own island, and each one once.
  Future<Heart> receive(String code) async {
    final note = readHeart(code);
    final mine = await profile();
    if (note.islandUid != mine.uid) throw TourError('這顆愛心是送給另一座島的');
    return db.transaction((t) async {
      final had = await t.query('visit_hearts', where: "direction = 'in' AND heart_id = ?", whereArgs: [note.heartId]);
      if (had.isNotEmpty) throw TourError('這顆愛心已經收進紀念簿了');
      await _insert(t, 'in', note);
      return Heart(note, clock());
    });
  }

  Future<List<Heart>> received() async => (await db.query('visit_hearts', where: "direction = 'in'", orderBy: 'id DESC')).map(Heart.fromRow).toList();
}
