// Plays new islands day by day with the real rules (no database) and reports
// how long it takes to open all 26 areas and to own all 100 buildings.
//
//   flutter test test/economy_sim_test.dart                  checks only
//   LUMI_SIM_REPORT=1 flutter test test/economy_sim_test.dart   rewrites the report

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cozy/items.dart';
import 'package:lumi/core/economy/drops.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/economy/surprises.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/land.dart';
import 'package:lumi/core/starter.dart';
import 'package:lumi/core/store.dart' show kStardustPerDone;

const _hour = 3600000, _day = 24 * _hour;

/// What one kind of player does. Every visit completes one reminder, collects
/// everything, runs the workshop and may play one round of a mini-game.
class Player {
  final String name;
  final List<int> visits; // hours of the day
  final int games; // rounds per day
  const Player(this.name, this.visits, this.games);
}

const players = [
  Player('每天 1 次', [20], 1),
  Player('每天 3 次', [8, 13, 21], 3),
  Player('每天 5 次', [8, 11, 14, 18, 22], 5),
];

class Result {
  int? allZones, allBuildings;
  final income = <String, int>{}; // starlight by source
  int zoneSpend = 0, buildingSpend = 0, level = 1;
}

class _Order {
  final OrderDraft o;
  _Order(this.o);
}

