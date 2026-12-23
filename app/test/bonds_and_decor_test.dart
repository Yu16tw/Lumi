// Friendship milestones and the ornaments: given once, kept, never in the way.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/bonds.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/decor.dart';
import 'package:lumi/core/island.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

void main() {
  late TestEnv env;
  late Database db;
  final clock = Clock(DateTime(2026, 12, 23, 9));
  setUp(() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    clock.now = DateTime(2026, 12, 23, 9);
  });
  tearDown(() async {
    await db.close();
    await env.dispose();
  });

  Future<void> like(String id, int affinity) =>
      db.insert('creature_bonds', {'creature': id, 'affinity': affinity, 'updated_at': 0}, conflictAlgorithm: ConflictAlgorithm.replace);

  test('19 gives nothing, 20 gives the keepsake once', () async {
    final repo = BondRepo(db, clock: clock.call);
    await like('lumia', 19);
    expect(await repo.award(), isEmpty);
    await like('lumia', 20);
    expect((await repo.award()).single.kind, BondKind.keepsake);
    expect(await repo.award(), isEmpty);
    expect(await db.query('friend_keepsakes'), hasLength(1));
    expect(await repo.unseen(), hasLength(1));
    await repo.markSeen();
    expect(await repo.unseen(), isEmpty);
  });

  test('an old friendship gets everything at once, long letters one a day', () async {
    final repo = BondRepo(db, clock: clock.call);
    await like('lumia', 400);
    await like('puffy', 180);
    await like('fluff', 500); // one of the first friends: no rewards of its own
    expect(await repo.award(), hasLength(8));
    expect(await repo.confidants(), {'lumia', 'puffy'});
    expect(await db.query('progress', where: 'key LIKE ?', whereArgs: ['frame_friend_%']), hasLength(2));
    Future<int> letters() async => (await db.query('letters', where: "kind = 'bond'")).length;
    expect(await letters(), 1);
    await repo.award();
    expect(await letters(), 1);
    clock.now = DateTime(2026, 12, 24, 0, 5);
    await repo.award();
    await repo.award();
    expect(await letters(), 2);
    clock.now = DateTime(2026, 12, 25, 9);
    await repo.award();
    expect(await letters(), 2);
  });

  test('a failure half way gives nothing at all', () async {
    await like('lumia', 60);
    await db.execute("CREATE TRIGGER boom BEFORE INSERT ON progress BEGIN SELECT RAISE(ABORT, 'no'); END");
    await expectLater(BondRepo(db, clock: clock.call).award(), throwsA(isA<DatabaseException>()));
    expect(await db.query('bond_rewards'), isEmpty);
    expect(await db.query('friend_keepsakes'), isEmpty);
  });

  test('an ornament is set down, turned and put away', () async {
    await like('noah', 20);
    await BondRepo(db, clock: clock.call).award();
    final repo = DecorRepo(db);
    var d = (await repo.load()).single;
    expect(d.placed, isFalse);
    await repo.place(d, 20, 21, flipped: true);
    d = (await repo.load()).single;
    expect((d.x, d.y, d.flipped, d.owner), (20, 21, true, 'noah'));
    expect(() => repo.place(d, 72, 0), throwsArgumentError);
    await repo.putAway(d);
    expect((await repo.load()).single.placed, isFalse);
  });

  test('the nearest free cell is found, and taken cells are passed over', () async {
    final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
    final grid = IslandGrid(catalog: catalog, unlocked: const {'zone_1_1'});
    const from = math.Point(18, 18);
    final first = decorSpot(grid, from, const [])!;
    final next = decorSpot(grid, from, [DecorItem(DecorSource.keepsake, 'a', 'noah', x: first.x, y: first.y)])!;
    expect(next, isNot(first));
    expect(decorFits(grid, 0, 0), isFalse, reason: 'under the clouds');
  });
}
