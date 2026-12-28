// The soft edges, the falls, the light of the hours and the ground editor.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/ground_history.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/island/ground_life.dart';
import 'package:lumi/island/ground_tone.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/terrace_water.dart';
import 'package:lumi/island/terrain_edges.dart';
import 'package:lumi/screens/ground_shelf.dart';

import 'roaming_test.dart' show gameWith, terrace;

void main() {
  test('every mix of nine cells closes into outlines that stay by their border', () {
    for (var bits = 1; bits < 512; bits++) {
      final cells = {
        for (var i = 0; i < 9; i++)
          if (bits & (1 << i) != 0) math.Point(10 + i % 3, 10 + i ~/ 3),
      };
      final loops = TerrainEdges.loops(cells);
      var edges = 0;
      for (final c in cells) {
        for (final d in const [math.Point(1, 0), math.Point(-1, 0), math.Point(0, 1), math.Point(0, -1)]) {
          if (!cells.contains(c + d)) edges++;
        }
      }
      expect(loops.fold(0, (s, l) => s + l.length), edges, reason: '$bits: every border edge once');
      for (final loop in loops) {
        for (var i = 0; i < loop.length; i++) {
          expect((loop[(i + 1) % loop.length] - loop[i]).magnitude, 1, reason: '$bits: unit steps');
        }
        for (final (i, p) in TerrainEdges.outline(loop).indexed) {
          final corner = loop[(i + 1) % loop.length];
          expect((p.handle.x - corner.x).abs(), lessThanOrEqualTo(0.25));
          expect((p.handle.y - corner.y).abs(), lessThanOrEqualTo(0.25));
        }
      }
    }
    expect(TerrainEdges.wander(12, 24), TerrainEdges.wander(12, 24), reason: 'the same corner looks the same from both zones');
  });

  test('neighbouring edges are one fall and a long wall lets water through the middle only', () {
    final g = terrace(20, 20, 20, 25);
    for (var y = 20; y <= 25; y++) {
      g.set(21, y, const GroundCell(Terrain.water, 0, null));
    }
    final run = TerraceRun.of(g).single;
    expect((run.side, run.line, run.from, run.length), (0, 20, 22, 2));
    final two = terrace(30, 30, 31, 30)
      ..set(30, 31, const GroundCell(Terrain.water, 0, null))
      ..set(31, 31, const GroundCell(Terrain.water, 0, null));
    expect(TerraceRun.of(two).single.length, 2);
    expect(TerraceRun.of(terrace(20, 20, 22, 22)), isEmpty);
  });

  test('the colour of the hour is a small step on every material and none by day', () {
    for (final tone in [GroundTone.day, GroundTone.dawn, GroundTone.dusk, GroundTone.night]) {
      for (final m in GroundMat.values) {
        final (r, g, b) = tone.of(m);
        for (final v in [r, g, b]) {
          expect(v, inInclusiveRange(0.9, 1.1));
        }
      }
    }
    for (final m in GroundMat.values) {
      expect(GroundTone.day.of(m), (1.0, 1.0, 1.0));
    }
    expect(GroundTone.lerp(GroundTone.day, GroundTone.night, 0).v, GroundTone.day.v);
  });

  test('footprints are kept to a number and melt away', () {
    final life = GroundLife();
    for (var i = 0; i < GroundLife.maxPrints + 40; i++) {
      life.step(Offset(i.toDouble(), 0), i * 0.01, 0, i, i % 2);
    }
    expect(life.prints, hasLength(GroundLife.maxPrints));
    life.prune(100);
    expect(life.prints, isEmpty);
  });

  test('thirty steps back and forth; a new step drops what had been taken back', () {
    final h = GroundHistory();
    for (var i = 0; i < 40; i++) {
      h.push({i: GroundCell.plain}, {i: const GroundCell(Terrain.flowers, 0, null)});
    }
    var n = 0;
    for (var s = h.takeUndo(); s != null; s = h.takeUndo()) {
      h.undone(s);
      n++;
    }
    expect(n, GroundHistory.depth);
    expect(h.canRedo, isTrue);
    h.push({1: GroundCell.plain}, {1: const GroundCell(Terrain.snow, 0, null)});
    expect(h.canRedo, isFalse);
  });

  group('editing', () {
    // (30, 30) lies in an open zone by the coast of a new game
    IslandGame island() {
      final g = gameWith()..buildMode = true;
      return g..cam = gridToWorld(30, 30);
    }

    Offset at(IslandGame g, int x, int y) => g.worldToScreen(gridToWorld(x + 0.5, y + 0.5));

    test('a whole zone is counted first, painted on the word, and is one step back', () {
      final g = island()..brush = const GroundBrush(terrain: Terrain.flowers);
      g.planZone(at(g, 30, 30));
      final plan = g.zonePlan!;
      expect(plan.change + plan.skip, lessThanOrEqualTo(144));
      expect(plan.change, greaterThan(0));
      expect(g.grid.ground.cells, isEmpty, reason: 'only shown so far');
      final done = g.applyZone();
      expect(done, hasLength(plan.change));
      expect(g.undoStroke().keys.toSet(), done.keys.toSet());
      expect(g.grid.ground.cells, isEmpty);
      expect(g.canUndo, isFalse);
      expect(g.redoStroke().keys.toSet(), done.keys.toSet());
      expect(g.grid.ground.terrainAt(30, 30), Terrain.flowers);
      expect(g.canRedo, isFalse);
    });

    test('a wide brush paints nine cells and a whole new island forgets the old steps', () {
      final g = island()
        ..brush = const GroundBrush(terrain: Terrain.flowers)
        ..brushSize = 3;
      g
        ..beginStroke()
        ..strokeTo(at(g, 30, 30));
      expect(g.endStroke(), hasLength(9));
      g.rebuild(const [], ground: IslandGround());
      expect(g.canUndo, isFalse);
      expect(g.canRedo, isFalse);
    });
  });

  testWidgets('the brush bar fits a narrow phone with large letters', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var applied = 0;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(360, 760), textScaler: TextScaler.linear(1.6)),
        child: Scaffold(
          body: BrushBar(
            mode: BrushMode.zone,
            canUndo: true,
            canRedo: false,
            zone: (120, 24),
            onMode: (_) {},
            onUndo: () {},
            onRedo: () {},
            onApply: () => applied++,
            onCancel: () {},
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('會改 120 格，略過 24 格'), findsOneWidget);
    for (final m in BrushMode.values) {
      expect(tester.getSize(find.byKey(Key('brush-${m.name}'))).height, greaterThanOrEqualTo(40));
    }
    expect(tester.getSize(find.byKey(const Key('brush-undo'))).height, greaterThanOrEqualTo(44));
    await tester.tap(find.byKey(const Key('zone-apply')));
    expect(applied, 1);
  });
}
