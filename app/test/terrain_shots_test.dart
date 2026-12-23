import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/island/island_game.dart';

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

// A fixed mixed-terrain scene, to compare the look of the ground between builds.
// With LUMI_SHOTS=<folder> the pictures are kept.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('terrain scene at four times of day', () async {
    final env = await TestEnv.create();
    final db = await env.open(kDbVersion);
    final s = await IslandRepo(db, catalog).load();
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
    blob(Terrain.flowers, 34, 41, 3.6, 3);
    blob(Terrain.plaza, 41, 39, 3.2, 3);
    blob(Terrain.snow, 40, 31, 4.6, 3.6);
    // a terrace above the pool: waterfalls
    blob(Terrain.grass, 32, 31, 4.2, 3.4, 1);
    blob(Terrain.snow, 40.5, 29.5, 2.6, 2.2, 1);
    blob(Terrain.cloud, 44, 36, 2.6, 2.4);
    blob(Terrain.water, 34, 35.6, 4, 2.6);
    blob(Terrain.water, 37.5, 37, 2.2, 1.8);
    for (var y = 28; y < 44; y++) {
      if (ground.heightAt(37, y) == 0 && !ground.isWater(37, y)) {
        ground.set(37, y, GroundCell(ground.terrainAt(37, y), 0, PathStyle.stone));
      }
    }
    final snap = IslandSnapshot(kMiddle, s.companion, 36, 36, 1, s.inventory, const [], s.creatures, 0, ground: ground);
    final g = gameOf(snap);
    for (final a in g.actors) {
      a.x = 27.5 + g.actors.indexOf(a) % 3;
      a.y = 27.5 + g.actors.indexOf(a) ~/ 3;
    }
    for (final (name, x, y, z, p) in [
      ('wide', 36.0, 35.5, 0.62, DayPhase.day),
      ('close', 34.5, 34.0, 1.25, DayPhase.day),
      ('snow', 40.0, 31.0, 1.25, DayPhase.day),
      ('dawn', 36.0, 35.5, 0.9, DayPhase.dawn),
      ('dusk', 36.0, 35.5, 0.9, DayPhase.dusk),
      ('night', 36.0, 35.5, 0.9, DayPhase.night),
    ]) {
      g
        ..cam = gridToWorld(x, y)
        ..zoom = z
        ..forcedPhase = p;
      await settle(g, 45);
      await keep(g, name);
    }
    // the editor: a wide brush, a brush where it may not go, a whole zone
    g
      ..buildMode = true
      ..forcedPhase = DayPhase.day
      ..cam = gridToWorld(36, 35.5)
      ..zoom = 1.0
      ..brush = const GroundBrush(height: 1)
      ..brushSize = 3;
    await settle(g, 20);
    g.previewAt(g.worldToScreen(gridToWorld(38.5, 39.5)));
    await keep(g, 'brush');
    g
      ..brush = const GroundBrush(terrain: Terrain.flowers)
      ..planZone(g.worldToScreen(gridToWorld(38.5, 39.5)));
    await keep(g, 'zone');
    await db.close();
    await env.dispose();
  }, timeout: const Timeout(Duration(seconds: 120)));
}
