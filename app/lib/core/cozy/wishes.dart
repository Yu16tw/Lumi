/// 溫柔小願望: a friend drops by with a small wish (table `visitor_wishes`).
/// A wish waits as long as it likes: it has no date to be done by and nothing
/// is ever taken for leaving it alone.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../economy/first_loop.dart';
import '../economy/repo.dart';
import '../economy/surprises.dart';
import '../island.dart' show IslandError;
import 'thanks.dart';

const kWishAsset = 'assets/data/wishes_v1.json';

/// At most this many friends wait at once.
const kWishSlots = 2;

/// The quiet time after a visit before someone new may drop by.
const kWishRest = Duration(hours: 4);

const kWishAffinity = 2;

class Wish {
  final String id, friend, text;
  final WishKind kind;

  /// Position of its postcard in [thanksCards].
  final int card;

  /// Building categories a walk may lead to; empty means any building.
  final List<String> places;
  const Wish(this.id, this.friend, this.kind, this.text, this.card, this.places);
}

/// The thirty wishes. Ids are stored: never change or reuse one. Their order
/// matches the first thirty postcards.
class WishBook {
  WishBook._(this.all) : byId = {for (final w in all) w.id: w};
  final List<Wish> all;
  final Map<String, Wish> byId;

  static WishBook? _kept;

  static WishBook parse(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    if (m['format'] != 'lumi-wishes') throw const FormatException('not a wish file');
    final list = (m['wishes'] as List).cast<Map<String, dynamic>>();
    return WishBook._([
      for (final (i, w) in list.indexed)
        Wish(w['id'] as String, w['friend'] as String, WishKind.values.byName(w['kind'] as String), w['text'] as String, i,
            (w['places'] as List?)?.cast<String>() ?? const []),
    ]);
  }

  static Future<WishBook> load([AssetBundle? bundle]) async =>
      _kept ??= parse(await (bundle ?? rootBundle).loadString(kWishAsset, cache: false));
}

/// One friend who is waiting.
class Visit {
  final int id, arrivedAt;
  final Wish wish;

  /// Where a walk leads; null for other wishes, or when nothing fits just now.
  final int? placementId;

  /// Whether it can be granted with what is on the island now.
  final bool ready;
  const Visit(this.id, this.wish, this.arrivedAt, {this.placementId, this.ready = true});
}

/// What can be done right now.
class _World {
  final Map<String, int> goods;

  /// Placement id -> building category, oldest first.
  final Map<int, String> places;

  /// False until the first order is handed in: that piece is not for giving.
  final bool treats;
  const _World(this.goods, this.places, this.treats);

  int? placeFor(Wish w) => places.entries.where((p) => w.places.isEmpty || w.places.contains(p.value)).firstOrNull?.key;

  bool can(Wish w) => switch (w.kind) {
        WishKind.treat => treats && goods.isNotEmpty,
        WishKind.walk => placeFor(w) != null,
        WishKind.sit || WishKind.play || WishKind.photo => true,
      };

  Visit visit(int id, Wish w, int arrivedAt) =>
      Visit(id, w, arrivedAt, placementId: w.kind == WishKind.walk ? placeFor(w) : null, ready: can(w));
}

class WishRepo {
  WishRepo(this.economy, this.book, {math.Random? random}) : random = random ?? math.Random();
  final EconomyRepo economy;
  final WishBook book;
  final math.Random random;

  Database get db => economy.db;
  int get _now => economy.clock().millisecondsSinceEpoch;

  Future<_World> _world(DatabaseExecutor t) async => _World(
        {for (final r in await t.query('goods', where: 'amount > 0', orderBy: 'recipe_id')) r['recipe_id'] as String: r['amount'] as int},
        {
          for (final r in await t.query('island_placements', columns: ['id', 'building_def_id'], orderBy: 'id'))
            if (economy.catalog[r['building_def_id'] as String] case final def?) r['id'] as int: def.category,
        },
        !(await economy.firstStep(t)).beforeHandIn,
      );

  /// Wishes from a newer version are left in the table and not shown.
  Future<List<Visit>> _waiting(DatabaseExecutor t, _World world) async => [
        for (final r in await t.query('visitor_wishes', where: 'granted_at IS NULL', orderBy: 'id'))
          if (book.byId[r['wish_id']] case final w?) world.visit(r['id'] as int, w, r['arrived_at'] as int),
      ];

  /// Who is waiting. Changes nothing.
  Future<List<Visit>> waiting() => db.transaction((t) async => _waiting(t, await _world(t)));

  /// The goods that can be given as a treat: recipe id -> how many.
  Future<Map<String, int>> treats() => db.transaction((t) async => (await _world(t)).goods);

