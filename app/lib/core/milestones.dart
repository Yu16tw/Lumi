import 'package:sqflite/sqflite.dart';

import 'economy/rules.dart';
import 'island.dart';

/// Everything collected so far. Sums only ever grow: nothing here knows about
/// missed days, streaks or anything left undone.
class Milestones {
  final int starlight, zones, buildings, notices, orders, notes, letters, level, games;

  /// Most petted friends first, only those that have been met.
  final List<({String id, int affinity})> friends;
  final Map<String, int> unlocked;
  const Milestones({
    required this.starlight,
    required this.zones,
    required this.buildings,
    required this.notices,
    required this.orders,
    required this.notes,
    required this.letters,
    required this.level,
    required this.games,
    required this.friends,
    required this.unlocked,
  });

  static Future<Milestones> read(Database db, {required Set<String> friendIds, required int catalogSize}) => db.transaction((t) async {
        Future<int> one(String sql, [List<Object?> args = const []]) async => Sqflite.firstIntValue(await t.rawQuery(sql, args)) ?? 0;
        final open = await IslandRepo.unlockedZonesIn(t);
        final bonds = await t.query('creature_bonds', where: 'affinity > ?', whereArgs: [0], orderBy: 'affinity DESC, updated_at DESC');
        return Milestones(
          // reminders and island together; what was spent stays part of the story
          starlight: await one('SELECT SUM(value) FROM progress WHERE key IN (?, ?)', ['stardust', 'starlight_island']),
          zones: open.length,
          buildings: (await one('SELECT COUNT(*) FROM island_inventory WHERE owned_count > ?', [0])).clamp(0, catalogSize),
          notices: await one('SELECT COUNT(*) FROM reminder_logs WHERE status = ?', ['done']),
          orders: await one('SELECT COUNT(*) FROM academy_orders WHERE delivered_at IS NOT NULL'),
          notes: await one('SELECT COUNT(*) FROM notes'),
          letters: await one('SELECT COUNT(*) FROM letters WHERE opened_at IS NOT NULL'),
          level: levelForXp(await one('SELECT value FROM economy_state WHERE key = ?', ['xp'])),
          games: await one('SELECT SUM(plays) FROM minigame_records'),
          friends: [
            for (final b in bonds)
              if (friendIds.contains(b['creature'])) (id: b['creature'] as String, affinity: b['affinity'] as int),
          ],
          unlocked: {for (final a in await t.query('achievements')) a['key'] as String: a['unlocked_at'] as int},
        );
      });
}

/// A soft goal on the wall: how far, and when it is reached. Never late.
class Goal {
  final String id, title, unit;
  final List<int> steps;
  final int Function(Milestones m) value;
  const Goal(this.id, this.title, this.unit, this.steps, this.value);

  int reached(int v) => steps.where((s) => v >= s).length;

  /// The next step, or the last one when everything is reached.
  int next(int v) => steps.firstWhere((s) => v < s, orElse: () => steps.last);
}

final goals = <Goal>[
  Goal('starlight', '收藏星光', '點', const [100, 500, 2000, 8000, 30000], (m) => m.starlight),
  Goal('zones', '開拓雲海', '區', const [5, 8, 12, 16, 21, 26], (m) => m.zones),
  Goal('buildings', '蒐集建築', '種', const [5, 20, 40, 70, 100], (m) => m.buildings),
  Goal('notices', '完成委託', '次', const [1, 10, 50, 100, 300], (m) => m.notices),
  Goal('orders', '學院訂單', '張', const [1, 10, 40, 100], (m) => m.orders),
  Goal('notes', '寫下手札', '篇', const [1, 5, 20, 60], (m) => m.notes),
  Goal('letters', '拆開信件', '封', const [1, 10, 30, 50], (m) => m.letters),
  Goal('games', '悠閒遊戲', '回', const [1, 10, 30], (m) => m.games),
];
