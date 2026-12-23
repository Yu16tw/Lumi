// The heaviest island there can be: 26 squares of land, terraces, water, paths everywhere,
// 60 buildings, districts, ten strolling friends. Counts the work of one frame on the
// processor (moving everything and recording the picture), not the graphics chip.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/core/weather.dart';
import 'package:lumi/island/island_game.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

(IslandGame, int, int) heaviest(ui.Image dot) {
  final rng = math.Random(11), ground = IslandGround();
  for (var y = 0; y < kGrid; y++) {
    for (var x = 0; x < kGrid; x++) {
      final high = (x ~/ 6 + y ~/ 6) % 3 == 0 && x % 6 < 4 && y % 6 < 4;
      final path = y % 6 == 5 || x % 6 == 5;
      final water = !high && !path && (x ~/ 6 * 5 + y ~/ 6 * 3) % 7 == 0;
      ground.set(x, y, GroundCell(water ? Terrain.water : Terrain.values[(x ~/ 6 + y ~/ 6 * 2) % Terrain.values.length] == Terrain.water ? Terrain.moss : Terrain.values[(x ~/ 6 + y ~/ 6 * 2) % Terrain.values.length], high ? 1 : 0, path ? PathStyle.values[(x + y) ~/ 9 % PathStyle.values.length] : null));
    }
  }
  final grid = IslandGrid(catalog: catalog, unlocked: allZones().toSet(), placements: const [], ground: ground);
  final placed = <Placement>[];
  final defs = [...catalog.defs]..sort((a, b) => a.series.compareTo(b.series));
  for (var tries = 0; placed.length < 60 && tries < 20000; tries++) {
    final d = defs[(placed.length * 5 ~/ 3) % defs.length], x = rng.nextInt(kGrid), y = rng.nextInt(kGrid);
    if (grid.check(d, x, y) != PlaceProblem.none) continue;
    final p = Placement(id: placed.length + 1, defId: d.id, x: x, y: y, level: 1 + rng.nextInt(5));
    grid.add(p);
    placed.add(p);
  }
  final g = IslandGame(
    catalog: catalog,
    snapshot: IslandSnapshot(grid.unlocked, 'doris', 36, 36, 1, const {}, placed, const {}, 0, ground: ground),
    onPersistCamera: (_, _, _) {},
    onCreatureMoved: (_, _, _) {},
    onInteract: (_, _) async => false,
    loadMeta: (a) async => File(a).existsSync() ? File(a).readAsStringSync() : null,
    // small stand-ins with the right cost in the books
    textures: TextureCache<ui.Image>(load: (_) async => dot, sizeOf: (_) => 200000, release: (_) {}, budgetBytes: 256 << 20),
    loadGround: (_) async => dot.clone(),
  )..onGameResize(Vector2(412, 915));
  g.finds = [for (var i = 0; i < 12; i++) FoundItem(i, Res.values[i % Res.values.length], 1, rng.nextInt(kGrid), rng.nextInt(kGrid), false)];
  for (final a in g.actors) {
    final c = g.grid.nearestFree(30 + rng.nextInt(12), 30 + rng.nextInt(12), floating: a.floats)!;
    (a..x = c.x + 0.5).y = c.y + 0.5;
    a.nextWander = rng.nextDouble();
  }
  return (g, placed.length, ground.cells.length);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('one frame of the heaviest island stays far below 16 ms', () async {
    final dot = await () {
      final r = ui.PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 8, 8), Paint());
      return r.endRecording().toImage(8, 8);
    }();
    for (final (name, saver, zoom, at, rain) in const [
      ('flagship, close', false, 1.0, (36.0, 36.0), false),
      ('flagship, many buildings', false, 0.42, (36.0, 36.0), false),
      ('flagship, the whole island', false, 0.10, (36.0, 36.0), false),
      ('flagship, at the falls', false, 0.8, (37.0, 72.0), false),
      ('power saving, close', true, 1.0, (36.0, 36.0), false),
      ('power saving, the whole island', true, 0.10, (36.0, 36.0), false),
      ('flagship, close, rain', false, 1.0, (36.0, 36.0), true),
      ('power saving, close, rain', true, 1.0, (36.0, 36.0), true),
    ]) {
      final (g, houses, cells) = heaviest(dot);
      g
        ..saver = saver
        ..zoom = zoom
        ..cam = gridToWorld(at.$1, at.$2)
        ..forcedPhase = DayPhase.night
        ..weatherOf = rain ? (_) => const Weather(rain: 1, wet: 1) : null;
      await g.onLoad();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final times = <double>[];
      for (var i = 0; i < 420; i++) {
        final w = Stopwatch()..start();
        g.update(1 / 60);
        final r = ui.PictureRecorder(), c = Canvas(r);
        g.render(c);
        r.endRecording().dispose();
        w.stop();
        if (i >= 120) times.add(w.elapsedMicroseconds / 1000);
        if (i % 20 == 0) await Future<void>.delayed(Duration.zero);
      }
      times.sort();
      final mean = times.reduce((a, b) => a + b) / times.length, p95 = times[(times.length * 0.95).floor()];
      // ignore: avoid_print
      print('$name: $houses buildings, $cells painted cells: mean ${mean.toStringAsFixed(2)} ms, 95 % below ${p95.toStringAsFixed(2)} ms');
      expect(houses, 60);
      // debug mode on a busy build machine; a phone runs compiled code
      expect(mean, lessThan(16));
      // taps need to know the shape of what was drawn
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(catalog.defs.any((d) => g.hasMask(d.id)), isTrue);
      g.onRemove();
    }
  }, timeout: const Timeout(Duration(seconds: 200)));
}
