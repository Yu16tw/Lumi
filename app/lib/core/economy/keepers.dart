/// 小店長: which friend looks after which building. One friend keeps one
/// building and one building has one keeper (table `shop_keepers`). Keeping adds
/// no bonus of its own: only a building of the friend's own kind also sends it
/// to work in `stations`, as before.
library;

import 'package:sqflite/sqflite.dart';

import '../cozy/thanks.dart';
import '../island.dart' show BuildingDef, IslandError;
import 'repo.dart';
import 'rules.dart';
import 'surprises.dart';

/// The place each friend likes best. The first time they keep it, a postcard
/// arrives.
const kKeeperHome = <String, String>{
  'lumia': 'star_post_office',
  'puffy': 'magic_greenhouse',
  'fiona': 'crystal_lamp',
  'noah': 'potion_lab',
  'milulu': 'rainbow_slide',
  'yulian': 'star_observatory',
  'nimo': 'nap_pod',
  'vera': 'reading_nook',
  'doris': 'cafe_cart',
  'chichiro': 'water_wheel',
};

class Keeper {
  final String friend, defId;
  final int placementId, since;
  const Keeper({required this.friend, required this.placementId, required this.defId, required this.since});
}

/// Friend id -> where it keeps shop. A building that was put away (or replaced
/// by another layout) is simply left out: that friend is out strolling.
Future<Map<String, Keeper>> loadKeepers(DatabaseExecutor db) async {
  final rows = await db.rawQuery('SELECT k.creature_id, k.placement_id, k.building_def_id, k.since FROM shop_keepers k '
      'JOIN island_placements p ON p.id = k.placement_id AND p.building_def_id = k.building_def_id');
  return {
    for (final r in rows)
      r['creature_id'] as String: Keeper(
        friend: r['creature_id'] as String,
        placementId: r['placement_id'] as int,
        defId: r['building_def_id'] as String,
        since: r['since'] as int,
      ),
  };
}

/// Whether [def] is the kind of building [friend] has a skill for.
bool isOwnKind(String friend, BuildingDef? def) {
  final post = def == null ? null : postOfCategory[def.category];
  return post != null && friendSpecs[friend]?.post == post;
}

/// Only words and faces: a mood never changes what a building makes.
enum KeeperMood {
  happy('很開心'),
  focused('正專心'),
  easy('很悠哉'),
  sleepy('有點想睡'),
  curious('好奇地看看');

  final String zh;
  const KeeperMood(this.zh);
}

KeeperMood keeperMood(String friend, BuildingDef def, int hour) {
  final awake = friendSpecs[friend]?.bestHours.contains(hour) ?? false;
  if (!awake && (hour >= 22 || hour < 6)) return KeeperMood.sleepy;
  if (kKeeperHome[friend] == def.id) return KeeperMood.happy;
  if (awake) return isOwnKind(friend, def) ? KeeperMood.focused : KeeperMood.happy;
  return hour < 12 ? KeeperMood.curious : KeeperMood.easy;
}

/// Puts [friend] in charge of a placed building, in one transaction. Whoever
/// kept it before goes strolling. Returns true when this was the friend's first
/// time at its favourite place and a postcard was sent.
Future<bool> assignKeeper(EconomyRepo repo, String friend, int placementId) => repo.db.transaction((t) async {
      if (!friendSpecs.containsKey(friend)) throw IslandError('找不到這位朋友');
      final rows = await t.query('island_placements', where: 'id = ?', whereArgs: [placementId]);
      final def = rows.isEmpty ? null : repo.catalog[rows.first['building_def_id'] as String];
      if (def == null) throw IslandError('找不到這棟建築');

      final old = await t.query('shop_keepers', where: 'creature_id = ? OR placement_id = ?', whereArgs: [friend, placementId]);
      if (old.any((r) => r['creature_id'] == friend && r['placement_id'] == placementId && r['building_def_id'] == def.id)) {
        return false;
      }

      final works = isOwnKind(friend, def);
      final leaving = _working(repo, old)..remove(works ? friend : null);
      await _setStations(repo, t, add: works ? friend : null, remove: leaving);

      final now = repo.clock().millisecondsSinceEpoch;
      await t.delete('shop_keepers', where: 'creature_id = ? OR placement_id = ?', whereArgs: [friend, placementId]);
      await t.insert('shop_keepers', {'creature_id': friend, 'placement_id': placementId, 'building_def_id': def.id, 'since': now});

      if (kKeeperHome[friend] != def.id) return false;
      final card = thanksCards.indexWhere((c) => c.from == friend, kShopThanksStart);
      final sent = await t.query('letters', where: 'kind = ? AND letter = ?', whereArgs: [MailKind.thanks.name, card]);
      if (card < 0 || sent.isNotEmpty) return false;
      // a postcard is already open: it waits in the collection, not as a chore
      await t.insert('letters', {'kind': MailKind.thanks.name, 'letter': card, 'bundle_json': '{}', 'arrived_at': now, 'opened_at': now});
      return true;
    });

/// Lets [friend] go strolling again.
Future<void> restKeeper(EconomyRepo repo, String friend) => repo.db.transaction((t) async {
      final old = await t.query('shop_keepers', where: 'creature_id = ?', whereArgs: [friend]);
      await _setStations(repo, t, remove: _working(repo, old));
      await t.delete('shop_keepers', where: 'creature_id = ?', whereArgs: [friend]);
    });

/// The friends among [rows] that are at work only because of that building.
Set<String> _working(EconomyRepo repo, List<Map<String, Object?>> rows) => {
      for (final r in rows)
        if (isOwnKind(r['creature_id'] as String, repo.catalog[r['building_def_id'] as String])) r['creature_id'] as String,
    };

/// Changes who is at work. A bonus changes what is made, so everything ready is
/// harvested at the old bonus first, as [EconomyRepo.setWorking] does.
Future<void> _setStations(EconomyRepo repo, Transaction t, {String? add, required Set<String> remove}) async {
  final on = {for (final r in await t.query('stations')) r['creature_id'] as String};
  final off = remove.intersection(on);
  final join = add != null && !on.contains(add);
  if (off.isEmpty && !join) return;
  await repo.harvestAllIn(t);
  for (final f in off) {
    await t.delete('stations', where: 'creature_id = ?', whereArgs: [f]);
  }
  if (join) {
    await t.execute('INSERT OR IGNORE INTO stations(creature_id, since) VALUES(?, ?)', [add, repo.clock().millisecondsSinceEpoch]);
  }
}
