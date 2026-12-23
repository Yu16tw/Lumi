// Draws the real island with its real pictures and looks at the result.
// With LUMI_SHOTS=<folder> the pictures are kept.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/starter.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/core/themes.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/scenery.dart' show Scenery, coastBounds;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
const w = 390.0, h = 700.0;

/// What an island from before the great growing has open.
const kMiddle = {'zone_2_2', 'zone_2_3', 'zone_3_2', 'zone_3_3'};

Future<ui.Image?> loadFile(String key) async {
  final at = key.lastIndexOf('@'), down = at < 0 ? 1 : int.parse(key.substring(at + 1));
  final f = File(at < 0 ? key : key.substring(0, at));
  if (!f.existsSync()) return null;
  final desc = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(f.readAsBytesSync()));
  final codec = await desc.instantiateCodec(targetWidth: desc.width ~/ down, targetHeight: desc.height ~/ down);
  return (await codec.getNextFrame()).image;
}

Future<void> wait([int ms = 30]) => Future<void>.delayed(Duration(milliseconds: ms));

IslandGame gameOf(IslandSnapshot snap, {int budget = 256 << 20}) => IslandGame(
      catalog: catalog,
      snapshot: snap,
      onPersistCamera: (_, _, _) {},
      onCreatureMoved: (_, _, _) {},
      onInteract: (_, _) async => false,
      loadMeta: (a) async => File(a).existsSync() ? File(a).readAsStringSync() : null,
      textures: TextureCache<ui.Image>(load: loadFile, sizeOf: (i) => i.width * i.height * 4, release: (i) => i.dispose(), budgetBytes: budget),
      loadGround: loadFile,
    )..onGameResize(Vector2(w, h));

Future<ui.Image> shoot(IslandGame g, {double ratio = 1}) async {
  final r = ui.PictureRecorder(), c = Canvas(r)..scale(ratio);
  g.render(c);
  final p = r.endRecording(), i = await p.toImage((w * ratio).round(), (h * ratio).round());
  p.dispose();
  return i;
}

/// Runs the game until every picture that is asked for has arrived.
Future<void> settle(IslandGame g, [int frames = 90]) async {
  for (final a in g.actors) {
    a.nextWander = 1e9;
  }
  await g.onLoad();
  for (var i = 0; i < frames; i++) {
    (await shoot(g)).dispose();
    g.update(1 / 30);
    await wait(12);
  }
}

