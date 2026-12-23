// 雪絨聖誕（plan_christmas_theme.md 第 5 節）：彩蛋台詞、六件小擺飾與交換禮物。
// 沒有日期、倒數或次數限制。擺飾寫進現有的 festival_souvenirs，不升資料庫。
// 只在「雪絨聖誕」開著時出現：小劇場與短句在 island_game.dart，交換禮物在夥伴面板。

import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import 'economy/repo.dart' show NotEnough;
import 'economy/rules.dart';
import 'theatre.dart' show SkitLine, kDuetChance;

// ------------------------------------------------------------------ 台詞

typedef NoelLine = ({String who, String text});

/// 把一杯雪絨熱可可給夥伴時說的話。
const noelCocoaRecipe = 'velvet_cocoa';
const noelCocoaLines = <String, String>{
  'doris': '那、那個……這杯給你。我、我多放了一顆棉花糖。',
  'lumia': '嗯，有點燙。不急，我幫你捧著。',
  'fiona': '嘿嘿，杯子暖暖的！像捧著一盞小燈耶。',
  'noah': '……太甜了。唔，再一口而已。',
  'puffy': '嗯……棉花糖浮著。喔，好像我在泡澡。',
};

/// 兩個夥伴的小劇場。每一組都是 duets.dart 裡原有的配對，或其中兩位。
class NoelScene {
  final String id, title;
  final List<NoelLine> lines;
  const NoelScene(this.id, this.title, this.lines);
  Set<String> get cast => {for (final l in lines) l.who};
}

const noelScenes = <NoelScene>[
  NoelScene('scarf', '太長的圍巾', [
    (who: 'doris', text: '那、那個……圍巾，我織太長了。'),
    (who: 'lumia', text: '嗯，剛好。夠我們兩個一起圍。'),
    (who: 'doris', text: '那、那我坐近一點點……就一點點。'),
  ]),
  NoelScene('tree_star', '樹頂的星星', [
    (who: 'yulian', text: '樹頂……離星星好近。'),
    (who: 'fiona', text: '呀，那我把燈調小，讓它當主角！'),
    (who: 'yulian', text: '噓……它剛剛眨了一下，像在說謝謝。'),
  ]),
  NoelScene('soft_snowman', '最軟的雪人', [
    (who: 'milulu', text: '滾雪球！滾！滾！'),
    (who: 'puffy', text: '嗯……我滾好了。喔，那是我。'),
    (who: 'milulu', text: '帕菲雪人！最軟的！咩嗚！'),
  ]),
  NoelScene('hat_snow', '帽子上的雪', [
    (who: 'lumia', text: '諾亞，帽子上積雪了。'),
    (who: 'noah', text: '……故意的。這樣比較保暖。'),
    (who: 'lumia', text: '嗯，那我只撥耳朵那邊。'),
  ]),
];

/// 這兩位的聖誕小劇場；沒有專屬的、或這次輪到平常的對話，就是空的。
List<SkitLine> noelSkit(String a, String b, math.Random rng) {
  final scene = noelScenes.where((s) => s.cast.contains(a) && s.cast.contains(b)).firstOrNull;
  if (scene == null || rng.nextDouble() >= kDuetChance) return const [];
  return [for (final l in scene.lines) (who: l.who == a ? 0 : 1, line: l.text)];
}

/// 上面所有會說出口的字，讓網頁版先把字型抓好。
Iterable<String> get noelEveryLine => [
      ...noelCocoaLines.values,
      ...noelSolo.values,
      for (final s in noelScenes) for (final l in s.lines) l.text,
    ];

/// 一個人時的短句。
const noelSolo = <String, String>{
  'nimo': '呼……雪是……天空的枕頭……掉下來了……',
  'vera': '從前有一棵樹，等人來掛星星。……下回，換你掛。',
  'chichiro': '嘿，最暖的位子找到了！爐子左邊，三步。',
};

// ------------------------------------------------------------------ 擺飾

typedef NoelOrnament = ({String id, String name});

/// 依這個順序回送，不用抽。id 寫進玩家資料，不可改。
const noelOrnaments = <NoelOrnament>[
  (id: 'noel_snowman', name: '雪人小提燈'),
  (id: 'noel_mugs', name: '可可杯架'),
  (id: 'noel_gifts', name: '粉彩禮物堆'),
  (id: 'noel_socks', name: '針織襪小架'),
  (id: 'noel_sled', name: '小木雪橇'),
  (id: 'noel_sign', name: '拐杖糖路標'),
];

/// 擺飾的名字；不是聖誕擺飾就是 null。
String? noelName(String itemId) => noelOrnaments.where((o) => o.id == itemId).firstOrNull?.name;

// ------------------------------------------------------------------ 交換禮物

/// 六件都收齊後，交換改成加好感。
const noelThanksAffinity = 5;
const noelThanksLine = '擺飾都在你那裡了。這一份，牠抱著看了好久。';

/// 能拿來交換的只有工坊做出來的東西（月光花瓣、碎片不算）。
bool noelTradable(String recipeId) => recipeById.containsKey(recipeId);

class NoelRepo {
  NoelRepo(this.db, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final Database db;
  final DateTime Function() clock;

  /// 送出一件成品。回傳收到的擺飾；已經收齊就回傳 null，改為加好感。
  /// 扣成品與給回禮在同一個 Transaction，任何一步失敗都完整退回。
  Future<NoelOrnament?> exchange(String friend, String recipeId) => db.transaction((t) async {
        if (!noelTradable(recipeId)) throw ArgumentError.value(recipeId, 'recipeId', '不是工坊成品');
        final taken = await t.rawUpdate('UPDATE goods SET amount = amount - 1 WHERE recipe_id = ? AND amount >= 1', [recipeId]);
        if (taken == 0) throw NotEnough(recipeById[recipeId]!.nameZh, 1);
        final now = clock().millisecondsSinceEpoch;
        final owned = {for (final r in await t.query('festival_souvenirs', columns: ['item_id'])) r['item_id']};
        final next = noelOrnaments.where((o) => !owned.contains(o.id)).firstOrNull;
        if (next != null) {
          await t.insert('festival_souvenirs', {'item_id': next.id, 'festival': 'winter', 'obtained_at': now});
          return next;
        }
        await t.rawInsert('INSERT OR IGNORE INTO creature_bonds(creature, affinity, updated_at) VALUES(?, 0, ?)', [friend, now]);
        await t.rawUpdate('UPDATE creature_bonds SET affinity = affinity + ?, updated_at = ? WHERE creature = ?',
            [noelThanksAffinity, now, friend]);
        return null;
      });
}
