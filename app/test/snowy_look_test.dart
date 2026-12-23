// The 雪絨聖誕 look: pictures only, off until chosen.
// With LUMI_SHOTS=<folder> the pictures of the four hours are kept.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/land.dart';
import 'package:lumi/core/look.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/tour_code.dart';
import 'package:lumi/core/weather.dart';
import 'package:lumi/island/garland.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/scenery.dart';
import 'package:lumi/island/snow_fall.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';
import 'terrain_shots_test.dart' show catalog, gameOf, keep, kMiddle, settle, shoot;

/// Lawn, beds, moss, a pool, a terrace, a snow field of the player's own, a
/// stone path and a few buildings.
(IslandGround, List<Placement>) scene() {
  final ground = IslandGround();
  void blob(Terrain t, double cx, double cy, double rx, double ry, [int h = 0]) {
    for (var y = 20; y < 52; y++) {
      for (var x = 20; x < 52; x++) {
        final dx = (x + 0.5 - cx) / rx, dy = (y + 0.5 - cy) / ry;
        if (dx * dx + dy * dy <= 1) ground.set(x, y, GroundCell(t, h, ground.pathAt(x, y)));
      }
    }
  }

  blob(Terrain.moss, 29.5, 38, 3.4, 3.2);
  blob(Terrain.flowers, 33, 41, 3.6, 3);
  blob(Terrain.plaza, 41, 39, 3.2, 3);
  blob(Terrain.snow, 43, 31, 3.2, 3);
  blob(Terrain.grass, 31, 30, 4.2, 3.4, 1);
  blob(Terrain.water, 34, 35.6, 3.6, 2.4);
  for (var y = 28; y < 46; y++) {
    if (ground.heightAt(38, y) == 0 && !ground.isWater(38, y)) ground.set(38, y, GroundCell(ground.terrainAt(38, y), 0, PathStyle.stone));
  }
  var id = 0;
  final placed = [
    for (final (def, x, y) in const [
      ('cream_cloud_house', 34, 29), ('potion_lab', 40, 34), ('star_post_office', 29, 41), ('academy_gate', 36, 42),
      ('star_lantern', 37, 34), ('moon_lamp', 39, 37), ('blossom_tree', 31, 35), ('lily_pond', 41, 41),
    ])
      Placement(id: ++id, defId: def, x: x, y: y, flipped: false, level: 1),
  ];
  return (ground, placed);
}

IslandGame village({int budget = 256 << 20, Set<String> open = kMiddle}) {
  final (ground, placed) = scene();
  final g = gameOf(IslandSnapshot(open, 'doris', 36, 36, 1, const {}, placed, const {}, 0, ground: ground), budget: budget);
  for (final (i, a) in g.actors.indexed) {
    a.x = 35.5 + i % 3;
    a.y = 38.5 + i ~/ 3;
  }
  return g;
}

