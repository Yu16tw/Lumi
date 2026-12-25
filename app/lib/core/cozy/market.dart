/// 雲海小市集: what is on the shelf and how it is paid for. Everything is
/// always there at the same price; the weekly window only picks six to show
/// first. One purchase is one transaction, and each thing is taken home once.
library;

import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../economy/repo.dart' show NotEnough, Order;
import '../economy/rules.dart';
import '../island.dart' show IslandError, IslandRepo;
import '../note_book.dart' show notePapers;
import 'items.dart';

/// Hair clips go on the shelf together with the wardrobe.
const kClipsOnShelf = false;

/// `theme` of a trinket that came from the market.
const kMarketTheme = 'market';

/// How many things the window shows each week.
const kWindowSize = 6;

/// The sound a music sheet plays, as named in the audio manifest.
String sheetSound(String itemId) => switch (itemId) {
      'sheet_dawn' => 'bgm_dawn_main',
      'sheet_day' => 'bgm_day_main',
      'sheet_dusk' => 'bgm_dusk_main',
      'sheet_night' => 'bgm_night_main',
      _ => 'motif_${itemId.substring('sheet_'.length)}',
    };

/// The things this build can really hand over: a sheet needs its sound file,
/// a paper needs to be known to the note book (or a saved note would lose it).
List<CozyItem> marketShelf({required bool Function(String sound) hasSound}) => [
      for (final i in cozyItems)
        if (switch (i.kind) {
          CozyKind.trinket => true,
          CozyKind.paper => notePapers.containsKey(i.id),
          CozyKind.sheet => hasSound(sheetSound(i.id)),
          CozyKind.headwear => kClipsOnShelf,
        })
          i,
    ];

/// This week's window: the next [kWindowSize] of [shelf], turning on Mondays.
List<CozyItem> marketWindow(DateTime now, List<CozyItem> shelf) {
  if (shelf.length <= kWindowSize) return shelf;
  // 5 January 2026 was a Monday; UTC days have no daylight saving gaps
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(2026, 1, 5)).inDays;
  final start = (days / 7).floor() * kWindowSize % shelf.length;
  return [for (var i = 0; i < kWindowSize; i++) shelf[(start + i) % shelf.length]];
}

class MarketState {
  final int starlight;
  final Set<String> owned;

  /// Workshop goods that no waiting order asks for.
  final Map<String, int> spare;
  const MarketState(this.starlight, this.owned, this.spare);

  bool canPayStars(CozyItem i) => starlight >= i.starlight;
  bool canPayGoods(CozyItem i) => (spare[i.recipeId] ?? 0) >= i.goodsCount;
}

Future<Map<String, int>> _spare(DatabaseExecutor t) async {
  final left = {for (final r in await t.query('goods')) r['recipe_id'] as String: r['amount'] as int};
  for (final o in (await t.query('academy_orders', where: 'delivered_at IS NULL')).map(Order.fromRow)) {
    for (final e in o.wants.entries) {
      if (left.containsKey(e.key)) left[e.key] = math.max(0, left[e.key]! - e.value);
    }
  }
  return left;
}

Future<Set<String>> _owned(DatabaseExecutor t) async => {
      for (final table in const ['cozy_trinkets', 'cozy_unlocks'])
        for (final r in await t.query(table, columns: ['item_id'])) r['item_id'] as String,
    };

/// The music sheets already at home, in shelf order.
Future<List<CozyItem>> ownedSheets(Database db) async {
  final owned = await _owned(db);
  return [for (final i in cozyItems) if (i.kind == CozyKind.sheet && owned.contains(i.id)) i];
}

Future<MarketState> loadMarket(Database db) =>
    db.transaction((t) async => MarketState(await IslandRepo.starlightOf(t), await _owned(t), await _spare(t)));

/// Takes [item] home, paid in starlight or with its workshop goods. Returns
/// false, charging nothing, when it is already there (a second tap). Throws
/// [NotEnough] when there is not enough yet; nothing changes then.
Future<bool> buyMarketItem(Database db, CozyItem item, {required bool withGoods, required DateTime now}) => db.transaction((t) async {
      if (item.kind == CozyKind.headwear && !kClipsOnShelf) throw IslandError('這件還沒上架');
      if ((await _owned(t)).contains(item.id)) return false;

      if (withGoods) {
        final have = (await _spare(t))[item.recipeId] ?? 0;
        if (have < item.goodsCount) throw NotEnough(recipeById[item.recipeId]!.nameZh, item.goodsCount - have);
        await t.execute('UPDATE goods SET amount = amount - ? WHERE recipe_id = ?', [item.goodsCount, item.recipeId]);
      } else {
        final have = await IslandRepo.starlightOf(t);
        if (have < item.starlight) throw NotEnough(resNames[Res.starlight]!, item.starlight - have);
        // as IslandRepo spends; no UPSERT, which Android 7's SQLite lacks
        await t.execute('INSERT OR IGNORE INTO progress(key, value) VALUES(?, 0)', ['starlight_spent']);
        await t.execute('UPDATE progress SET value = value + ? WHERE key = ?', [item.starlight, 'starlight_spent']);
      }

      final at = now.millisecondsSinceEpoch;
      if (item.kind == CozyKind.trinket) {
        await t.insert('cozy_trinkets', {'item_id': item.id, 'theme': kMarketTheme, 'obtained_at': at});
      } else {
        await t.insert('cozy_unlocks', {'item_id': item.id, 'kind': item.kind.name, 'obtained_at': at});
      }
      return true;
    });