  /// For when the island opens: at most one new friend drops by, if there is
  /// room and the last visit is a while ago. Returns everyone waiting.
  Future<List<Visit>> arrive() => db.transaction((t) async {
        final world = await _world(t);
        final now = _waiting(t, world);
        final here = await now;
        if (here.length >= kWishSlots || !await _rested(t)) return here;
        final w = await _pick(t, world, taken: {for (final v in here) v.wish.friend});
        if (w == null) return here;
        final at = _now;
        final id = await t.insert('visitor_wishes', {'creature_id': w.friend, 'wish_id': w.id, 'arrived_at': at});
        return [...here, world.visit(id, w, at)];
      });

  /// Measured in either direction, so a clock that was turned back does not
  /// keep friends away for long.
  Future<bool> _rested(DatabaseExecutor t) async {
    final came = await t.query('visitor_wishes', columns: ['arrived_at'], orderBy: 'id DESC', limit: 1);
    final done = await t.query('visitor_wishes', columns: ['granted_at'], where: 'granted_at IS NOT NULL', orderBy: 'granted_at DESC', limit: 1);
    final times = [if (came.isNotEmpty) came.first['arrived_at'] as int, if (done.isNotEmpty) done.first['granted_at'] as int];
    if (times.isEmpty) return true;
    final last = times.reduce(math.max);
    return (_now - last).abs() >= kWishRest.inMilliseconds;
  }

  /// A doable wish of a friend who is not already here. Wishes whose postcard is
  /// not in the collection yet come first.
  Future<Wish?> _pick(DatabaseExecutor t, _World world, {required Set<String> taken, String? not}) async {
    final can = [
      for (final w in book.all)
        if (w.id != not && !taken.contains(w.friend) && world.can(w)) w,
    ];
    if (can.isEmpty) return null;
    final have = {
      for (final r in await t.query('letters', columns: ['letter'], where: 'kind = ?', whereArgs: [MailKind.thanks.name])) r['letter'] as int?,
    };
    final fresh = can.where((w) => !have.contains(w.card)).toList();
    final from = fresh.isEmpty ? can : fresh;
    return from[random.nextInt(from.length)];
  }

  /// 「換一個」: another wish, from the same friend if there is one. Costs
  /// nothing. Returns false when there is nothing else to wish for just now.
  Future<bool> swap(int visitId) => db.transaction((t) async {
        final world = await _world(t);
        final here = await _waiting(t, world);
        final old = here.where((v) => v.id == visitId).firstOrNull;
        if (old == null) return false;
        final others = {for (final v in here) if (v.id != visitId) v.wish.friend};
        final friends = {for (final w in book.all) w.friend};
        final next = await _pick(t, world, taken: friends.difference({old.wish.friend}), not: old.wish.id) ??
            await _pick(t, world, taken: others, not: old.wish.id);
        if (next == null) return false;
        await t.update('visitor_wishes', {'creature_id': next.friend, 'wish_id': next.id}, where: 'id = ?', whereArgs: [visitId]);
        return true;
      });

  /// Grants a wish: the treat, the friendship and the postcard in one
  /// transaction. The postcard is stored already opened, so it never counts as
  /// unread. Null when this visit was already granted.
  Future<ThanksCard?> grant(int visitId, {String? recipeId}) => db.transaction((t) async {
        final rows = await t.query('visitor_wishes', where: 'id = ? AND granted_at IS NULL', whereArgs: [visitId]);
        final w = rows.isEmpty ? null : book.byId[rows.first['wish_id']];
        final card = thanksAt(w?.card);
        if (w == null || card == null) return null;
        final now = _now;
        if (w.kind == WishKind.treat) {
          final given = recipeId == null
              ? 0
              : await t.rawUpdate('UPDATE goods SET amount = amount - 1 WHERE recipe_id = ? AND amount > 0', [recipeId]);
          if (given == 0) throw IslandError('這件剛好用掉了，換一件看看');
        }
        await t.rawInsert('INSERT OR IGNORE INTO creature_bonds(creature, affinity, updated_at) VALUES(?, 0, ?)', [w.friend, now]);
        await t.rawUpdate('UPDATE creature_bonds SET affinity = affinity + ?, updated_at = ? WHERE creature = ?', [kWishAffinity, now, w.friend]);
        final sent = await t.query('letters', where: 'kind = ? AND letter = ?', whereArgs: [MailKind.thanks.name, w.card]);
        if (sent.isEmpty) {
          await t.insert('letters', {'kind': MailKind.thanks.name, 'letter': w.card, 'bundle_json': '{}', 'arrived_at': now, 'opened_at': now});
        }
        await t.update('visitor_wishes', {'granted_at': now}, where: 'id = ?', whereArgs: [visitId]);
        return card;
      });
}
