/// What a basket of stars brings home. Writes only `minigame_records`,
/// `economy_state`, `cozy_unlocks`, `cozy_trinkets` and the starlight itself.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../economy/repo.dart';
import '../economy/rules.dart';
import '../island.dart' show IslandRepo;
import '../star_fishing.dart';
import 'items.dart';

/// `economy_state` key: stars ever caught.
const kStarsCaughtKey = 'stars_caught';

/// `cozy_unlocks.kind` of a bottle that was found.
const kBottleKind = 'bottle';

/// `cozy_trinkets.theme` of an ornament from the little market.
const kMarketTheme = 'market';

class Bottle {
  final String id, text;
  const Bottle(this.id, this.text);
}

/// The notes in the drifting bottles, in the order they are found.
Future<List<Bottle>> loadBottles([AssetBundle? bundle]) async => [
      for (final m in jsonDecode(await (bundle ?? rootBundle).loadString('assets/data/bottles_v1.json')) as List)
        Bottle((m as Map<String, dynamic>)['id'] as String, m['text'] as String),
    ];

/// Ids of the bottles already at home.
Future<Set<String>> foundBottles(DatabaseExecutor db) async =>
    {for (final r in await db.query('cozy_unlocks', columns: ['item_id'], where: 'kind = ?', whereArgs: [kBottleKind])) r['item_id'] as String};

class Basket {
  /// Starlight of the basket itself plus [extraLight].
  final Bundle bundle;
  final Bottle? bottle;
  final List<CozyItem> trinkets;

  /// Starlight given in place of ornaments that are all at home already.
  final int extraLight;
  final bool record;
  const Basket({required this.bundle, this.bottle, this.trinkets = const [], this.extraLight = 0, this.record = false});
}

/// Books a finished basket in one transaction. A basket of any size counts;
/// only a full one brings a bottle.
Future<Basket> finishFishing(EconomyRepo repo, int stars, List<Bottle> bottles) => repo.db.transaction((t) async {
      final score = stars.clamp(0, kBasketSize);
      final now = repo.clock();
      final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      Future<int> state(String key) async =>
          Sqflite.firstIntValue(await t.rawQuery('SELECT value FROM economy_state WHERE key = ?', [key])) ?? 0;
      // No UPSERT: old Android has no ON CONFLICT DO UPDATE.
      Future<void> setState(String key, int value) =>
          t.insert('economy_state', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);

      final rows = await t.query('minigame_records', where: 'game = ?', whereArgs: [Minigame.starfishing.name]);
      final old = rows.isEmpty ? null : rows.first;
      final before = old != null && old['day'] == day ? old['day_plays'] as int : 0;
      final best = old?['best'] as int? ?? 0;
      final reward = rewardFor(Minigame.starfishing, score, 0, before);
      await t.insert('minigame_records', {
        'game': Minigame.starfishing.name,
        'plays': (old?['plays'] as int? ?? 0) + 1,
        'best': math.max(best, score),
        'day': day,
        'day_plays': before + 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      final total = await state(kStarsCaughtKey);
      await setState(kStarsCaughtKey, total + score);

      Bottle? bottle;
      if (score >= kBasketSize) {
        final found = await foundBottles(t);
        bottle = bottles.where((b) => !found.contains(b.id)).firstOrNull;
        if (bottle != null) {
          await t.insert('cozy_unlocks', {'item_id': bottle.id, 'kind': kBottleKind, 'obtained_at': now.millisecondsSinceEpoch});
        }
      }

      final trinkets = <CozyItem>[];
      var extra = 0;
      final marks = starGiftsPassed(total, total + score);
      if (marks > 0) {
        final owned = {for (final r in await t.query('cozy_trinkets', columns: ['item_id'])) r['item_id'] as String};
        final missing = [for (final i in cozyItems) if (i.kind == CozyKind.trinket && !owned.contains(i.id)) i];
        for (var k = 0; k < marks; k++) {
          if (k >= missing.length) {
            extra += kStarGiftLight;
            continue;
          }
          trinkets.add(missing[k]);
          await t.insert('cozy_trinkets', {'item_id': missing[k].id, 'theme': kMarketTheme, 'obtained_at': now.millisecondsSinceEpoch});
        }
      }

      final light = reward.bundle[Res.starlight] + extra;
      await IslandRepo.earn(t, light);
      // academy experience, as for the other little games
      await setState('xp', await state('xp') + (reward.big ? 4 : 1));
      return Basket(
        bundle: Bundle({Res.starlight: light}),
        bottle: bottle,
        trinkets: trinkets,
        extraLight: extra,
        record: score > best && best > 0,
      );
    });
