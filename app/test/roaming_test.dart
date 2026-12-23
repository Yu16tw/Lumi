import 'package:lumi/island/day_phase.dart';
// Who covers whom, what is under the finger, and what ten friends do all day.

import 'dart:io';
import 'dart:math' as math;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/lore.dart';
import 'package:lumi/core/themes.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/data.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/roaming.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

IslandGrid gridWith({List<Placement> placements = const [], IslandGround? ground}) =>
    IslandGrid(catalog: catalog, unlocked: {...kStartZones}, placements: placements, ground: ground ?? IslandGround());

IslandGround terrace(int x0, int y0, int x1, int y1, [IslandGround? on]) {
  final g = on ?? IslandGround();
  for (var y = y0; y <= y1; y++) {
    for (var x = x0; x <= x1; x++) {
      g.set(x, y, const GroundCell(Terrain.grass, 1, null));
    }
  }
  return g;
}

IslandGame gameWith({List<Placement> placements = const [], IslandGround? ground, List<String> Function(String, String, [String?])? own, void Function(String, String)? touched}) => IslandGame(
      catalog: catalog,
      snapshot: IslandSnapshot({...kStartZones}, 'doris', 24, 24, 1, const {}, placements, const {}, 0, ground: ground ?? IslandGround()),
      onPersistCamera: (_, _, _) {},
      onCreatureMoved: (_, _, _) {},
      onInteract: (id, kind) async {
        touched?.call(id, kind);
        return false;
      },
      ownLines: own,
      loadMeta: (_) async => null,
      loadGround: (_) async => null,
    )
      ..onGameResize(Vector2(390, 700))
      // no pictures are loaded here; a friend with walking pictures waits for theirs in the app
      ..actors.forEach((a) => a.hasMoveFrames = a.creature.moving);

