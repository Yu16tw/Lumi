// Friendship milestones of v1.5.0: a keepsake, a postcard frame, a few hidden
// lines and one long letter. A reward is given once and never taken back.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

const kBondAsset = 'assets/data/friends_bond_v1.json';

enum BondKind {
  keepsake(20, '專屬小擺飾'),
  frame(50, '角色相框'),
  talk(100, '隱藏對話'),
  letter(180, '一封長信');

  final int affinity;
  final String nameZh;
  const BondKind(this.affinity, this.nameZh);
  static BondKind? at(int affinity) => values.where((k) => k.affinity == affinity).firstOrNull;
}

/// Said for a milestone that has not been reached. No numbers, nothing to chase.
const kBondLockedLine = '再熟一點，牠會想給你看一樣東西';

/// `letters.letter` of a long letter is a position in this list. Frozen.
const kBondFriends = ['lumia', 'puffy', 'fiona', 'noah', 'milulu', 'yulian', 'nimo', 'vera', 'doris', 'chichiro'];

String keepsakeId(String creature) => 'keepsake_$creature';
String friendFrameKey(String creature) => 'frame_friend_$creature';

/// The words that come with the rewards, and what friends say on their daily round.
class BondBook {
  BondBook._(this._friends);
  final Map<String, dynamic> _friends;

  static BondBook? _kept;
  static BondBook? get kept => _kept;

  static BondBook parse(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    if (m['format'] != 'lumi-friends-bond') throw const FormatException('not a bond file');
    return BondBook._(m['friends'] as Map<String, dynamic>);
  }

  static Future<BondBook> load([AssetBundle? bundle]) async =>
      _kept ??= parse(await (bundle ?? rootBundle).loadString(kBondAsset, cache: false));

  Map<String, dynamic> _of(String id) => (_friends[id] as Map?)?.cast<String, dynamic>() ?? const {};
  String keepsakeName(String id) => _of(id)['keepsake'] as String? ?? '小擺飾';
  List<String> routine(String id, String slot) => ((_of(id)['routine'] as Map?)?[slot] as List?)?.cast<String>() ?? const [];
  List<String> secrets(String id) => (_of(id)['secret'] as List?)?.cast<String>() ?? const [];

  /// The long letter at [index] of [kBondFriends]; a letter from a newer
  /// version still opens, with a gentle stand-in.
  ({String from, String title, String text}) letter(int? index) {
    final id = index != null && index >= 0 && index < kBondFriends.length ? kBondFriends[index] : null;
    final l = id == null ? null : (_of(id)['letter'] as Map?);
    return (
      from: id ?? 'lumia',
      title: l?['title'] as String? ?? '一封長信',
      text: l?['text'] as String? ?? '這封信的字要更新後才看得到，它會一直收在這裡。',
    );
  }
}

class BondReward {
  final String creature;
  final BondKind kind;
  const BondReward(this.creature, this.kind);
}

class BondRepo {
  BondRepo(this.db, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final Database db;
  final DateTime Function() clock;

  /// Hands out everything that is due. Safe to call at any time: each reward is
  /// given once. Old friendships get all of theirs at once, except the long
  /// letters, which arrive one a day.
  Future<List<BondReward>> award() => db.transaction((t) async {
        final now = clock(), ms = now.millisecondsSinceEpoch;
        final given = <String>{
          for (final r in await t.query('bond_rewards')) '${r['creature_id']}:${r['milestone']}',
        };
        final fresh = <BondReward>[];
        for (final r in await t.query('creature_bonds', orderBy: 'creature')) {
          final id = r['creature'] as String?, affinity = (r['affinity'] as num?)?.toInt() ?? 0;
          if (id == null || !kBondFriends.contains(id)) continue;
          for (final k in BondKind.values) {
            if (affinity < k.affinity || given.contains('$id:${k.affinity}')) continue;
            await t.insert('bond_rewards', {'creature_id': id, 'milestone': k.affinity, 'unlocked_at': ms},
                conflictAlgorithm: ConflictAlgorithm.ignore);
            if (k == BondKind.keepsake) {
              await t.insert('friend_keepsakes', {'item_id': keepsakeId(id), 'creature_id': id, 'obtained_at': ms},
                  conflictAlgorithm: ConflictAlgorithm.ignore);
            } else if (k == BondKind.frame) {
              await t.insert('progress', {'key': friendFrameKey(id), 'value': ms}, conflictAlgorithm: ConflictAlgorithm.ignore);
            }
            fresh.add(BondReward(id, k));
          }
        }
        await _post(t, now);
        return fresh;
      });

  Future<void> _post(DatabaseExecutor t, DateTime now) async {
    final sent = await t.query('letters', columns: ['letter', 'arrived_at'], where: 'kind = ?', whereArgs: ['bond']);
    final midnight = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    if (sent.any((r) => (r['arrived_at'] as int) >= midnight)) return;
    final have = {for (final r in sent) r['letter'] as int?};
    final waiting = await t.query('bond_rewards',
        where: 'milestone = ?', whereArgs: [BondKind.letter.affinity], orderBy: 'unlocked_at, creature_id');
    for (final r in waiting) {
      final i = kBondFriends.indexOf(r['creature_id'] as String);
      if (i < 0 || have.contains(i)) continue;
      await t.insert('letters', {'kind': 'bond', 'letter': i, 'bundle_json': '{}', 'arrived_at': now.millisecondsSinceEpoch});
      return;
    }
  }

  /// Rewards that have not been shown to the player yet.
  Future<List<BondReward>> unseen() async => [
        for (final r in await db.query('bond_rewards', where: 'seen_at IS NULL', orderBy: 'milestone, creature_id'))
          if (BondKind.at(r['milestone'] as int) case final k?) BondReward(r['creature_id'] as String, k),
      ];

  Future<void> markSeen() =>
      db.update('bond_rewards', {'seen_at': clock().millisecondsSinceEpoch}, where: 'seen_at IS NULL');

  /// Friends who have started to tell their secrets.
  Future<Set<String>> confidants() async => {
        for (final r in await db.query('bond_rewards', columns: ['creature_id'], where: 'milestone = ?', whereArgs: [BondKind.talk.affinity]))
          r['creature_id'] as String,
      };
}
