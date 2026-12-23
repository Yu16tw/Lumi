/// 四季小節慶 (docs/plan_v1.5.md §6). Pure Dart: dates, recipes and order rules.
/// Zero guilt: nothing here counts down, takes back or punishes. A festival that
/// was not visited simply returns next year.
library;

import 'dart:math' as math;

import 'economy/rules.dart';

enum Festival {
  spring('春花野餐週', 4, 1, 4, 14, '4 月初', '野餐小旗'),
  summer('夏夜雲泉祭', 7, 10, 7, 23, '7 月中', '浮水雲燈'),
  autumn('秋日書香市集', 10, 1, 10, 14, '10 月初', '小書攤'),
  winter('冬日雪燈節', 12, 20, 1, 2, '12 月底', '雪燈塔');

  final String nameZh;
  final int fromMonth, fromDay, toMonth, toDay;

  /// 'When it comes back', in gentle words.
  final String when, souvenirZh;
  const Festival(this.nameZh, this.fromMonth, this.fromDay, this.toMonth, this.toDay, this.when, this.souvenirZh);

  String get souvenirId => 'souvenir_$name';
  String get frameKey => 'frame_festival_$name';
  String get returnText => '$nameZh每年 $when會回來';
  bool get crossesYear => toMonth < fromMonth;

  /// Local calendar date, both ends included.
  bool covers(DateTime t) {
    final md = t.month * 100 + t.day, a = fromMonth * 100 + fromDay, b = toMonth * 100 + toDay;
    return crossesYear ? md >= a || md <= b : md >= a && md <= b;
  }

  /// One festival, one key, named after the year in which it began:
  /// New Year's Day 2027 still belongs to `winter_2026`.
  String seasonKey(DateTime t) => '${name}_${crossesYear && t.month <= toMonth ? t.year - 1 : t.year}';
}

/// The festival of this moment, or null on an ordinary day.
Festival? festivalAt(DateTime t) {
  for (final f in Festival.values) {
    if (f.covers(t)) return f;
  }
  return null;
}

/// The season of the calendar, for the faint everyday atmosphere.
Festival seasonOf(DateTime t) => switch (t.month) {
      3 || 4 || 5 => Festival.spring,
      6 || 7 || 8 => Festival.summer,
      9 || 10 || 11 => Festival.autumn,
      _ => Festival.winter,
    };

// ------------------------------------------------------------------ workshop

/// Learned by visiting during the festival, then kept for good. Priced like the
/// everyday goods of the same cost, so whoever was away loses nothing.
const festivalRecipes = <Recipe>[
  Recipe('petal_sandwich', '花瓣三明治', 3, 2, 0, 20, 45),
  Recipe('picnic_basket', '春野野餐籃', 4, 3, 1, 40, 130),
  Recipe('spring_soda', '雲泉汽水', 4, 1, 0, 20, 45),
  Recipe('firefly_lamp', '螢光小燈', 2, 3, 2, 45, 165),
  Recipe('maple_candy', '楓糖葉', 2, 3, 0, 20, 45),
  Recipe('flower_bookmark', '書香押花籤', 3, 4, 1, 40, 130),
  Recipe('velvet_cocoa', '雪絨熱可可', 2, 3, 0, 20, 45),
  Recipe('snow_lantern', '雪燈', 3, 4, 2, 45, 175),
];

List<Recipe> recipesOf(Festival f) => festivalRecipes.sublist(f.index * 2, f.index * 2 + 2);
Festival? festivalOfRecipe(String id) {
  final i = festivalRecipes.indexWhere((r) => r.id == id);
  return i < 0 ? null : Festival.values[i ~/ 2];
}

// ------------------------------------------------------------------ orders

/// At most this many festival orders wait on the board at once, and after one
/// is handed in the next takes a few hours to arrive.
const kFestivalOrdersOpen = 2;
const kFestivalOrderGapMs = 4 * 3600000;

/// Orders handed in, over any number of years, for the keepsake.
const kSouvenirOrders = 3;

/// [lastDoneAt]: when the last festival order was handed in. A clock that was
/// set back never makes the player wait.
bool festivalOrderDue({required int open, required int? lastDoneAt, required int now}) =>
    open < kFestivalOrdersOpen && (lastDoneAt == null || now < lastDoneAt || now - lastDoneAt >= kFestivalOrderGapMs);

/// An order for what this festival teaches; it pays like any other order.
OrderDraft draftFestivalOrder(math.Random rng, Festival f) {
  final pool = [...recipesOf(f)]..shuffle(rng);
  final wants = {for (final r in pool.take(1 + rng.nextInt(2))) r.id: 1 + rng.nextInt(2)};
  final factor = kOrderFactorMin + rng.nextDouble() * (kOrderFactorMax - kOrderFactorMin);
  final customer = friendSpecs.keys.elementAt(rng.nextInt(friendSpecs.length));
  return OrderDraft(OrderKind.festival, customer, wants, (directValue(wants) * factor).ceil(), math.max(5, (effortOf(wants) * factor * 0.56).round()));
}