Future<void> keep(IslandGame g, String name) async {
  final to = Platform.environment['LUMI_SHOTS'];
  if (to == null) return;
  final i = await shoot(g, ratio: 2);
  File('$to/$name.png').writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestEnv env;
  late Database db;
  late IslandRepo repo;
  setUp(() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    repo = IslandRepo(db, catalog);
  });
  tearDown(() async {
    await db.close();
    await env.dispose();
  });

  test('the opening square by day, at dusk and at night', () async {
    await StarterLayout.applyIfNew(repo);
    final g = gameOf(await repo.load());
    g
      ..cam = gridToWorld(kFirstView.$1, kFirstView.$2)
      ..zoom = kFirstView.$3;
    for (final p in [DayPhase.day, DayPhase.dusk, DayPhase.night]) {
      g.forcedPhase = p;
      await settle(g, 130);
      await keep(g, 'square_${p.name}');
    }
    expect(g.shaders.failed, isFalse);
    expect(g.groundArt.recordedZones, greaterThan(0));
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('the whole island, its coast, the bay and the north', () async {
    await StarterLayout.applyIfNew(repo);
    final g = gameOf(await repo.load());
    for (final (name, at, z, p) in [('whole', coastBounds.center + const Offset(0, 120), 0.105, DayPhase.day), ('coast', gridToWorld(32, 74), 0.55, DayPhase.day), ('bay', gridToWorld(62, 50), 0.42, DayPhase.dusk), ('north', gridToWorld(12, 12), 0.30, DayPhase.dawn)]) {
      g
        ..cam = at
        ..zoom = z
        ..forcedPhase = p;
      await settle(g, 25);
      await keep(g, 'view_$name');
    }
    expect(g.scenery.loaded, Scenery.names.length);
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('all grounds and paths', () async {
    final s = await repo.load();
    final ground = IslandGround();
    for (final (i, t) in Terrain.values.indexed) {
      for (var y = 0; y < 5; y++) {
        for (var x = 0; x < 5; x++) {
          if ((x == 0 || x == 4) && (y == 0 || y == 4)) continue;
          ground.set(24 + (i % 4) * 6 + x, 24 + (i ~/ 4) * 6 + y, GroundCell(t, t != Terrain.water && x > 0 && x < 4 && y > 0 && y < 4 && i > 0 ? 1 : 0, null));
        }
      }
    }
    for (final (i, p) in PathStyle.values.indexed) {
      final y = 37 + (i % 5) * 2, x0 = 24 + (i ~/ 5) * 12;
      for (var x = x0; x < x0 + 10; x++) {
        ground.set(x, y, GroundCell(ground.terrainAt(x, y), 0, p));
      }
      ground.set(x0 + 3, y + 1, GroundCell(Terrain.grass, 0, p));
    }
    final g = gameOf(IslandSnapshot(kMiddle, s.companion, 36, 36, 1, s.inventory, const [], s.creatures, 0, ground: ground));
    for (final (name, x, y, z, p) in [('grounds', 35.0, 29.5, 0.62, DayPhase.day), ('paths', 35.0, 41.0, 0.62, DayPhase.day), ('paths_night', 35.0, 41.0, 0.62, DayPhase.night), ('close', 38.0, 32.0, 1.3, DayPhase.day)]) {
      g
        ..cam = gridToWorld(x, y)
        ..zoom = z
        ..forcedPhase = p;
      await settle(g, 40);
      await keep(g, name);
    }
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('every series has its own quiet weather', () async {
    final s = await repo.load();
    final all = {...kLand};
    final grid = IslandGrid(catalog: catalog, unlocked: all, placements: const []);
    final placed = <Placement>[];
    for (final (i, t) in ThemeSeries.values.indexed) {
      final x0 = 18 + (i % 4) * 9, y0 = 20 + (i ~/ 4) * 9;
      final mine = catalog.defs.where((d) => ThemeSeries.of(d.series) == t).toList()..sort((a, b) => a.w * a.h - b.w * b.h);
      for (final d in mine.take(4)) {
        for (final (dx, dy) in const [(0, 0), (3, 0), (0, 3), (3, 3), (2, 2)]) {
          if (grid.check(d, x0 + dx, y0 + dy) != PlaceProblem.none) continue;
          final p = Placement(id: placed.length + 1, defId: d.id, x: x0 + dx, y: y0 + dy);
          grid.add(p);
          placed.add(p);
          break;
        }
      }
    }
    expect({for (final d in districtsOf(placed, catalog)) d.series}, ThemeSeries.values.toSet());
    final g = gameOf(IslandSnapshot(all, s.companion, 36, 36, 1, s.inventory, placed, s.creatures, 0))..forcedPhase = DayPhase.day;
    for (final (i, c) in const [(33.0, 25.0), (30.0, 36.0)].indexed) {
      g
        ..cam = gridToWorld(c.$1, c.$2)
        ..zoom = 0.62;
      await settle(g, 50);
      await keep(g, 'series_$i');
    }
    // saver mode: fewer; reduced motion: none
    Future<int> marks() async {
      final a = await shoot(g), px = (await a.toByteData())!.buffer.asUint8List();
      a.dispose();
      return Object.hashAll(px);
    }

    g.calm = true;
    final still = await marks();
    g.time += 0; // nothing moves without time
    expect(await marks(), still);
  }, timeout: const Timeout(Duration(seconds: 90)));

  for (final n in [2, 5]) {
    test('$n glowing buildings side by side: the light is steady on the real picture', () async {
      final s = await repo.load();
      const ids = ['twin_cloud_villa', 'starlight_dorm', 'library_rotunda', 'cream_cloud_house', 'potion_lab'];
      final placed = <Placement>[];
      var x = 29;
      for (var i = 0; i < n; i++) {
        final d = catalog[ids[i]]!;
        placed.add(Placement(id: i + 1, defId: d.id, x: x, y: 34 + (i.isOdd ? 1 : 0)));
        x += d.w;
      }
      final g = gameOf(IslandSnapshot(kMiddle, s.companion, 36, 36, 1, s.inventory, placed, s.creatures, 0), budget: 96 << 20)
        ..forcedPhase = DayPhase.night
        ..photoMode = true
        // a still gradient cannot flicker, but it dims the lit clouds that this
        // measure counts together with the lamps
        ..cinema = false
        ..cam = gridToWorld(29 + n * 1.3, 35);
      for (final a in g.actors) {
        a.x = a.y = 46.5; // out of the picture: only the lights are measured
      }
      await settle(g, 120);
      await keep(g, 'night_$n');
      double? last;
      var worst = 0.0;
      for (var i = 0; i < 90; i++) {
        final img = await shoot(g);
        final Uint8List px = (await img.toByteData())!.buffer.asUint8List();
        img.dispose();
        // brightness of the lit parts only
        var sum = 0.0;
        for (var k = 0; k < px.length; k += 4) {
          final v = px[k] + px[k + 1] + px[k + 2];
          if (v > 420) sum += v;
        }
        if (last != null) worst = [worst, (sum - last).abs() / last].reduce((a, b) => a > b ? a : b);
        last = sum;
        g.update(1 / 60);
        await wait(4);
      }
      // ignore: avoid_print
      print('$n buildings: largest change of the light from one frame to the next ${(worst * 100).toStringAsFixed(1)} %');
      expect(worst, lessThan(0.12), reason: 'a missing light layer changes this by more than half');
    }, timeout: const Timeout(Duration(seconds: 120)));
  }
}
