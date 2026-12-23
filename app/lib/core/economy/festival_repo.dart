/// What festivals keep in the database (the v10 tables festival_log,
/// festival_recipes and festival_souvenirs). Every function runs inside the
/// caller's transaction. Rows are only ever added or counted up.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../festival.dart';
import 'rules.dart' show Recipe;

Future<void> _enter(DatabaseExecutor t, Festival f, String season, int now) => t.execute(
    'INSERT OR IGNORE INTO festival_log(season_key, festival, joined_at, orders_done) VALUES(?, ?, ?, 0)', [season, f.name, now]);

/// A visit during a festival: its two recipes are learned, for good, and the
/// special orders that are due go on the board.
Future<void> visitFestival(DatabaseExecutor t, DateTime at, math.Random rng) async {
  final f = festivalAt(at);
  if (f == null) return;
  final now = at.millisecondsSinceEpoch, season = f.seasonKey(at);
  await _enter(t, f, season, now);
  for (final r in recipesOf(f)) {
    await t.execute('INSERT OR IGNORE INTO festival_recipes(recipe_id, learned_at) VALUES(?, ?)', [r.id, now]);
  }
  // orders left over from another festival never block the one that is on
  var open = 0;
  for (final o in await t.query('academy_orders', columns: ['wants_json'], where: "delivered_at IS NULL AND kind = 'festival'")) {
    if (_festivalOfOrder(jsonDecode(o['wants_json'] as String) as Map) == f) open++;
  }
  final row = await t.query('festival_log', columns: ['last_order_at'], where: 'season_key = ?', whereArgs: [season]);
  final last = row.first['last_order_at'] as int?;
  while (festivalOrderDue(open: open, lastDoneAt: last, now: now)) {
    final o = draftFestivalOrder(rng, f);
    await t.insert('academy_orders', {
      'kind': o.kind.name,
      'customer': o.customer,
      'wants_json': jsonEncode(o.wants),
      'starlight': o.starlight,
      'xp': o.xp,
      'created_at': now,
    });
    open++;
  }
}

Festival? _festivalOfOrder(Map<dynamic, dynamic> wants) => wants.isEmpty ? null : festivalOfRecipe(wants.keys.first as String);

/// Counts a handed-in festival order and gives the keepsake and its picture
/// frame once enough have come together, over any number of years.
Future<void> countFestivalOrder(DatabaseExecutor t, Map<String, int> wants, DateTime at) async {
  final f = _festivalOfOrder(wants);
  if (f == null) return;
  final now = at.millisecondsSinceEpoch;
  // handed in after the festival: it still counts, for the last one visited
  var season = f.seasonKey(at);
  if (!f.covers(at)) {
    final past = await t.query('festival_log', columns: ['season_key'], where: 'festival = ?', whereArgs: [f.name], orderBy: 'joined_at DESC', limit: 1);
    if (past.isNotEmpty) season = past.first['season_key'] as String;
  }
  await _enter(t, f, season, now);
  await t.execute('UPDATE festival_log SET orders_done = orders_done + 1, last_order_at = ? WHERE season_key = ?', [now, season]);
  if ((await festivalOrdersDone(t, f)) < kSouvenirOrders) return;
  await t.execute('INSERT OR IGNORE INTO festival_souvenirs(item_id, festival, obtained_at) VALUES(?, ?, ?)', [f.souvenirId, f.name, now]);
  await t.execute('INSERT OR IGNORE INTO progress(key, value) VALUES(?, ?)', [f.frameKey, now]);
}

/// The building that also teaches the snow recipes, in this version or a later
/// one: it is not in the catalog yet. The id is kept in player data.
const kCocoaStand = 'cocoa_stand';

/// The snow look or the cocoa stand teaches the two winter recipes at any time
/// of the year. No visit is noted and no order is drawn: that stays with the
/// festival. Returns the recipes that are new.
Future<List<Recipe>> learnSnowRecipes(DatabaseExecutor t, int now) async {
  final known = await learnedFestivalRecipes(t);
  final fresh = [for (final r in recipesOf(Festival.winter)) if (!known.contains(r.id)) r];
  for (final r in fresh) {
    await t.execute('INSERT OR IGNORE INTO festival_recipes(recipe_id, learned_at) VALUES(?, ?)', [r.id, now]);
  }
  return fresh;
}

/// Orders of this festival handed in, all years together.
Future<int> festivalOrdersDone(DatabaseExecutor t, Festival f) async =>
    Sqflite.firstIntValue(await t.rawQuery('SELECT SUM(orders_done) FROM festival_log WHERE festival = ?', [f.name])) ?? 0;

Future<Set<String>> learnedFestivalRecipes(DatabaseExecutor t) async =>
    {for (final r in await t.query('festival_recipes', columns: ['recipe_id'])) r['recipe_id'] as String};
