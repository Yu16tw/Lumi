import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cozy/thanks.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/keepers.dart';
import 'package:lumi/core/friend_duty.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/economy/surprises.dart';
import 'package:lumi/core/island.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

void main() {
  late TestEnv env;
  late Database db;
  late EconomyRepo eco;
  final clock = Clock(DateTime(2026, 12, 22, 10));

  Future<int> put(String defId, int x) => db.insert('island_placements', {
        'building_def_id': defId, 'grid_x': x, 'grid_y': 20, 'is_flipped': 0, 'placed_at': 0, //
        'level': 1, 'last_collected_at': clock.now.millisecondsSinceEpoch, 'theme_series': catalog[defId]!.series,
      });

  Future<Set<String>> stations() async => {for (final r in await db.query('stations')) r['creature_id'] as String};
  Future<Map<String, int>> keepers() async => {for (final k in (await loadKeepers(db)).values) k.friend: k.placementId};
  Future<List<int>> cards() async =>
      [for (final r in await db.query('letters', where: 'kind = ?', whereArgs: [MailKind.thanks.name])) r['letter'] as int];

  setUp(() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    clock.now = DateTime(2026, 12, 22, 10);
    eco = EconomyRepo(db, catalog, clock: clock.call);
  });
  tearDown(() async {
    await db.close();
    await env.dispose();
  });

  test('every egg building exists and belongs to one of the ten friends', () {
    expect(kKeeperHome.keys.toSet(), friendSpecs.keys.toSet());
    for (final id in kKeeperHome.values) {
      expect(catalog[id], isNotNull, reason: id);
    }
  });

  test('one friend keeps one building, one building has one keeper', () async {
    final house = await put('cream_cloud_house', 20), lab = await put('potion_lab', 24);
    await assignKeeper(eco, 'puffy', house);
    await assignKeeper(eco, 'puffy', lab);
    expect(await keepers(), {'puffy': lab});
    await assignKeeper(eco, 'vera', lab);
    expect(await keepers(), {'vera': lab});
    await restKeeper(eco, 'vera');
    expect(await keepers(), isEmpty);
  });

  test('only a building of the friend\'s own kind sends it to work', () async {
    final house = await put('cream_cloud_house', 20), lab = await put('potion_lab', 24);
    await assignKeeper(eco, 'nimo', house);
    expect(await stations(), {'nimo'});
    await assignKeeper(eco, 'nimo', lab);
    expect(await stations(), isEmpty);
    await assignKeeper(eco, 'nimo', house);
    await assignKeeper(eco, 'puffy', house); // nimo goes strolling
    expect(await stations(), isEmpty);
    await assignKeeper(eco, 'nimo', house);
    await restKeeper(eco, 'nimo');
    expect(await stations(), isEmpty);
  });

  test('a post without a building keeps its bonus while keeping a shop', () async {
    final house = await put('cream_cloud_house', 20);
    await eco.setWorking('doris', true);
    await assignKeeper(eco, 'doris', house);
    await restKeeper(eco, 'doris');
    expect(await stations(), {'doris'});
  });

  test('a building of another kind makes exactly what it made before', () async {
    final house = await put('cream_cloud_house', 20);
    Future<Rate> rate() async {
      final s = await eco.load();
      return rateOf(s.buildings.singleWhere((p) => p.placementId == house), crew: s.crew, hour: clock.now.hour);
    }

    final before = await rate();
    await assignKeeper(eco, 'puffy', house);
    final after = await rate();
    expect((after.res, after.perCycle, after.starlightPerCycle, after.cycleMs),
        (before.res, before.perCycle, before.starlightPerCycle, before.cycleMs));
  });

  test('what was ready is harvested before a bonus starts', () async {
    final house = await put('cream_cloud_house', 20);
    clock.now = clock.now.add(const Duration(hours: 5));
    final waiting = (await eco.load()).stock[Res.cloud];
    await assignKeeper(eco, 'nimo', house);
    expect((await eco.load()).stock[Res.cloud], greaterThan(waiting));
  });

  test('a failed change leaves everything as it was', () async {
    final house = await put('cream_cloud_house', 20);
    await assignKeeper(eco, 'nimo', house);
    clock.now = clock.now.add(const Duration(hours: 5));
    final stock = (await eco.load()).stock[Res.cloud];
    await db.execute("CREATE TRIGGER boom BEFORE INSERT ON shop_keepers BEGIN SELECT RAISE(ABORT, 'boom'); END");
    await expectLater(assignKeeper(eco, 'puffy', house), throwsA(anything));
    expect(await keepers(), {'nimo': house});
    expect(await stations(), {'nimo'});
    expect((await eco.load()).stock[Res.cloud], stock);
  });

  test('a stored or replaced building leaves its keeper strolling', () async {
    final house = await put('cream_cloud_house', 20);
    await assignKeeper(eco, 'puffy', house);
    await db.delete('island_placements', where: 'id = ?', whereArgs: [house]);
    expect(await keepers(), isEmpty);
    final lab = await put('potion_lab', 24);
    await assignKeeper(eco, 'puffy', lab);
    expect(await keepers(), {'puffy': lab});
    await db.update('island_placements', {'building_def_id': 'nap_pod'}, where: 'id = ?', whereArgs: [lab]);
    expect(await keepers(), isEmpty);
  });

  test('the first visit to the favourite place sends one postcard', () async {
    final pod = await put('nap_pod', 20), house = await put('cream_cloud_house', 24);
    expect(await assignKeeper(eco, 'nimo', house), isFalse);
    expect(await assignKeeper(eco, 'puffy', pod), isFalse);
    expect(await assignKeeper(eco, 'nimo', pod), isTrue);
    expect(await assignKeeper(eco, 'nimo', pod), isFalse);
    await restKeeper(eco, 'nimo');
    expect(await assignKeeper(eco, 'nimo', pod), isFalse);
    final sent = await cards();
    expect(sent, hasLength(1));
    expect(sent.single, greaterThanOrEqualTo(kShopThanksStart));
    expect(thanksAt(sent.single)!.from, 'nimo');
    expect((await eco.load()).newLetters, 0);
  });

  test('moods are calm words', () {
    final pod = catalog['nap_pod']!;
    expect(keeperMood('puffy', pod, 2), FriendMood.sleepy);
    expect(keeperMood('nimo', pod, 10), FriendMood.happy);
    expect(keeperMood('nimo', catalog['cream_cloud_house']!, 10), FriendMood.focused);
    expect(keeperMood('puffy', pod, 20), FriendMood.leisurely);
  });
}