Result simulate(Player player, BuildingCatalog catalog, int seed, {bool remindersOnly = false, bool casual = false, int maxDays = 3000}) {
  final rng = math.Random(seed);
  final result = Result();
  const crew = Crew({'lumia', 'puffy', 'fiona', 'noah', 'milulu', 'yulian', 'nimo', 'vera', 'doris', 'chichiro'});
  final unlocked = <String>{...kFirstZones};
  final owned = <String>{for (final b in StarterLayout.buildings) b.$1};
  final producers = <Producer>[];
  var star = 0, xp = 0;
  final stock = {Res.dew: 0, Res.cloud: 0, Res.shard: 0};
  final goods = <String, int>{};
  final jobs = <({String recipe, int ready})>[];
  var urgent = <_Order>[];
  var lying = <Find>[];
  var gifts = <Gift>[];
  var mails = <Mail>[];
  final dropDue = <String, int>{};
  var lastFind = 0, lastGift = 0, lastMail = 0, nextLetter = 0, petals = 0;

  void earn(String source, int n) {
    if (n <= 0) return;
    star += n;
    result.income[source] = (result.income[source] ?? 0) + n;
  }

  void take(String source, Bundle b) {
    earn(source, b[Res.starlight]);
    for (final r in stock.keys) {
      stock[r] = stock[r]! + b[r];
    }
  }

  void place(String id, int now) {
    final d = catalog[id]!;
    final p = Producer(placementId: producers.length, def: d, x: 0, y: 0, since: now);
    if (p.produces) producers.add(p);
  }

  for (final id in owned) {
    place(id, 0);
  }
  take('新手禮', welcomeGift);

  bool affordable(Recipe r) => stock[Res.dew]! >= r.dew && stock[Res.cloud]! >= r.cloud && stock[Res.shard]! >= r.shard;

  for (var day = 0; day < maxDays; day++) {
    for (var v = 0; v < player.visits.length; v++) {
      final hour = player.visits[v];
      final now = day * _day + hour * _hour;
      final level = levelForXp(xp);
      final cap = offlineCapMs(crew);

      // the reminder of this visit
      earn('完成提醒', kStardustPerDone);
      xp += kStardustPerDone;

      if (!remindersOnly) {
        // buildings
        for (var i = 0; i < producers.length; i++) {
          final p = producers[i];
          final h = harvestOf(p, [p], now, crew: crew, hour: hour);
          take('建築收成', h.bundle);
          if (h.cycles > 0) xp++;
          producers[i] = Producer(placementId: p.placementId, def: p.def, x: 0, y: 0, level: p.level, since: h.nextSince);
        }

        // glowing finds, presents, mail
        final f = beatsSince(lastFind, now, beatMs(Beat.find, Rhythm.standard), cap);
        for (var i = 0; i < f.count && lying.length < kMaxFinds; i++) {
          lying.addAll(rollFinds(rng, crew: crew, hour: hour));
        }
        lastFind = f.next;
        for (final x in lying.take(kMaxFinds)) {
          take('地上亮點', Bundle({x.res: x.amount}));
        }
        lying = [];
        final g = beatsSince(lastGift, now, beatMs(Beat.gift, Rhythm.standard), cap);
        for (var i = 0; i < g.count && gifts.length < kMaxGifts; i++) {
          gifts.addAll(rollGifts(rng, crew: crew, hour: hour, funBuildings: owned.where((id) => categoryRole[catalog[id]!.category] == Role.fun).length));
        }
        lastGift = g.next;
        for (final x in gifts) {
          take('禮物與小事件', x.bundle);
        }
        gifts = [];
        final m = beatsSince(lastMail, now, beatMs(Beat.mail, Rhythm.standard), cap);
        for (var i = 0; i < m.count && mails.length < kMaxLetters; i++) {
          final mail = rollMail(rng, nextLetter: nextLetter, academyLevel: level, crew: crew, hour: hour);
          if (mail.kind == MailKind.story) nextLetter++;
          mails.add(mail);
        }
        lastMail = m.next;
        for (final mail in mails) {
          take('信件包裹', mail.bundle);
          if (mail.order != null) urgent = [...urgent.skip(urgent.length >= kMaxUrgent ? 1 : 0), _Order(mail.order!)];
        }
        mails = [];

        // what the friends let fall
        var total = 0;
        for (final id in friendSpecs.keys) {
          final plan = planDrops(due: dropDue[id] ?? 0, now: now, lying: 0, room: kDropsTotal - total, rng: rng);
          dropDue[id] = plan.nextAt;
          total += plan.fall;
          for (var i = 0; i < plan.fall; i++) {
            final d = rollDrop(id, rng);
            take('夥伴掉落', Bundle({d.res: d.amount}));
          }
        }

        // mini-games, spread over the visits
        final rounds = player.games ~/ player.visits.length + (v < player.games % player.visits.length ? 1 : 0);
        for (var i = 0; i < rounds; i++) {
          final game = Minigame.values[(v + i + day) % 2];
          final before = player.games ~/ player.visits.length * v + math.min<int>(v, player.games % player.visits.length) + i;
          final r = rewardFor(game, game == Minigame.stargaze ? 20 : 15, 2, before);
          take('小遊戲', r.bundle);
          petals += r.petals;
          xp += r.big ? 4 : 1;
        }
        while (petals >= kPetalTrade) {
          petals -= kPetalTrade;
          take('小遊戲', petalTrade);
        }

        if (!casual) {
        // workshop: collect, then orders, then start new pieces
        for (final j in jobs.where((j) => j.ready <= now).toList()) {
          jobs.remove(j);
          goods[j.recipe] = (goods[j.recipe] ?? 0) + 1;
          xp += 2;
        }
        final board = [
          for (var i = 0; i < orderSlots(level, crew: crew); i++) draftOrder(rng, level, crew: crew, hour: hour),
          for (final u in urgent) u.o,
        ]..sort((a, b) => b.starlight.compareTo(a.starlight));
        for (final o in board) {
          if (!o.wants.entries.every((e) => (goods[e.key] ?? 0) >= e.value)) continue;
          o.wants.forEach((id, n) => goods[id] = goods[id]! - n);
          earn('學院訂單', (o.starlight * (1 + crew.bonus('doris', hour))).round());
          xp += o.xp;
          urgent.removeWhere((u) => identical(u.o, o));
        }
        for (final e in goods.entries.toList()) {
          if (e.value <= 6) continue;
          final spare = {e.key: e.value - 6};
          goods[e.key] = 6;
          earn('直接交換', directValue(spare));
          xp += math.max(1, (effortOf(spare) * 0.25).round());
        }
        while (jobs.length < workshopSlots(level)) {
          final can = recipesAt(level).where(affordable).toList()
            ..sort((a, b) {
              final c = (goods[a.id] ?? 0).compareTo(goods[b.id] ?? 0);
              return c != 0 ? c : b.price.compareTo(a.price);
            });
          if (can.isEmpty) break;
          final r = can.first;
          stock[Res.dew] = stock[Res.dew]! - r.dew;
          stock[Res.cloud] = stock[Res.cloud]! - r.cloud;
          stock[Res.shard] = stock[Res.shard]! - r.shard;
          jobs.add((recipe: r.id, ready: now + r.craftMs(crew: crew, hour: hour)));
        }

        // spare shards go into upgrades
        for (var i = 0; i < producers.length; i++) {
          final p = producers[i];
          final cost = upgradeCost(p.def, p.level, crew: crew, hour: hour);
          if (cost == null || stock[Res.shard]! - cost < 20) continue;
          stock[Res.shard] = stock[Res.shard]! - cost;
          producers[i] = Producer(placementId: p.placementId, def: p.def, x: 0, y: 0, level: p.level + 1, since: p.since);
          xp += cost * 2;
        }
        }
      }

      // spend: whatever is cheapest next, land or building
      while (true) {
        final zones = [for (final z in kLand) if (canUnlockZone(z, unlocked)) z]
          ..sort((a, b) => zoneCost(a, unlocked).compareTo(zoneCost(b, unlocked)));
        final shop = [
          for (final d in catalog.byId.values)
            if (!owned.contains(d.id) && !d.isZoneReward && bandOpen(bandOf(d.id, d.w), unlocked)) d,
        ]..sort((a, b) => a.cost.compareTo(b.cost));
        final zp = zones.isEmpty ? null : zoneCost(zones.first, unlocked);
        final bp = shop.isEmpty ? null : shop.first.cost;
        if (zp != null && (bp == null || zp <= bp)) {
          if (star < zp) break;
          star -= zp;
          result.zoneSpend += zp;
          unlocked.add(zones.first);
          final grant = catalog.zoneGrants[zones.first];
          if (grant != null && owned.add(grant)) place(grant, now);
        } else if (bp != null) {
          if (star < bp) break;
          star -= bp;
          result.buildingSpend += bp;
          owned.add(shop.first.id);
          place(shop.first.id, now);
        } else {
          break;
        }
      }
      result.level = levelForXp(xp);
      if (result.allZones == null && unlocked.length == kLand.length) result.allZones = day + 1;
      if (owned.length == catalog.byId.length) {
        result.allBuildings = day + 1;
        if (result.allZones != null) return result;
      }
    }
  }
  return result;
}

