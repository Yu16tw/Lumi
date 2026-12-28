// The world around the island: eight falls, nothing wild on the squares, and a
// frame only pays for what it shows.

import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/land.dart';
import 'package:lumi/island/ground_paint.dart';
import 'package:lumi/island/iso.dart';
import 'package:lumi/island/loops.dart';
import 'package:lumi/island/scenery.dart';

Rect viewAt(double gx, double gy, double zoom) => Rect.fromCenter(center: gridToWorld(gx, gy), width: 412 / zoom, height: 915 / zoom);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final shore = Scenery.shore;

  test('all eight waterfalls are placed', () => expect(shore.falls, hasLength(8)));

  test('trees and stones stay on the rim, never on a square that can be built on', () {
    expect(shore.props, isNotEmpty);
    for (final p in shore.props) {
      // back from the picture to the grid
      final a = p.at.dx / gridToWorld(1, 0).dx, b = p.at.dy / gridToWorld(1, 0).dy;
      final x = (a + b) / 2, y = (b - a) / 2;
      final inSquare = x >= 0 && y >= 0 && isLand(x ~/ kZoneCells, y ~/ kZoneCells);
      expect(inSquare, isFalse, reason: '${p.name} at $x, $y');
    }
  });

  test('close up in the middle no waterfall is drawn; the whole island shows them all', () {
    final near = viewAt(36, 36, 1.0);
    expect(shore.falls.where((f) => f.box.overlaps(near)), isEmpty);
    final far = viewAt(36, 36, 0.10);
    expect(shore.falls.where((f) => f.box.overlaps(far)), hasLength(8));
  });

  test('the pieces of the rim cover it all without overlapping', () {
    for (final (i, a) in shore.tiles.indexed) {
      for (final b in shore.tiles.skip(i + 1)) {
        expect(a.overlaps(b), isFalse);
      }
    }
    final all = shore.tiles.reduce((a, b) => a.expandToInclude(b));
    expect(all.contains(shore.bounds.topLeft), isTrue);
    expect(all.contains(shore.bounds.bottomRight), isTrue);
  });

  test('only the pieces in view are recorded', () {
    int pieces(Rect view) {
      final s = Scenery((_) async => null, GroundPainter((_) async => null));
      final r = ui.PictureRecorder();
      s.behind(Canvas(r), view, view.center, const SceneLight(1, 1, 1, 0, ColorFilter.mode(Color(0x00000000), BlendMode.dst), 0), 0,
          rich: true, calm: true, shaders: ShaderPool());
      r.endRecording().dispose();
      final n = s.rimPieces;
      s.dispose();
      return n;
    }

    final near = pieces(viewAt(36, 36, 1.0)), far = pieces(viewAt(36, 36, 0.10));
    expect(near, lessThanOrEqualTo(4));
    expect(far, shore.tiles.length);
  });
}