/// A little town with something of everything.
IslandGame town({List<String> Function(String, String, [String?])? own}) {
  final g = terrace(26, 14, 33, 19);
  for (var x = 14; x < 34; x++) {
    g.set(x, 24, const GroundCell(Terrain.grass, 0, PathStyle.stone));
  }
  for (var y = 20; y < 34; y++) {
    if (g.at(24, y).path == null) g.set(24, y, const GroundCell(Terrain.grass, 0, PathStyle.cobble));
  }
  for (var y = 28; y < 33; y++) {
    for (var x = 27; x < 33; x++) {
      g.set(x, y, const GroundCell(Terrain.water, 0, null));
    }
  }
  return gameWith(ground: g, own: own, placements: [
    Placement(id: 1, defId: 'cream_cloud_house', x: 16, y: 20),
    Placement(id: 2, defId: 'library_rotunda', x: 19, y: 20),
    Placement(id: 3, defId: 'potion_lab', x: 16, y: 26),
    Placement(id: 4, defId: 'starlight_dorm', x: 28, y: 15),
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('who covers whom', () {
    DepthBox box(Object o, int id, double x, double y, double w, double h, [int layer = 1]) => DepthBox(o, id, x, y, x + w, y + h, layer: layer);

    test('a wide house next to small ones is sorted by what really overlaps', () {
      // the middle of the long house is nearer than the lamp, but the lamp stands in front of it
      final long = box('long', 1, 10, 10, 6, 2), lamp = box('lamp', 2, 10, 12, 1, 1), back = box('back', 3, 12, 9, 1, 1);
      for (final order in [
        [long, lamp, back],
        [back, lamp, long],
        [lamp, back, long],
      ]) {
        expect([for (final b in depthSorted(order)) b.item], ['back', 'long', 'lamp']);
      }
    });

    test('many random houses: never something in front that is painted first', () {
      final rng = math.Random(5);
      for (var round = 0; round < 40; round++) {
        final boxes = <DepthBox>[];
        for (var i = 0; i < 40; i++) {
          final w = 1 + rng.nextInt(4), h = 1 + rng.nextInt(4), x = rng.nextInt(24), y = rng.nextInt(24);
          final b = box(i, i, x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble());
          if (boxes.any((o) => o.x0 < b.x1 && b.x0 < o.x1 && o.y0 < b.y1 && b.y0 < o.y1)) continue;
          boxes.add(b);
        }
        final s = depthSorted(boxes);
        expect(s, hasLength(boxes.length));
        for (var i = 0; i < s.length; i++) {
          for (var j = i + 1; j < s.length; j++) {
            expect(paintedFirst(s[j], s[i]), isNot(true), reason: 'round $round: ${s[j].item} must come before ${s[i].item}');
          }
        }
        expect([for (final b in depthSorted(boxes.reversed.toList())) b.item], [for (final b in s) b.item], reason: 'always the same order');
      }
    });

    test('friends, a find, a house and the edge of a terrace', () {
      final g = gameWith(ground: terrace(24, 24, 27, 27), placements: [Placement(id: 1, defId: 'cream_cloud_house', x: 18, y: 20)]);
      final behind = g.actor('noah')!, front = g.actor('fiona')!, up = g.actor('vera')!, hidden = g.actor('doris')!;
      (behind..x = 19).y = 19.5; // behind the house
      (front..x = 19).y = 23.5; // in front of it
      (up..x = 24.5).y = 24.5; // on the terrace, at its back corner
      (hidden..x = 24.5).y = 23.5; // on the lawn behind the terrace
      g.finds = [FoundItem(9, Res.dew, 1, 19, 23, false)];
      final order = g.drawingOrder();
      int at(bool Function(Object o) f) => order.indexWhere(f);
      final house = at((o) => o is Placement), edge = at((o) => o == const math.Point(24, 24));
      expect(at((o) => o == behind), lessThan(house));
      expect(at((o) => o == front), greaterThan(house));
      expect(at((o) => o is FoundItem), greaterThan(house));
      expect(edge, greaterThanOrEqualTo(0));
      expect(at((o) => o == hidden), lessThan(edge), reason: 'the terrace covers whoever stands behind it');
      expect(at((o) => o == up), greaterThan(edge), reason: 'whoever stands on it is seen');
      expect(order.toSet(), hasLength(order.length));
    });
  });

  group('what is under the finger', () {
    test('there and back again, on the lawn, on terraces and on every edge', () {
      final grid = gridWith(ground: terrace(20, 20, 24, 23));
      for (var y = 14; y < 32; y++) {
        for (var x = 14; x < 32; x++) {
          if (grid.stairs.contains(IslandGrid.cellIndex(x, y))) continue; // a slope: checked below
          final c = worldToGround(grid, groundToWorld(grid, x + 0.5, y + 0.5));
          final hiddenBehind = grid.ground.heightAt(x, y) == 0 && (grid.ground.heightAt(x + 1, y + 1) == 1 || grid.ground.heightAt(x + 1, y) == 1 || grid.ground.heightAt(x, y + 1) == 1);
          if (hiddenBehind) continue; // the terrace is what is seen there
          expect((c.$1.floor(), c.$2.floor()), (x, y));
        }
      }
    });

    test('the front face of a terrace belongs to the terrace', () {
      final grid = gridWith(ground: terrace(20, 20, 24, 23));
      final edge = gridToWorld(24.5, 24) - const Offset(0, kRise * 0.5); // half way up the face
      final c = worldToGround(grid, edge);
      expect(grid.ground.heightAt(c.$1.floor(), c.$2.floor()), 1);
    });

    test('screen to cell at every zoom', () {
      final g = gameWith(ground: terrace(20, 20, 24, 23));
      for (final z in [0.5, 1.0, 1.7]) {
        g
          ..zoom = z
          ..cam = gridToWorld(22, 22);
        expect(g.cellAt(g.worldToScreen(groundToWorld(g.grid, 22.5, 21.5))), const math.Point(22, 21));
        expect(g.cellAt(g.worldToScreen(groundToWorld(g.grid, 26.5, 27.5))), const math.Point(26, 27));
      }
    });

    test('friends on a terrace and houses on it are hit where they are drawn', () {
      final g = gameWith(ground: terrace(20, 20, 26, 26), placements: [Placement(id: 1, defId: 'cream_cloud_house', x: 21, y: 21)]);
      for (final a in g.actors) {
        a.x = a.y = 14.5;
      }
      final a = g.actor('fiona')!;
      (a..x = 25.5).y = 25.5;
      expect(g.feetOf(a), gridToWorld(25.5, 25.5) - const Offset(0, kRise));
      expect(g.creatureAt(g.worldToScreen(g.feetOf(a) - const Offset(0, 20))), a);
      expect(g.placementAt(g.worldToScreen(groundToWorld(g.grid, 22, 22) - const Offset(0, 16))), 1);
    });
  });

  group('ground brush', () {
    test('a stroke fills every cell on its way, can be taken back once, and keeps houses dry', () {
      final g = gameWith(placements: [Placement(id: 1, defId: 'cream_cloud_house', x: 20, y: 20)])
        ..cam = gridToWorld(22, 22)
        ..buildMode = true
        ..brush = const GroundBrush(terrain: Terrain.water);
      Offset at(int x, int y) => g.worldToScreen(groundToWorld(g.grid, x + 0.5, y + 0.5));
      g
        ..beginStroke()
        ..strokeTo(at(14, 21))
        ..strokeTo(at(26, 21));
      final done = g.endStroke();
      expect(g.grid.ground.terrainAt(17, 21), Terrain.water);
      expect(g.grid.ground.terrainAt(25, 21), Terrain.water);
      expect(g.grid.ground.terrainAt(20, 21), Terrain.grass, reason: 'a house stands there');
      expect(g.strokeProblem, isNot(GroundProblem.none));
      expect(done, hasLength(greaterThan(8)));
      for (final a in g.actors) {
        expect(g.grid.standable(a.cell.x, a.cell.y, floating: a.floats), isTrue, reason: '${a.id} must not be left in the water');
      }
      expect(g.canUndo, isTrue);
      expect(g.undoStroke().keys.toSet(), done.keys.toSet());
      expect(g.grid.ground.cells, isEmpty);
      expect(g.canUndo, isFalse);
      expect(g.undoStroke(), isEmpty);
    });

    test('raising ground on a slope follows the finger, not the cells that have just gone up', () {
      final g = gameWith()
        ..cam = gridToWorld(22, 22)
        ..brush = const GroundBrush(height: 1);
      g
        ..beginStroke()
        ..strokeTo(g.worldToScreen(gridToWorld(22.5, 22.5)));
      expect(g.endStroke().keys, [IslandGrid.cellIndex(22, 22)]);
      expect(g.grid.ground.heightAt(22, 22), 1);
    });
  });

  group('ten friends', () {
    test('ten minutes: everybody goes out, on allowed ground, without a parade', () {
      // by day: at night and at dawn the floating friends sleep in the cloud homes
      final g = town()..forcedPhase = DayPhase.day;
      for (final (i, a) in g.actors.indexed) {
        final c = g.grid.nearestFree(15 + i * 2, 25)!;
        (a..x = c.x + 0.5).y = c.y + 0.5;
      }
      final went = {for (final a in g.actors) a.id: <math.Point<int>>{}};
      final stops = <Stop>{};
      var most = 0;
      for (var i = 0; i < 60 * 10 * 20; i++) {
        final before = {for (final a in g.actors) a.id: (a.x, a.y, a.mode)};
        g.update(1 / 20);
        for (final a in g.actors) {
          final (x, y, m) = before[a.id]!;
          final moved = (a.x - x).abs() + (a.y - y).abs();
          if (moved > 0 && m != CreatureMode.walk && a.mode != CreatureMode.walk) fail('${a.id} glided while ${m.name}');
          expect(moved, lessThan(0.4), reason: 'nobody jumps');
          if (!a.floats) expect(g.grid.ground.isOpenWater(a.cell.x, a.cell.y), isFalse, reason: '${a.id} in the water');
          expect(g.grid.occupantAt(a.cell.x, a.cell.y), isNull, reason: '${a.id} inside a house');
          went[a.id]!.add(a.cell);
          if (a.stop != null) stops.add(a.stop!);
        }
        most = math.max(most, g.actors.where((a) => a.mode == CreatureMode.walk).length);
      }
      for (final e in went.entries) {
        expect(e.value.length, greaterThan(8), reason: '${e.key} stayed at home');
      }
      expect(stops, containsAll(Stop.values.where((s) => s != Stop.shelter)));
      expect(most, inInclusiveRange(2, kMostWalking));
      expect(went.values.where((w) => w.any((c) => g.grid.ground.heightAt(c.x, c.y) == 1)).length, greaterThan(2), reason: 'the terrace is visited by its steps');
      expect(went['nimo']!.union(went['milulu']!).any((c) => g.grid.ground.isOpenWater(c.x, c.y)), isTrue, reason: 'floating friends cross the water');
    });

    test('never two bubbles, never the same words twice in a row, and time to breathe', () {
      final lore = Lore.parse(File('assets/data/friends_lore_v2.json').readAsStringSync());
      final g = town(own: (id, group, [key]) => lore.linesOf(id, group, key));
      final said = <(double, String, String)>[];
      (String, String)? last;
      double quiet = 0;
      final pauses = <double>[];
      for (var i = 0; i < 60 * 15 * 20; i++) {
        if (i % 1700 == 900) g.pet(g.actors[(i ~/ 1700) % 10]); // now and then a touch
        g.update(1 / 20);
        final talking = g.actors.where((a) => a.bubble != null).toList();
        expect(talking.length, lessThanOrEqualTo(1), reason: 'at ${i / 20} s');
        final now = talking.isEmpty ? null : (talking.single.id, talking.single.bubble!);
        if (now == null) {
          quiet += 1 / 20;
        } else if (now != last) {
          if (last == null) pauses.add(quiet);
          said.add((i / 20, now.$1, now.$2));
          quiet = 0;
        }
        last = now;
      }
      expect(said.length, greaterThan(40));
      for (var i = 1; i < said.length; i++) {
        expect(said[i].$3, isNot(said[i - 1].$3), reason: '${said[i]}');
      }
      final mine = <String, String>{};
      for (final s in said) {
        expect(s.$3, isNot(mine[s.$2]), reason: '${s.$2} says the same again at ${s.$1} s');
        mine[s.$2] = s.$3;
      }
      expect(pauses.where((p) => p > 4).length / pauses.length, greaterThan(0.7), reason: 'most bubbles come after a pause');
      expect({for (final s in said) s.$3}.length, greaterThan(25), reason: 'many different things to say');
    });

    test('touching a friend twenty times: it never repeats itself', () async {
      final g = town();
      final a = g.actor('fiona')!;
      String? before;
      for (var i = 0; i < 20; i++) {
        await g.pet(a);
        expect(a.bubble, isNotNull);
        expect(a.bubble, isNot(before));
        before = a.bubble;
        g.update(0.3);
      }
    });

    test('a touch stops the walk; the friend turns round, hops and shows a sign', () async {
      final touched = <(String, String)>[];
      final g = gameWith(touched: (a, b) => touched.add((a, b)));
      final a = g.actor('vera')!;
      (a..x = 20.5).y = 20.5;
      expect(g.walkTo(a, 28, 26), isTrue);
      for (var i = 0; i < 20; i++) {
        g.update(1 / 20);
      }
      expect(a.mode, CreatureMode.walk);
      final x = a.x, y = a.y;
      await g.pet(a);
      expect(a.mode, CreatureMode.interact);
      expect(a.path, isEmpty);
      expect(a.dir, 'fl', reason: 'towards the player');
      expect(a.hop, greaterThan(0));
      expect(a.sign, isNotNull);
      g.update(0.5);
      expect((a.x, a.y), (x, y));
      expect(touched, [('vera', 'pet')]);
      for (var i = 0; i < 40; i++) {
        g.update(1 / 20);
      }
      expect(a.mode, isNot(CreatureMode.interact), reason: 'then life goes on');
    });

    test('the time of day decides where they go', () {
      final grid = gridWith(placements: [
        Placement(id: 1, defId: catalog.defs.firstWhere((d) => ThemeSeries.of(d.series) == ThemeSeries.stargazing && d.w <= 3).id, x: 14, y: 14),
        Placement(id: 2, defId: catalog.defs.firstWhere((d) => ThemeSeries.of(d.series) == ThemeSeries.autumn && d.w <= 3).id, x: 28, y: 28),
      ]);
      int visits(String id, DayPhase p, int placement) {
        final rng = math.Random(3);
        return [for (var i = 0; i < 300; i++) nextStroll(id: id, from: const math.Point(22, 22), phase: p, grid: grid, rng: rng)].where((s) => s?.placement == placement).length;
      }

      expect(visits('noah', DayPhase.night, 1), greaterThan(visits('noah', DayPhase.night, 2) * 2), reason: 'stars at night');
      expect(visits('noah', DayPhase.day, 2), greaterThan(visits('noah', DayPhase.day, 1)), reason: 'books by day');
      expect(friendHabits.keys.toSet(), {for (final c in creatures) c.id});
      expect(friendHabits['nimo']!.floats, isTrue);
    });
  });
}