/// Share of pixels with any channel all the way up.
Future<double> burnt(ui.Image i) async {
  final b = (await i.toByteData())!;
  var n = 0;
  for (var k = 0; k < b.lengthInBytes; k += 4) {
    if (b.getUint8(k) >= 254 && b.getUint8(k + 1) >= 254 && b.getUint8(k + 2) >= 254) n++;
  }
  return n / (b.lengthInBytes / 4);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('off until chosen, kept in the settings and carried by a backup', () async {
    SharedPreferences.setMockInitialValues({});
    final p = Prefs(await SharedPreferences.getInstance());
    await p.migrate();
    expect(p.islandLook, IslandLook.none);
    await p.setIslandLook(IslandLook.snowyChristmas);
    final saved = p.exportAll();
    expect(saved['island_look'], 'snowy_christmas');
    SharedPreferences.setMockInitialValues({});
    final other = Prefs(await SharedPreferences.getInstance());
    await other.importAll(saved);
    expect(other.islandLook, IslandLook.snowyChristmas);
    await other.importAll({'island_look': 'something newer'});
    expect(other.islandLook, IslandLook.none);

    final env = await TestEnv.create();
    final db = await env.open(kDbVersion);
    await p.setIslandLook(IslandLook.snowyChristmas);
    expect((await exportData(db, p))['prefs'], containsPair('island_look', 'snowy_christmas'));
    await db.close();
    await env.dispose();
  });

  test('a sightseeing code carries the look; a plain island makes the code it always made', () {
    final (ground, placed) = scene();
    TourIsland island(IslandLook look) =>
        TourIsland(uid: '0011223344556677', name: '雪島', unlocked: kMiddle, ground: ground, placements: placed, time: 'night', look: look);
    final plain = encodeTour(island(IslandLook.none)), snowy = encodeTour(island(IslandLook.snowyChristmas));
    expect(snowy, isNot(plain));
    expect(readTour(plain, catalog).look, IslandLook.none);
    final back = readTour(snowy, catalog);
    expect(back.look, IslandLook.snowyChristmas);
    expect(back.time, 'night');
  });

  test('snow falls in three depths, sways a little and hangs still when asked', () {
    final snow = SnowFall();
    void frame(double t, {bool light = false, double density = 1}) {
      final r = ui.PictureRecorder();
      snow.paint(Canvas(r), const Size(390, 700), t, light: light, density: density);
      r.endRecording().dispose();
    }

    frame(0);
    expect(snow.drawn, [24, 18, 6]);
    final first = [for (var k = 0; k < 3; k++) List.of(snow.positions(k))];
    frame(0);
    expect([for (var k = 0; k < 3; k++) List.of(snow.positions(k))], first);
    frame(1);
    for (var k = 0; k < 3; k++) {
      final now = snow.positions(k), d = kSnowDepths[k];
      for (var i = 0; i < snow.drawn[k]; i++) {
        final dx = now[i * 4 + 2] - first[k][i * 4 + 2], dy = now[i * 4 + 3] - first[k][i * 4 + 3];
        expect(dx.abs(), anyOf(lessThanOrEqualTo(2 * d.drift), greaterThan(300)), reason: 'sway, or around the edge');
        if (dy > 0) expect(dy, inInclusiveRange(700 / d.maxFall - 1, 724 / d.minFall + 1));
      }
    }
    frame(0, light: true);
    expect(snow.drawn, [10, 4, 0]);
    frame(0, density: 0);
    expect(snow.drawn, [0, 0, 0]);
    expect(kSnowDepths.fold(0, (s, d) => s + d.count), lessThanOrEqualTo(60));
    snow.dispose();
  });

  test('lights: five champagne, two berry and three cream in ten, breathing 12 % and never blinking', () {
    final count = <int, int>{};
    for (var i = 0; i < 10; i++) {
      count.update(bulbColor(i).toARGB32(), (n) => n + 1, ifAbsent: () => 1);
    }
    expect(count.values.toList()..sort(), [2, 3, 5]);
    for (var t = 0.0; t < 30; t += 0.05) {
      expect(breath(3, t, calm: false), inInclusiveRange(0.88, 1.12));
      expect((breath(3, t + 1 / 60, calm: false) - breath(3, t, calm: false)).abs(), lessThan(0.01));
      expect(breath(3, t, calm: true), 1);
    }
    expect(kPineSwags.fold(0, (s, r) => s + r.length), 28);
    expect(kPineSwags, hasLength(4));
  });

  test('every light hangs on the pine', () async {
    final codec = await ui.instantiateImageCodec(File(Scenery.asset('pine')).readAsBytesSync());
    final img = (await codec.getNextFrame()).image, bytes = (await img.toByteData())!;
    for (final u in kPineSwags.expand((r) => r)) {
      final x = (u.dx * img.width).floor(), y = (u.dy * img.height).floor();
      expect(bytes.getUint8((y * img.width + x) * 4 + 3), greaterThan(150), reason: '$u');
    }
  });

  test('there is a snow layer for every building, and the folder is part of the app', () {
    for (final d in catalog.defs) {
      expect(File(snowAsset(d.id)).existsSync(), isTrue, reason: d.id);
    }
    for (final n in ['pine', 'pink', 'shrub', 'boulder', 'rock_a', 'rock_b', 'rock_c', 'rock_d']) {
      expect(File(Scenery.asset('snow:$n')).existsSync(), isTrue, reason: n);
    }
    expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/snow/'));
  });

  test('switching paints the ground anew, changes not one cell and stops the rain', () async {
    final g = village()..weatherOf = (_) => const Weather(rain: 1, wet: 1, mist: 0.5);
    g.forcedPhase = DayPhase.day;
    await settle(g, 40);
    final cells = {for (final e in g.grid.ground.cells.entries) e.key: (e.value.terrain, e.value.elevation, e.value.path)};
    final before = g.groundArt.recordings;
    expect(g.weather.rain, 1);
    g.look = IslandLook.snowyChristmas;
    g.update(1 / 30);
    (await shoot(g)).dispose();
    expect(g.groundArt.recordings, greaterThan(before));
    expect((g.weather.rain, g.weather.wet, g.weather.mist), (0, 0, 0.5));
    expect(g.light.sky1, Lighting.snow[DayPhase.day]!.sky1);
    expect(g.snowFall.drawn.reduce((a, b) => a + b), greaterThan(0));
    g.look = IslandLook.none;
    g.update(1 / 30);
    (await shoot(g)).dispose();
    expect(g.weather.rain, 1);
    expect({for (final e in g.grid.ground.cells.entries) e.key: (e.value.terrain, e.value.elevation, e.value.path)}, cells);
    g.onRemove();
  }, timeout: const Timeout(Duration(seconds: 120)));

  test('the four hours under snow: hardly a pixel burnt out', () async {
    // the whole island open, so that the shore and its pines are not under cloud
    final g = village(open: kLand.toSet())..photoMode = true;
    // the southernmost pine stands for the shore
    final pine = Scenery.shore.props
        .where((p) => Scenery.dressed(p.name, snowy: true) == 'pine')
        .reduce((a, b) => a.at.dy > b.at.dy ? a : b);
    final shore = pine.at - const Offset(0, 120);
    for (final p in DayPhase.values) {
      for (final (where, at, z) in [('village', gridToWorld(36, 36.5), 0.85), ('shore', shore, 1.0)]) {
        g
          ..cam = at
          ..zoom = z
          ..forcedPhase = p;
        for (final look in IslandLook.values) {
          g.look = look;
          await settle(g, 40);
          final i = await shoot(g);
          if (look == IslandLook.snowyChristmas) {
            final share = await burnt(i);
            // ignore: avoid_print
            print('${p.name} $where: ${(share * 100).toStringAsFixed(2)} % at full white');
            expect(share, lessThanOrEqualTo(0.01), reason: '${p.name} $where');
            expect(g.scenery.litTrees, lessThanOrEqualTo(kLitTrees));
            if (where == 'shore') expect(g.scenery.litTrees, greaterThan(0));
          }
          i.dispose();
          await keep(g, '${p.name}_${where}_${look == IslandLook.none ? 'before' : 'snow'}');
        }
      }
    }
    g.onRemove();
  }, timeout: const Timeout(Duration(seconds: 420)));
}
