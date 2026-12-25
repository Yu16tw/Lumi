// v1.4.0 light management: production, levels, resonance, friends, workshop,
// orders, academy, surprises. The rules only ever give; these tests also prove
// what must never happen (loss, penalties, negative stocks, double pay-outs).

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/economy/surprises.dart';
import 'package:lumi/core/island.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
const min = 60000, hour = 3600000;

BuildingDef first(String category, int w) => catalog.defs.firstWhere((d) => d.category == category && d.w == w);
Producer at(BuildingDef d, int x, int y, {int id = 1, int level = 1, int since = 0}) =>
    Producer(placementId: id, def: d, x: x, y: y, level: level, since: since);

void main() {
  group('production', () {
    test('every category has a role and the four resources all have a source', () {
      expect(catalog.defs.map((d) => d.category).toSet().difference(categoryRole.keys.toSet()), isEmpty);
      expect(categoryRole.values.toSet(), Role.values.toSet());
    });

    test('Lv.1 yields and times per footprint follow the design table', () {
      for (final (w, minutes, amount) in [(1, 60, 1), (2, 60, 3), (3, 90, 8)]) {
        final p = at(first('garden', w), 10, 10);
        expect(harvestOf(p, [p], minutes * min - 1).cycles, 0);
        final h = harvestOf(p, [p], minutes * min);
        expect(h.bundle[Res.dew], amount, reason: '${w}x$w');
        expect(h.nextSince, minutes * min);
      }
      final house = at(first('cloud_homes', 2), 10, 10);
      expect(harvestOf(house, [house], hour).bundle[Res.cloud], 3);
      final tower = at(first('observatory', 2), 10, 10);
      final h = harvestOf(tower, [tower], hour).bundle;
      expect(h[Res.shard], 3);
      expect(h[Res.starlight], greaterThan(0), reason: 'observatories and the academy also give starlight');
      for (final c in ['paths', 'lighting', 'water', 'creature_theme', 'whimsical']) {
        final p = at(first(c, 1), 10, 10);
        expect(harvestOf(p, [p], 6 * hour).bundle.isEmpty, isTrue, reason: c);
      }
    });

    test('levels raise the yield, shorten the time and cost shards only once', () {
      final d = first('garden', 2);
      var last = 0.0;
      for (var lv = 1; lv <= 5; lv++) {
        final r = rateOf(at(d, 5, 5, level: lv));
        final perHour = r.perCycle / (r.cycleMs / hour);
        expect(perHour, greaterThan(last));
        last = perHour;
      }
      expect([for (var l = 1; l <= 4; l++) upgradeCost(d, l)], [5, 9, 16, 28]);
      expect(upgradeCost(d, 5), isNull);
      expect(levelSparkle, hasLength(5));
    });

    test('unfinished minutes are kept, waiting is capped, nothing ever spoils', () {
      final p = at(first('garden', 2), 10, 10);
      final h = harvestOf(p, [p], 150 * min);
      expect(h.cycles, 2);
      expect(h.nextSince, 120 * min, reason: '30 minutes stay on the clock');
      final day = harvestOf(p, [p], 24 * hour), week = harvestOf(p, [p], 7 * 24 * hour);
      expect(day.bundle[Res.dew], 18, reason: '6 hours');
      expect(week.bundle[Res.dew], 18, reason: 'waiting longer never makes it less');
      expect(harvestOf(p, [p], 24 * hour, crew: const Crew({'nimo'})).bundle[Res.dew], 24, reason: 'Nimo: 8 hours');
    });

    test('a clock that was turned back gives nothing and takes nothing', () {
      final p = at(first('garden', 2), 10, 10, since: 10 * hour);
      final h = harvestOf(p, [p], 4 * hour);
      expect(h.bundle.isEmpty, isTrue);
      expect(h.nextSince, 4 * hour, reason: 'production goes on from now');
      expect(beatsSince(10 * hour, 4 * hour, hour, 6 * hour).count, 0);
      expect(beatsSince(10 * hour, 4 * hour, hour, 6 * hour).next, 4 * hour);
    });
  });

  group('landscape resonance', () {
    final garden = at(first('garden', 2), 10, 10, id: 1);
    Producer lamp(int id, int x, int y, [int level = 1]) => at(first('lighting', 1), x, y, id: id, level: level);

    test('reaches two cells around the footprint, diagonals included', () {
      double a(int x, int y, [Crew c = Crew.nobody]) => auraOn(garden, [garden, lamp(2, x, y)], crew: c);
      expect(a(12, 10), closeTo(0.10, 1e-9), reason: 'touching');
      expect(a(13, 11), closeTo(0.10, 1e-9), reason: 'second cell');
      expect(a(8, 8), closeTo(0.10, 1e-9), reason: 'diagonal');
      expect(a(14, 10), 0, reason: 'third cell');
      expect(a(14, 10, const Crew({'vera'})), closeTo(0.10, 1e-9), reason: 'Vera widens it to three');
    });

    test('one piece gives 10-25 % by level, everything together at most 25 %', () {
      expect([for (var l = 1; l <= 5; l++) auraOn(garden, [garden, lamp(2, 12, 10, l)])], auraByLevel);
      expect(auraByLevel.first, 0.10);
      expect(auraByLevel.last, 0.25);
      expect(auraOn(garden, [garden, for (var i = 0; i < 12; i++) lamp(i + 2, 8 + i % 6, 9 + (i ~/ 6) * 3, 5)]), kAuraCap);
    });

    test('it adds up over many cycles instead of being rounded away', () {
      final h = harvestOf(garden, [garden, lamp(2, 12, 10)], 6 * hour);
      expect(h.bundle[Res.dew], (3 * 1.10 * 6).floor());
    });
  });

  group('friends at work', () {
    test('ten friends, ten different posts, balanced over the day', () {
      expect(friendSpecs, hasLength(10));
      expect(friendSpecs.values.map((f) => f.post).toSet(), Post.values.toSet());
      for (final f in friendSpecs.values) {
        expect(f.dailyMean, inInclusiveRange(0.17, 0.21), reason: '${f.nameZh} ${f.dailyMean}');
        expect(f.best, lessThanOrEqualTo(0.25));
        expect(f.normal, greaterThanOrEqualTo(0.15));
      }
      expect(friendSpecs['lumia']!.bonusAt(9), 0.25);
      expect(friendSpecs['vera']!.bonusAt(23), 0.25);
      expect(friendSpecs['vera']!.bonusAt(3), 0.25);
      expect(friendSpecs['vera']!.bonusAt(12), 0.15);
      expect({for (var h = 0; h < 24; h++) friendSpecs['doris']!.bonusAt(h)}, {0.20}, reason: 'steady all day');
    });

    test('each skill does what it says', () {
      final g = at(first('garden', 3), 5, 5);
      expect(rateOf(g, crew: const Crew({'puffy'}), hour: 9).perCycle, closeTo(10, 1e-9));
      expect(rateOf(g, crew: const Crew({'puffy'}), hour: 9).cycleMs, lessThan(rateOf(g).cycleMs));
      final o = at(first('observatory', 3), 5, 5);
      expect(rateOf(o, crew: const Crew({'yulian'}), hour: 18).perCycle, closeTo(10, 1e-9));
      final a = at(first('academy', 3), 5, 5);
      expect(rateOf(a, crew: const Crew({'noah'}), hour: 18).starlightPerCycle, greaterThan(rateOf(a).starlightPerCycle));
      expect(upgradeCost(a.def, 4, crew: const Crew({'noah'}), hour: 18), 42);
      final c = at(first('cloud_homes', 3), 5, 5);
      expect(rateOf(c, crew: const Crew({'nimo'}), hour: 10).perCycle, closeTo(10, 1e-9));
      expect(orderSlots(1, crew: const Crew({'lumia'})), orderSlots(1) + 1);
      expect(recipes.first.craftMs(crew: const Crew({'doris'})), 8 * min);
      final lamp = at(first('lighting', 1), 8, 5, id: 2);
      expect(auraOn(g, [g, lamp], crew: const Crew({'fiona'}), hour: 18), closeTo(0.125, 1e-9));
      expect(auraOn(g, [g, lamp], crew: const Crew({'vera'}), hour: 22), closeTo(0.125, 1e-9));
    });
  });

  group('academy, workshop and orders', () {
    test('30 levels, only ever upwards, with something new on the way', () {
      expect(levelForXp(0), 1);
      expect(levelForXp(1 << 30), kAcademyMax);
      var prev = -1;
      for (var l = 1; l <= kAcademyMax; l++) {
        expect(xpForLevel(l), greaterThan(prev));
        prev = xpForLevel(l);
        expect(levelForXp(xpForLevel(l)), l);
      }
      expect(unlocksAt(5), contains('一鍵收成魔法陣'));
      expect({for (var l = 2; l <= 30; l++) ...unlocksAt(l)}.length, greaterThanOrEqualTo(8));
      expect(recipesAt(1), hasLength(5));
      expect(recipesAt(30), recipes);
      expect(orderSlots(1), 3);
      expect(orderSlots(30), 5);
    });

    test('the first five recipes are exactly the design table', () {
      expect([for (final r in recipes.take(5)) (r.nameZh, r.dew, r.cloud, r.shard, r.minutes)], [
        ('雲朵糖', 1, 2, 0, 10), ('晨露花束', 4, 1, 0, 20), ('月光茶', 3, 0, 1, 20), ('星願糕', 2, 2, 1, 30), ('霧氣香氛', 2, 3, 1, 30), //
      ]);
    });

    test('orders ask for known goods and special orders pay 1.5-2 times as much', () {
      final rng = Random(5);
      var normal = 0.0, urgent = 0.0;
      for (var i = 0; i < 400; i++) {
        for (final k in const [OrderKind.normal, OrderKind.urgent]) {
          final o = draftOrder(rng, 1 + i % 30, kind: k);
          expect(o.wants, isNotEmpty);
          expect(o.wants.keys.every((r) => recipeById[r]!.level <= 1 + i % 30), isTrue);
          final f = o.starlight / directValue(o.wants);
          k == OrderKind.normal ? normal += f : urgent += f;
        }
        expect(nextBoardDelayMs(rng), inInclusiveRange(60 * min, 120 * min));
      }
      expect(urgent / normal, inInclusiveRange(1.5, 2.0));
    });
  });

  group('prices', () {
    test('100 buildings in the four bands of the design', () {
      final n = {for (final b in PriceBand.values) b: 0};
      var sum = 0;
      for (final d in catalog.defs) {
        final b = bandOf(d.id, d.w);
        n[b] = n[b]! + 1;
        sum += d.cost;
        final (lo, hi) = switch (b) {
          PriceBand.basic => (20, 60),
          PriceBand.medium => (120, 300),
          PriceBand.large => (450, 900),
          PriceBand.legend => (1200, 2500),
        };
        expect(d.cost, inInclusiveRange(lo, hi), reason: d.id);
      }
      expect(n, {PriceBand.basic: 49, PriceBand.medium: 36, PriceBand.large: 11, PriceBand.legend: 4});
      expect(sum, inInclusiveRange(15000, 34000));
      expect(bandOpen(PriceBand.large, {...kFirstZones}), isFalse);
      expect(bandOpen(PriceBand.large, {...kFirstZones, 'zone_3_3'}), isTrue);
      expect(bandOpen(PriceBand.legend, {...kFirstZones, 'zone_3_3'}), isFalse);
      expect(bandOpen(PriceBand.legend, {...kFirstZones, 'zone_3_3', 'zone_4_4'}), isTrue);
    });
  });

  group('surprises', () {
    test('30 min / 1 h / 2 h, doubled in the relaxed rhythm, capped offline', () {
      expect([for (final b in Beat.values) beatMs(b, Rhythm.standard) ~/ min], [30, 60, 120]);
      expect([for (final b in Beat.values) beatMs(b, Rhythm.relaxed) ~/ min], [60, 120, 240]);
      expect(beatsSince(0, 29 * min, 30 * min, 6 * hour).count, 0);
      final r = beatsSince(0, 95 * min, 30 * min, 6 * hour);
      expect((r.count, r.next), (3, 90 * min));
      expect(beatsSince(0, 48 * hour, 30 * min, 6 * hour).count, 12);
      expect(beatsSince(0, 48 * hour, 30 * min, 8 * hour).count, 16);
    });

    test('the same beat always brings the same surprise', () {
      for (final b in Beat.values) {
        expect(beatRandom(42, b, 7 * hour).nextInt(1 << 30), beatRandom(42, b, 7 * hour).nextInt(1 << 30));
      }
      final seen = {for (var i = 0; i < 300; i++) beatRandom(42, Beat.find, i * 30 * min).nextInt(1 << 30)};
      expect(seen.length, greaterThan(295));
    });

    test('finds, gifts and mail stay inside their design', () {
      final rng = Random(3);
      final kinds = <Object>{};
      for (var i = 0; i < 3000; i++) {
        final f = rollFinds(rng);
        expect(f.length, inInclusiveRange(1, 3));
        kinds.addAll(f.map((e) => e.res));
        for (final g in rollGifts(rng)) {
          expect(g.bundle.isEmpty, isFalse);
          kinds.add(g.kind);
          if (g.event != null) expect(g.event, lessThan(kEventTexts));
        }
        kinds.add(rollMail(rng, nextLetter: i, academyLevel: 3).kind);
      }
      expect(kinds, containsAll([Res.starlight, Res.dew, Res.cloud, Res.shard, ...GiftKind.values, ...MailKind.values.where((k) => k != MailKind.note && k != MailKind.bond && k != MailKind.thanks)]));
      expect(kinds, isNot(contains(MailKind.note)), reason: 'notes are not rolled, they have their own slow clock');
      int many(Crew c) => [for (var i = 0; i < 4000; i++) ...rollGifts(Random(i), crew: c, hour: 12)].length;
      expect(many(const Crew({'milulu'})), greaterThan(many(Crew.nobody)));
      int rare(Crew c) => [for (var i = 0; i < 6000; i++) ...rollFinds(Random(i), crew: c, hour: 6)].where((f) => f.rare).length;
      expect(rare(const Crew({'chichiro'})), greaterThan(rare(Crew.nobody)));
    });

    test('next arrival is announced only while there is still room', () {
      final n = nextArrival({Beat.find: 0, Beat.gift: 0, Beat.mail: 0}, 10 * min, Rhythm.standard)!;
      expect((n.at, n.beat), (30 * min, Beat.find));
      expect(nextArrival({Beat.find: 0}, 7 * hour, Rhythm.standard), isNull);
    });
  });

  group('repository', () {
    late TestEnv env;
    late Database db;
    late Clock clock;
    late EconomyRepo eco;
    late IslandRepo island;

    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
      await openAround24(db);
      clock = Clock(DateTime.now().add(const Duration(minutes: 1)));
      eco = EconomyRepo(db, catalog, clock: clock.call);
      island = IslandRepo(db, catalog, clock: clock.call);
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });

    Future<int> put(String id, int x, int y) async {
      await db.insert('island_inventory', {'building_def_id': id, 'owned_count': 5, 'unlocked_at': 0}, conflictAlgorithm: ConflictAlgorithm.replace);
      return (await island.place(id, x, y)).id;
    }

    Future<void> give(Map<Res, int> b) async {
      for (final e in b.entries) {
        await db.update('resources', {'amount': e.value}, where: 'key = ?', whereArgs: [e.key.name]);
      }
    }

    void later(Duration d) => clock.now = clock.now.add(d);

    test('harvest pays once, keeps the rest, and starlight never mixes with stardust', () async {
      final a = await put(first('garden', 2).id, 14, 14);
      final b = await put(first('observatory', 2).id, 20, 20);
      later(const Duration(minutes: 90));
      expect((await eco.collect(a))[Res.dew], 3);
      expect((await eco.collect(a)).isEmpty, isTrue, reason: 'no double pay-out');
      later(const Duration(minutes: 30));
      expect((await eco.collect(a))[Res.dew], 3, reason: 'the 30 minutes were kept');
      final h = await eco.collect(b);
      expect(h[Res.shard], 6);
      final s = await eco.load();
      expect(s.stock[Res.dew], 6);
      expect(s.stock[Res.shard], 6);
      expect(s.stock[Res.starlight], h[Res.starlight]);
      expect(await db.query('progress', where: "key = 'stardust' AND value > 0"), isEmpty);
    });

    test('one-tap harvest circle needs academy Lv.5', () async {
      await put(first('garden', 2).id, 14, 14);
      await put(first('cloud_homes', 2).id, 18, 14);
      later(const Duration(hours: 1));
      await expectLater(eco.collectAll(), throwsA(isA<IslandError>()));
      await db.insert('economy_state', {'key': 'xp', 'value': xpForLevel(5)}, conflictAlgorithm: ConflictAlgorithm.replace);
      final h = await eco.collectAll();
      expect((h[Res.dew], h[Res.cloud]), (3, 3));
    });

    test('upgrade: needs shards, harvests first, survives being put away', () async {
      final d = first('garden', 2);
      final id = await put(d.id, 14, 14);
      later(const Duration(hours: 1));
      await expectLater(eco.upgrade(id), throwsA(isA<NotEnough>()));
      expect((await eco.load()).stock[Res.dew], 0, reason: 'a refused upgrade changes nothing at all');
      await give({Res.shard: 14});
      expect(await eco.upgrade(id), 2);
      expect(await eco.upgrade(id), 3);
      var s = await eco.load();
      expect(s.stock[Res.shard], 0);
      expect(s.stock[Res.dew], 3, reason: 'what was ready is not lost');
      expect(s.buildings.single.level, 3);
      await island.store(id);
      final again = await island.place(d.id, 30, 30);
      expect(again.level, 3);
      expect((await island.place(d.id, 34, 30)).level, 1, reason: 'the level belongs to one building');
      s = await eco.load();
      expect(s.buildings.map((b) => b.level), [3, 1]);
    });

    test('workshop: pays the recipe, respects the slots, finished goods wait', () async {
      await give({Res.dew: 10, Res.cloud: 10, Res.shard: 1});
      await eco.craft('cloud_candy');
      await eco.craft('moon_tea');
      await expectLater(eco.craft('cloud_candy'), throwsA(isA<IslandError>()), reason: 'two slots at Lv.1');
      await expectLater(eco.craft('aurora_jelly'), throwsA(isA<IslandError>()), reason: 'recipe not learned yet');
      expect((await eco.load()).stock.amounts, {Res.starlight: 0, Res.dew: 6, Res.cloud: 8, Res.shard: 0});
      later(const Duration(minutes: 10));
      expect(await eco.finishJobs(), {'cloud_candy': 1});
      later(const Duration(days: 30));
      expect(await eco.finishJobs(), {'moon_tea': 1});
      expect((await eco.load()).goods, {'cloud_candy': 1, 'moon_tea': 1});
      await expectLater(eco.craft('moon_tea'), throwsA(isA<NotEnough>()));
      expect((await eco.load()).stock[Res.dew], 6, reason: 'a refused recipe takes nothing');
    });

    test('order board: 3 orders, replaced without any penalty, pays starlight and experience', () async {
      expect((await eco.arrive(festivals: false)).newBoard, isTrue);
      var s = await eco.load();
      expect(s.orders, hasLength(3));
      final stars = s.stock[Res.starlight], xp = s.xp;
      final due = s.boardDue - clock.now.millisecondsSinceEpoch;
      expect(due, inInclusiveRange(60 * min, 120 * min));
      final o = s.orders.first;
      await expectLater(eco.deliver(o.id), throwsA(isA<NotEnough>()));
      for (final e in o.wants.entries) {
        await db.insert('goods', {'recipe_id': e.key, 'amount': e.value + 1}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      expect(await eco.deliver(o.id), o.starlight);
      await expectLater(eco.deliver(o.id), throwsA(isA<IslandError>()), reason: 'only once');
      s = await eco.load();
      expect(s.stock[Res.starlight], stars + o.starlight);
      expect(s.xp, xp + o.xp);
      expect(s.goods.values.toSet(), {1});
      expect(s.orders, hasLength(2));
      later(const Duration(hours: 2));
      await eco.arrive(festivals: false);
      final n = await eco.load();
      expect(n.orders.where((x) => x.kind == OrderKind.normal), hasLength(3));
      expect(n.stock[Res.starlight], greaterThanOrEqualTo(s.stock[Res.starlight]), reason: 'late orders cost nothing');
      expect(n.xp, greaterThanOrEqualTo(s.xp));
    });

    test('Doris and Lumia at work', () async {
      await eco.setWorking('lumia', true);
      await eco.setWorking('doris', true);
      await eco.arrive(festivals: false);
      final s = await eco.load();
      expect(s.orders, hasLength(4));
      final o = s.orders.first;
      for (final e in o.wants.entries) {
        await db.insert('goods', {'recipe_id': e.key, 'amount': e.value}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      expect(await eco.deliver(o.id), (o.starlight * 1.20).round());
      final bonds = await db.query('creature_bonds');
      await eco.setWorking('doris', false);
      expect(await db.query('creature_bonds'), bonds, reason: 'friendship is not touched by work');
      expect((await eco.load()).crew.working, {'lumia'});
    });

    test('arrivals: beats count once, 16 finds at most, long absence costs nothing', () async {
      await eco.arrive();
      later(const Duration(minutes: 30));
      final a = await eco.arrive();
      expect(a.finds, inInclusiveRange(1, 3));
      expect((await eco.arrive()).finds, 0, reason: 'same beat again');
      later(const Duration(days: 3));
      await eco.arrive();
      var s = await eco.load();
      expect(s.finds.length, lessThanOrEqualTo(kMaxFinds));
      expect(s.finds.length, greaterThan(8));
      expect(s.letters.length, lessThanOrEqualTo(kMaxLetters));
      expect(s.letters.length, inInclusiveRange(3, 5), reason: 'six hours of mail');
      later(const Duration(days: 3));
      final before = s.finds.map((f) => f.id).toSet();
      await eco.arrive();
      s = await eco.load();
      expect(s.finds.map((f) => f.id).toSet(), containsAll(before), reason: 'old finds never disappear');
      // they lie on open, walkable ground
      final snap = await island.load();
      for (final f in s.finds) {
        expect(snap.unlocked, contains(zoneOfCell(f.x, f.y)));
      }
      expect(s.gifts.length, lessThanOrEqualTo(kMaxGifts));
      expect(s.orders.where((o) => o.kind == OrderKind.urgent).length, lessThanOrEqualTo(kMaxUrgent));
    });

    test('picking up, unwrapping and opening pay exactly once', () async {
      await eco.arrive();
      later(const Duration(hours: 8));
      await eco.arrive();
      var s = await eco.load();
      final f = s.finds.first;
      final got = await eco.pickUp(f.id);
      expect(got[f.res], f.amount);
      expect((await eco.pickUp(f.id)).isEmpty, isTrue);
      final g = s.gifts.first;
      expect((await eco.openGift(g.id)).amounts, g.bundle.amounts);
      expect((await eco.openGift(g.id)).isEmpty, isTrue);
      final l = s.letters.first;
      expect((await eco.openLetter(l.id)).amounts, l.bundle.amounts);
      expect((await eco.openLetter(l.id)).isEmpty, isTrue);
      s = await eco.load();
      expect(s.letters.any((x) => x.id == l.id && !x.isNew), isTrue, reason: 'opened letters stay in the collection');
      await eco.setWorking('chichiro', true);
      await eco.pickUp(s.finds.last.id);
      expect((await eco.load()).finds, isEmpty, reason: 'Chichiro gathers all of them');
    });

    test('all 50 letters come by, also in the relaxed rhythm', () async {
      for (final r in Rhythm.values) {
        final seen = <int>{};
        for (var i = 0; i < 400 && seen.length < kLetterCount; i++) {
          later(const Duration(hours: 4));
          await eco.arrive(rhythm: r);
          for (final l in (await eco.load()).letters.where((l) => l.isNew)) {
            await eco.openLetter(l.id);
            if (l.kind == MailKind.story && l.letter != null) seen.add(l.letter!); // a note's number is its own thing
          }
        }
        expect(seen, hasLength(kLetterCount), reason: r.name);
      }
    });

    test('real-life care gives academy experience once and is never charged', () async {
      await db.insert('progress', {'key': 'stardust', 'value': 300}, conflictAlgorithm: ConflictAlgorithm.replace);
      expect((await eco.load()).xp, 300);
      expect((await eco.load()).xp, 300);
      await db.update('progress', {'value': 340}, where: "key = 'stardust'");
      expect((await eco.load()).xp, 340);
      await island.buy('moon_lamp').catchError((_) {});
      expect((await db.query('progress', where: "key = 'stardust'")).single['value'], 340);
    });

    test('turning the clock back and forth can not break or drain anything', () async {
      final id = await put(first('garden', 2).id, 14, 14);
      await give({Res.dew: 5, Res.cloud: 5});
      await eco.craft('cloud_candy');
      later(const Duration(days: -10));
      expect((await eco.collect(id)).isEmpty, isTrue);
      expect(await eco.finishJobs(), isEmpty);
      await eco.arrive();
      later(const Duration(hours: 1));
      expect((await eco.collect(id))[Res.dew], 3);
      expect(await eco.finishJobs(), {'cloud_candy': 1});
      expect((await eco.arrive()).finds, greaterThan(0));
      final s = await eco.load();
      expect(s.stock.amounts.values.every((v) => v >= 0), isTrue);
    });

    test('a cosy week of play earns a sensible amount', () async {
      // a small island: 3 gardens, 3 houses, 2 towers, 2 lamps; visits every 4 hours by day.
      // A fixed week: with the real time of day, some runs left nothing spare to exchange.
      clock.now = DateTime(2026, 3, 2, 8);
      for (final (c, x) in [('garden', 13), ('garden', 16), ('garden', 19), ('cloud_homes', 22), ('cloud_homes', 25), ('cloud_homes', 28), ('observatory', 31), ('academy', 13)]) {
        await put(catalog.defs.firstWhere((d) => d.category == c && d.w == 2).id, x, c == 'academy' ? 20 : 14);
      }
      final start = (await eco.load()).stock[Res.starlight];
      var direct = 0;
      for (var visit = 0; visit < 7 * 5; visit++) {
        later(Duration(hours: visit % 5 == 4 ? 8 : 4));
        await eco.arrive();
        await eco.friendDrops();
        await eco.finishJobs();
        for (final b in (await eco.load()).buildings) {
          await eco.collect(b.placementId);
        }
        var s = await eco.load();
        for (final f in s.finds) {
          f.friend == null ? await eco.pickUp(f.id) : await eco.pickUpDrop(f.id);
        }
        for (final g in s.gifts) {
          await eco.openGift(g.id);
        }
        for (final l in s.letters.where((l) => l.isNew)) {
          await eco.openLetter(l.id);
        }
        for (final o in s.orders.where((o) => o.canDeliver(s.goods))) {
          await eco.deliver(o.id).catchError((_) => 0);
        }
        s = await eco.load();
        // what no order asks for is exchanged directly
        final asked = {for (final o in s.orders) ...o.wants.keys};
        final spare = {for (final e in s.goods.entries) if (!asked.contains(e.key) && recipeById.containsKey(e.key) && e.value > 0) e.key: e.value};
        if (spare.isNotEmpty) direct += await eco.exchange(spare);
        final wanted = [for (final o in s.orders) ...o.wants.keys, for (final r in recipesAt(s.level).reversed) r.id];
        for (final r in wanted) {
          await eco.craft(r).catchError((_) {});
        }
      }
      final s = await eco.load();
      final perDay = (s.stock[Res.starlight] - start) / 7;
      // generous, but the hundred buildings and all clouds still last for weeks
      final everything = catalog.defs.fold(0, (a, d) => a + d.cost) + [for (var n = kFreeZones; n < kLand.length; n++) zoneCost(kLand[n], {for (var i = 0; i < n; i++) '$i'})].fold(0, (a, b) => a + b);
      final days = everything / perDay;
      // ignore: avoid_print
      print('per day $perDay, of that direct ${direct / 7}; everything costs $everything = $days days; level ${s.level}');
      expect(days, inInclusiveRange(9, 45), reason: 'per day: $perDay');
      expect(direct, greaterThan(0));
      expect(s.level, inInclusiveRange(4, 16), reason: 'level ${s.level}');
    });
  });
}
