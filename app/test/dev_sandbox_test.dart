// The tester panel: off unless switched on, and it never rewrites what the
// player has really unlocked, owns or paid for.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/dev_sandbox.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/island/island_game.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
const kept = ['island_state', 'island_inventory', 'progress', 'stored_levels', 'resources'];

void main() {
  late TestEnv env;
  late Database db;
  late IslandRepo repo;

  setUp(() async {
    env = await TestEnv.create();
    db = (await openLumiDb(factory: env.factory, path: env.dbPath, backupDir: env.backupDir)).db!;
    repo = IslandRepo(db, catalog);
    await repo.load();
  });
  tearDown(() async {
    DevSandbox.unlockAllClouds.value = false;
    DevSandbox.unlimitedBuild.value = false;
    await db.close();
    await env.dir.delete(recursive: true);
  });

  Future<String> real() async => [for (final t in kept) '$t ${await db.query(t)}'].join('\n');

  /// A free cell for a building of one by one, inside an opened square.
  Future<(int, int)> spot(BuildingDef d) async {
    final grid = await repo.gridIn(db);
    for (var y = 0; y < kGrid; y++) {
      for (var x = 0; x < kGrid; x++) {
        if (grid.check(d, x, y) == PlaceProblem.none) return (x, y);
      }
    }
    fail('no room');
  }

  test('both switches start off', () {
    expect(DevSandbox.unlockAllClouds.value, isFalse);
    expect(DevSandbox.unlimitedBuild.value, isFalse);
    expect(DevSandbox.cloudsOpen, isFalse);
    expect(DevSandbox.freeBuild, isFalse);
  });

  test('unlockAllClouds writes nothing and opens no ground to build on', () async {
    final before = await real(), open = (await repo.load()).unlocked;
    final game = IslandGame(
        catalog: catalog,
        snapshot: await repo.load(),
        onPersistCamera: (_, _, _) {},
        onCreatureMoved: (_, _, _) {},
        onInteract: (_, _) async => false);
    expect(game.shownZones, open);
    DevSandbox.unlockAllClouds.value = true;
    expect(DevSandbox.cloudsOpen, isTrue);
    expect(game.shownZones, allZones().toSet());
    expect(game.grid.unlocked, open);
    expect((await repo.load()).unlocked, open);
    final grid = await repo.gridIn(db);
    final shut = allZones().firstWhere((z) => !open.contains(z));
    expect(grid.isOpen(zoneXY(shut).zx * kZoneCells, zoneXY(shut).zy * kZoneCells), isFalse);
    expect(await real(), before);
    DevSandbox.unlockAllClouds.value = false;
    expect(game.shownZones, open);
  });

  test('unlimitedBuild lifts the count and costs nothing, and can be switched off', () async {
    final d = catalog.defs.firstWhere((d) => d.w == 1 && d.h == 1 && !d.isZoneReward);
    Future<void> place() async {
      final (x, y) = await spot(d);
      await repo.place(d.id, x, y);
    }

    await db.insert('stored_levels', {'building_def_id': d.id, 'level': 3});
    await db.delete('island_inventory', where: 'building_def_id = ?', whereArgs: [d.id]);
    await expectLater(place(), throwsA(isA<IslandError>()));
    final before = await real();

    DevSandbox.unlimitedBuild.value = true;
    await place();
    await place();
    final built = await db.query('island_placements', where: 'building_def_id = ?', whereArgs: [d.id]);
    expect(built, hasLength(2));
    expect(built.map((r) => r['level']), everyElement(1));
    expect(await real(), before);

    DevSandbox.unlimitedBuild.value = false;
    await expectLater(place(), throwsA(isA<IslandError>()));
  });
}
