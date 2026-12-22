import 'dart:ui';

import '../core/island.dart';

/// World space: cell (gx, gy) is the diamond whose centre is
///   wx = (gx - gy) * kTileW / 2,  wy = (gx + gy + 1) * kTileH / 2.
/// gx grows toward the screen's lower right, gy toward the lower left.
const kTileW = 64.0;
const kTileH = 32.0;

/// How far a terrace stands above the lawn, in world pixels.
const kRise = 20.0;

Offset gridToWorld(num u, num v) => Offset((u - v) * kTileW / 2, (u + v) * kTileH / 2);

/// Inverse of [gridToWorld] (continuous grid coordinates).
(double, double) worldToGrid(Offset w) {
  final a = w.dx / (kTileW / 2);
  final b = w.dy / (kTileH / 2);
  return ((a + b) / 2, (b - a) / 2);
}

/// Where a point of the ground really is on the picture: terraces are higher.
Offset groundToWorld(IslandGrid g, double x, double y) => gridToWorld(x, y) - Offset(0, kRise * g.heightUnder(x, y));

/// The point of the ground under a point of the picture. A terrace covers the lawn
/// behind it, so its surface is asked first; its front face belongs to it as well.
(double, double) worldToGround(IslandGrid g, Offset w) {
  final up = worldToGrid(w + const Offset(0, kRise));
  if (g.ground.heightAt(up.$1.floor(), up.$2.floor()) == 1) return up;
  final low = worldToGrid(w);
  final x = low.$1.floor(), y = low.$2.floor();
  if (g.ground.heightAt(x, y) == 1) return (x + 0.5, y + 0.5);
  return low;
}

// ---------------------------------------------------------------- who covers whom

/// Something that stands on whole cells.
class DepthBox {
  final double x0, y0, x1, y1;

  /// Ground pieces come before what stands on them.
  final int layer, id;
  final Object item;
  const DepthBox(this.item, this.id, this.x0, this.y0, this.x1, this.y1, {this.layer = 1});
  double get depth => x0 + x1 + y0 + y1;
}

/// Whether [a] has to be painted before [b]; null when it does not matter.
bool? paintedFirst(DepthBox a, DepthBox b) {
  final overlap = a.x0 < b.x1 && b.x0 < a.x1 && a.y0 < b.y1 && b.y0 < a.y1;
  if (overlap) return a.layer != b.layer ? a.layer < b.layer : null;
  final behindX = a.x1 <= b.x0, frontX = b.x1 <= a.x0;
  final behindY = a.y1 <= b.y0, frontY = b.y1 <= a.y0;
  final behind = behindX || behindY, front = frontX || frontY;
  if (behind && !front) return true;
  if (front && !behind) return false;
  return null; // side by side on the picture
}

/// Back to front, right also for large footprints next to small ones, and always
/// the same order for the same island.
List<DepthBox> depthSorted(List<DepthBox> boxes) {
  final items = boxes.toList()
    ..sort((a, b) {
      final c = a.depth.compareTo(b.depth);
      return c != 0 ? c : (a.layer != b.layer ? a.layer - b.layer : a.id - b.id);
    });
  final n = items.length;
  final before = List.generate(n, (_) => <int>[]), waits = List.filled(n, 0);
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final f = paintedFirst(items[i], items[j]);
      if (f == null) continue;
      f ? before[i].add(j) : before[j].add(i);
      waits[f ? j : i]++;
    }
  }
  final out = <DepthBox>[], done = List.filled(n, false);
  while (out.length < n) {
    // the furthest back of those that wait for nobody; n is small and this is cached
    var pick = -1;
    for (var i = 0; i < n; i++) {
      if (!done[i] && waits[i] == 0) {
        pick = i;
        break;
      }
    }
    if (pick < 0) pick = done.indexOf(false); // a circle can not happen with real footprints
    done[pick] = true;
    out.add(items[pick]);
    for (final j in before[pick]) {
      waits[j]--;
    }
  }
  return out;
}

/// Where a walker belongs in an already sorted list: after everything behind it.
int depthIndex(List<DepthBox> sorted, DepthBox who) {
  for (var i = sorted.length - 1; i >= 0; i--) {
    final f = paintedFirst(sorted[i], who);
    if (f ?? sorted[i].depth <= who.depth) return i + 1;
  }
  return 0;
}
