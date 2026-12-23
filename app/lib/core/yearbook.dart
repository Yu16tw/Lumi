import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'island.dart';
import 'models.dart';

/// One month of 雲島年鑑, counted from what the app already keeps. It only
/// counts what happened: nothing here knows what was missed.
class MonthPage {
  final DateTime month;

  /// Reminders marked done, by the day they were due.
  final int done;

  /// The friend who came along for the most of them, and how many.
  final String? friend;
  final int friendDone;

  /// Orders handed in, the workshop pieces that went with them, letters opened.
  final int orders, pieces, letters;

  /// As things stand today (the app does not date them).
  final int zones, buildings, inStore;

  const MonthPage({
    required this.month,
    this.done = 0,
    this.friend,
    this.friendDone = 0,
    this.orders = 0,
    this.pieces = 0,
    this.letters = 0,
    this.zones = 0,
    this.buildings = 0,
    this.inStore = 0,
  });

  static Future<MonthPage> read(Database db, DateTime month, {required Set<String> friendIds}) => db.transaction((t) async {
        final from = DateTime(month.year, month.month), to = DateTime(month.year, month.month + 1);
        final occ = [occKey(from), occKey(to)];
        final ms = [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch];
        Future<int> one(String sql, [List<Object?> args = const []]) async => Sqflite.firstIntValue(await t.rawQuery(sql, args)) ?? 0;

        final companions = await t.rawQuery(
            'SELECT r.companion AS c, COUNT(*) AS n FROM reminder_logs l JOIN reminders r ON r.id = l.reminder_id '
            'WHERE l.status = ? AND l.occurrence >= ? AND l.occurrence < ? GROUP BY r.companion ORDER BY n DESC, c',
            ['done', ...occ]);
        final top = companions.where((r) => friendIds.contains(r['c'])).firstOrNull;

        var pieces = 0, orders = 0;
        for (final o in await t.query('academy_orders',
            columns: ['wants_json'], where: 'delivered_at >= ? AND delivered_at < ?', whereArgs: ms)) {
          orders++;
          try {
            pieces += (jsonDecode(o['wants_json'] as String) as Map).values.fold<int>(0, (a, v) => a + (v as num).toInt());
          } catch (_) {
            // an unreadable order still counts as handed in
          }
        }

        return MonthPage(
          month: from,
          done: await one('SELECT COUNT(*) FROM reminder_logs WHERE status = ? AND occurrence >= ? AND occurrence < ?', ['done', ...occ]),
          friend: top?['c'] as String?,
          friendDone: (top?['n'] as int?) ?? 0,
          orders: orders,
          pieces: pieces,
          letters: await one('SELECT COUNT(*) FROM letters WHERE opened_at >= ? AND opened_at < ?', ms),
          zones: (await IslandRepo.unlockedZonesIn(t)).length,
          buildings: await one('SELECT COUNT(*) FROM island_inventory WHERE owned_count > ?', [0]),
          inStore: await one('SELECT SUM(amount) FROM goods WHERE recipe_id <> ?', ['moon_petal']),
        );
      });
}