Result median(Player p, BuildingCatalog c, {bool remindersOnly = false, bool casual = false}) {
  final all = [for (var s = 1; s <= 5; s++) simulate(p, c, s, remindersOnly: remindersOnly, casual: casual)]
    ..sort((a, b) => (a.allBuildings ?? 1 << 30).compareTo(b.allBuildings ?? 1 << 30));
  return all[2];
}

String report(BuildingCatalog c) {
  final b = StringBuffer();
  final main = [for (final p in players) median(p, c)];
  final bare = [for (final p in players) median(p, c, remindersOnly: true)];
  final easy = [for (final p in players) median(p, c, casual: true)];
  String days(int? d) => d == null ? '超過 3000 天' : '約 $d 天';
  b.writeln('# 經濟節奏模擬（26 大區＋100 棟建築）\n');
  b.writeln('由 `app/test/economy_sim_test.dart` 產生（`LUMI_SIM_REPORT=1 flutter test test/economy_sim_test.dart`），直接使用遊戲現有的價格與掉落規則，5 組亂數取中位數。這是模型推估，不是實測玩家資料。\n');
  b.writeln('## 預估天數\n');
  b.writeln('| 玩家 | 26 大區全開 | 100 棟買齊 | 最後學院等級 |');
  b.writeln('| --- | --- | --- | --- |');
  for (var i = 0; i < players.length; i++) {
    b.writeln('| ${players[i].name} | ${days(main[i].allZones)} | ${days(main[i].allBuildings)} | Lv.${main[i].level} |');
  }
  b.writeln('\n不做工坊、不接訂單、不升級，只收建築和掉落：\n');
  b.writeln('| 玩家 | 26 大區全開 | 100 棟買齊 |');
  b.writeln('| --- | --- | --- |');
  for (var i = 0; i < players.length; i++) {
    b.writeln('| ${players[i].name} | ${days(easy[i].allZones)} | ${days(easy[i].allBuildings)} |');
  }
  b.writeln('\n只做提醒、不收任何空島收益（下限參考）：\n');
  b.writeln('| 玩家 | 26 大區全開 | 100 棟買齊 |');
  b.writeln('| --- | --- | --- |');
  for (var i = 0; i < players.length; i++) {
    b.writeln('| ${players[i].name} | ${days(bare[i].allZones)} | ${days(bare[i].allBuildings)} |');
  }
  b.writeln('\n## 星光從哪裡來（佔比）\n');
  final sources = {for (final r in main) ...r.income.keys}.toList();
  b.writeln('| 來源 | ${players.map((p) => p.name).join(' | ')} |');
  b.writeln('| --- |${' --- |' * players.length}');
  for (final s in sources) {
    b.writeln('| $s | ${[for (final r in main) '${((r.income[s] ?? 0) * 100 / r.income.values.fold(0, (a, b) => a + b)).round()}%'].join(' | ')} |');
  }
  final r = main[1];
  b.writeln('\n總花費（每天 3 次）：開區 ${r.zoneSpend} 星光、建築 ${r.buildingSpend} 星光。\n');
  b.writeln('## 新的星光去處：雲海小市集\n');
  int cost(Iterable<CozyKind> kinds) => cozyItems.where((i) => kinds.contains(i.kind)).fold(0, (s, i) => s + i.starlight);
  b.writeln('| 上架範圍 | 星光 | ${players.map((p) => p.name).join(' | ')} |');
  b.writeln('| --- | --- |${' --- |' * players.length}');
  for (final (label, kinds) in [
    ('擺飾＋樂譜（音檔齊全時）', [CozyKind.trinket, CozyKind.sheet]),
    ('再加信紙', [CozyKind.trinket, CozyKind.sheet, CozyKind.paper]),
    ('全部 42 件（含頭飾）', CozyKind.values),
  ]) {
    final total = cost(kinds);
    // the average day of the run that bought everything else
    final spend = [for (final r in main) '約 ${(total * r.allBuildings! / r.income.values.fold(0, (a, b) => a + b)).ceil()} 天'];
    b.writeln('| $label | $total | ${spend.join(' | ')} |');
  }
  b.writeln('\n天數是用上表模擬期間的平均每日星光收入粗估。市集讓買完建築之後仍有目標，但不能解決星光花得太快；要拉長節奏需另外調整產量。也可以用工坊成品付（約合星光價的八成），訂單要的成品會保留。\n');
  b.writeln('## 判斷與調整建議（只是建議，數值沒有改）\n');
  b.writeln('- **偏快**。認真收成的玩家一到三週就把開區和建築買完，之後星光沒有去處。以療癒經營來說，建議目標是每天 3 次約 6～10 週。');
  b.writeln('- 主因是建築收成和學院訂單，兩者合計約九成；提醒本身的星光很少。建築越多、收入越高，後期會自己加速。');
  b.writeln('- 可考慮的調整（擇一或併用，先改一項再重跑本模擬）：');
  b.writeln('  1. 建築的星光產出（目前只有學院與觀星類給星光）減半。');
  b.writeln('  2. 訂單加成從 1.4～1.8 倍降到 1.1～1.4 倍。');
  b.writeln('  3. 開區與建築價格隨已擁有數量提高，只影響之後的新購買，已買的不動。');
  b.writeln('  4. 增加長期的星光去處（主題步道、外觀配色等純裝飾）。它不會拉長上表天數，但能讓買完之後仍有目標，也不會讓老玩家覺得變嚴，建議先做這個。');
  b.writeln('- 只做提醒不玩空島的人幾乎開不完，這符合「想玩才玩」，不建議為此加壓力。\n');
  b.writeln('## 假設\n');
  b.writeln('- 每次打開完成 1 封提醒（10 星光）並收完所有東西；每天 1／3／5 次分別在 20:00、8/13/21、8/11/14/18/22。');
  b.writeln('- 每天小遊戲 1／3／5 回（接流星 20 顆或澆水 15 朵、特殊 2 個）。十位夥伴都已派駐，節奏為「標準」。');
  b.writeln('- 建築全部擺出來；不計景觀共鳴（偏保守）；多的魔法碎片（保留 20）拿去升級。');
  b.writeln('- 每次打開看到一整板新訂單，做得出來的就交；工坊成品每種超過 6 件就直接交換。');
  b.writeln('- 花費順序：永遠先買目前最便宜的（開區或建築）。新遊戲起手 4 區與 5 種建築免費。');
  b.writeln('- 未計：節慶訂單、好感獎勵。玩家若常漏收或不做工坊，實際天數會更長。');
  return b.toString();
}

void main() {
  final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

  test('all three players finish, and more visits are never slower', () {
    final done = [for (final p in players) simulate(p, catalog, 1)];
    for (final r in done) {
      expect(r.allZones, isNotNull);
      expect(r.allBuildings, isNotNull);
    }
    expect(done[0].allBuildings! >= done[1].allBuildings!, isTrue);
    expect(done[1].allBuildings! >= done[2].allBuildings!, isTrue);
    if (Platform.environment['LUMI_SIM_REPORT'] == '1') {
      File('../docs/economy_sim_report.md').writeAsStringSync(report(catalog));
    }
  });
}
