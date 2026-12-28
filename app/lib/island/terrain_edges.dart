import 'dart:math' as math;
import 'dart:ui';

import 'iso.dart';

/// Soft, organic outlines around a set of grid cells.
///
/// The outline passes through the middle of every border edge and uses the grid
/// corners as curve handles, so right angles turn round and straight borders
/// wave a little. Corners move by a small amount that depends only on their
/// coordinates: the same place always looks the same, and two zones that draw
/// the same border meet exactly. The line stays within a quarter cell of the grid.
class TerrainEdges {
  /// How far a corner handle wanders, in cells.
  static const jitter = 0.06;

  static math.Point<double> wander(int x, int y) {
    final h = ((x * 73856093) ^ (y * 19349663)) & 0x7fffffff;
    return math.Point(((h % 101) / 50 - 1) * jitter, ((h ~/ 101 % 101) / 50 - 1) * jitter);
  }

  /// The closed borders of [cells], each as its grid corners in unit steps,
  /// with the inside on the right-hand side. Diagonal neighbours are joined.
  static List<List<math.Point<int>>> loops(Set<math.Point<int>> cells) {
    final next = <math.Point<int>, List<math.Point<int>>>{};
    void edge(int x0, int y0, int x1, int y1) => (next[math.Point(x0, y0)] ??= []).add(math.Point(x1, y1));
    for (final c in cells) {
      final x = c.x, y = c.y;
      if (!cells.contains(math.Point(x, y - 1))) edge(x, y, x + 1, y);
      if (!cells.contains(math.Point(x + 1, y))) edge(x + 1, y, x + 1, y + 1);
      if (!cells.contains(math.Point(x, y + 1))) edge(x + 1, y + 1, x, y + 1);
      if (!cells.contains(math.Point(x - 1, y))) edge(x, y + 1, x, y);
    }
    final out = <List<math.Point<int>>>[];
    while (next.isNotEmpty) {
      final start = next.keys.first;
      var from = start, to = next[start]!.removeLast();
      if (next[start]!.isEmpty) next.remove(start);
      final loop = [start];
      while (to != start) {
        loop.add(to);
        final d = to - from, choices = next[to]!;
        // where two cells touch at a corner, turn towards the other one
        var pick = choices.first;
        if (choices.length > 1) {
          final wanted = math.Point(d.y, -d.x);
          pick = choices.firstWhere((c) => c - to == wanted, orElse: () => choices.first);
        }
        choices.remove(pick);
        if (choices.isEmpty) next.remove(to);
        from = to;
        to = pick;
      }
      out.add(loop);
    }
    return out;
  }

  /// The points of one outline in grid coordinates: for every corner its handle
  /// and the on-curve point behind it. [grow] moves the line outwards (cells).
  /// With [frontStraight] the sides that face the player stay straight lines.
  static List<({math.Point<double> handle, math.Point<double> to, bool sharp})> outline(List<math.Point<int>> loop, {double grow = 0, bool frontStraight = false}) {
    final n = loop.length;
    math.Point<int> out(int i) {
      final d = loop[(i + 1) % n] - loop[i];
      return math.Point(d.y, -d.x);
    }

    bool front(math.Point<int> o) => o.x > 0 || o.y > 0;
    return [
      for (var j = 1; j <= n; j++)
        () {
          final i = j % n, a = loop[i], b = loop[(i + 1) % n];
          final before = out((i - 1 + n) % n), after = out(i);
          final straight = before == after;
          final sharp = frontStraight && (front(before) || front(after));
          final w = sharp ? const math.Point(0.0, 0.0) : wander(a.x, a.y);
          final push = straight ? math.Point(after.x * grow, after.y * grow) : math.Point((before.x + after.x) * grow, (before.y + after.y) * grow);
          return (
            handle: math.Point(a.x + w.x + push.x, a.y + w.y + push.y),
            to: math.Point((a.x + b.x) / 2 + after.x * grow, (a.y + b.y) / 2 + after.y * grow),
            sharp: sharp,
          );
        }(),
    ];
  }

  /// The outlines of [cells] as one path in world coordinates.
  static Path path(Set<math.Point<int>> cells, {double grow = 0, bool frontStraight = false}) => trace(loops(cells), grow: grow, frontStraight: frontStraight);

  static Path trace(List<List<math.Point<int>>> loops, {double grow = 0, bool frontStraight = false}) {
    final p = Path();
    for (final loop in loops) {
      final pts = outline(loop, grow: grow, frontStraight: frontStraight);
      final first = gridToWorld(pts.last.to.x, pts.last.to.y);
      p.moveTo(first.dx, first.dy);
      for (final q in pts) {
        final h = gridToWorld(q.handle.x, q.handle.y), t = gridToWorld(q.to.x, q.to.y);
        if (q.sharp) {
          p
            ..lineTo(h.dx, h.dy)
            ..lineTo(t.dx, t.dy);
        } else {
          p.quadraticBezierTo(h.dx, h.dy, t.dx, t.dy);
        }
      }
      p.close();
    }
    return p;
  }
}
