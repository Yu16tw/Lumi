import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../core/island.dart';
import 'ground_tone.dart';
import 'island_game.dart' show Lighting;
import 'iso.dart';

/// The things that make a terrace look like it stands on something: shade on the
/// ground below, layered walls, what hangs over the edge and what grows on it.
class TerraceLook {
  static int hash(int x, int y, [int k = 0]) => ((x * 73856093) ^ (y * 19349663) ^ (k * 83492791)) & 0x7fffffff;

  /// Shade on the low cell [x], [y] from walls behind it. The light comes from
  /// the upper left, so it falls further towards +x. Stairs stay clear.
  static void contactShadow(Canvas c, IslandGrid grid, int x, int y, Lighting l, {required bool rich}) {
    final g = grid.ground;
    void band(int side, double width, double alpha) {
      // the wall is on the -x (side 2) or -y (side 3) border of this cell
      Offset at(double along, double off) => side == 2 ? gridToWorld(x + off, y + along) : gridToWorld(x + along, y + off);
      final quad = Path()..addPolygon([at(0, 0), at(1, 0), at(1, width), at(0, width)], true);
      // the fade runs square to the wall as it lies on the screen
      final a = at(0.5, 0), along = at(1, 0) - at(0, 0), across = at(0.5, width) - a;
      final normal = Offset(-along.dy, along.dx) / along.distance;
      final depth = normal * (across.dx * normal.dx + across.dy * normal.dy);
      c.drawPath(quad, Paint()..shader = ui.Gradient.linear(a, a + depth, [shade(l, alpha), shade(l, 0)]));
    }

    for (final (side, longer) in const [(2, 1.3), (3, 1.0)]) {
      if (g.heightAt(x + kSides[side].$1, y + kSides[side].$2) != 1 || grid.stairAt(x, y, side)) continue;
      if (rich) {
        band(side, 0.12, 0.28);
        band(side, math.min(1, 0.45 * longer), 0.20);
      } else {
        band(side, 0.28 * longer, 0.24);
      }
    }
  }

  /// Light from above on the wall, coolness towards its foot.
  static void layers(Canvas c, Path quad, Offset top, Lighting l, {required bool wet}) {
    c.drawPath(
        quad,
        Paint()
          ..shader = ui.Gradient.linear(top, top + const Offset(0, kRise), [
            const Color(0x3DFFF4E8),
            const Color(0x00FFF4E8),
            shade(l, 0.30),
          ], const [0, 0.45, 1]));
    // rock behind and beside falling water stays damp
    if (wet) c.drawPath(quad, Paint()..color = const Color(0x3A3F7FA8));
  }

  static const _drape = <Terrain, Color>{
    Terrain.grass: Color(0xFFA9D57F), Terrain.flowers: Color(0xFFA6D482), Terrain.moss: Color(0xFF76A868), Terrain.water: Color(0xFFA9D57F),
    Terrain.snow: Color(0xFFF8FAFF), Terrain.cloud: Color(0xFFFFFFFF), Terrain.plaza: Color(0xFFE6C594),
  };

  /// What hangs over the edge of the high cell [x], [y] on the face [side]:
  /// leaves, a lip of snow, puffs of cloud or a stone ledge. Drawn after the top.
  static void drape(Canvas c, IslandGrid grid, int x, int y, int side, ColorFilter f, {Terrain? as}) {
    final g = grid.ground, t = as ?? g.terrainAt(x, y);
    Offset at(double u) => (side == 0 ? gridToWorld(x + 1.0, y + u) : gridToWorld(x + u, y + 1.0)) - const Offset(0, kRise);
    // steps come up here: nothing hangs in the way
    if (grid.stairAt(x + kSides[side].$1, y + kSides[side].$2, oppositeSide(side))) return;
    final paint = Paint()
      ..colorFilter = f
      ..color = _drape[t]!;
    if (t == Terrain.plaza) {
      c.drawPath(Path()..addPolygon([at(-0.01), at(1.01), at(1.01) + const Offset(0, 3.5), at(-0.01) + const Offset(0, 3.5)], true), paint);
      return;
    }
    final soft = t == Terrain.snow || t == Terrain.cloud;
    const n = 5;
    final p = Path()..moveTo(at(0).dx, at(0).dy - 0.5);
    for (var i = 0; i < n; i++) {
      final h = hash(x, y, side * 31 + i);
      final deep = soft ? 3.5 + h % 4 : 2.5 + h % 6;
      final from = at(i / n), to = at((i + 1) / n), mid = Offset((from.dx + to.dx) / 2, (from.dy + to.dy) / 2 + deep * 2);
      if (i == 0) p.lineTo(from.dx, from.dy + 1.5);
      p.quadraticBezierTo(mid.dx, mid.dy, to.dx, to.dy + 1.5);
    }
    p
      ..lineTo(at(1).dx, at(1).dy - 0.5)
      ..close();
    c.drawPath(p, paint);
  }

  /// A trailing vine on about every third wall, never by steps or water.
  static void vine(Canvas c, IslandGrid grid, int x, int y, int side, ColorFilter f) {
    final g = grid.ground, h = hash(x, y, side + 7);
    final nx = x + kSides[side].$1, ny = y + kSides[side].$2;
    if (h % 3 != 0 || g.isWater(nx, ny) || grid.stairAt(nx, ny, oppositeSide(side))) return;
    if (g.terrainAt(x, y) == Terrain.snow || g.terrainAt(x, y) == Terrain.cloud) return;
    final u = 0.2 + (h % 60) / 100;
    final top = (side == 0 ? gridToWorld(x + 1.0, y + u) : gridToWorld(x + u, y + 1.0)) - const Offset(0, kRise - 2);
    final len = 10.0 + h % 8, sway = (h % 7) - 3.0;
    c.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(top.dx + sway, top.dy + len * 0.5, top.dx + sway * 0.3, top.dy + len),
        Paint()
          ..colorFilter = f
          ..color = const Color(0xFF7FA96B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1);
    final leaf = Paint()
      ..colorFilter = f
      ..color = const Color(0xFF93C07A);
    for (var i = 1; i <= 3; i++) {
      final k = i / 3.4, at = Offset(top.dx + sway * (2 * k * (1 - k)) + sway * 0.3 * k * k, top.dy + len * k);
      c.drawOval(Rect.fromCenter(center: at + Offset(i.isEven ? 2 : -2, 0), width: 4, height: 2.6), leaf);
    }
  }
}
