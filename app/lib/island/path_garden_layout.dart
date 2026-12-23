/// Where the pieces of a garden path go: stones, moss and little flowers along a
/// soft centre line, with no border (docs/plan_art_unification_dreamy.md, 5).
///
/// Layout only, no drawing and no Flutter. Everything is a function of the cell,
/// its neighbours and a fixed seed, so an island looks the same every time and
/// nothing has to be saved. Coordinates are continuous grid coordinates, the
/// ones `gridToWorld` takes.
///
/// Each cell is laid out on its own, because the ground is painted per zone and
/// per terrace cell. Neighbours agree on where the line crosses their shared
/// edge and how wide it is there, so the pieces of two cells run on as one path.
library;

import 'dart:math' as math;

import '../core/ground.dart';

const kPathGardenSeed = 20261223;

/// Upper limit of pieces per cell, whatever the style and shape.
const kMaxPathPartsPerCell = 30;

/// How far the width breathes around the style's half width.
const kPathWidthSwing = 0.12;

enum PathPartKind {
  /// Post of a walkway over water.
  post(0.05, 0, 4),
  moss(0.09, 1, 8),
  plank(0.11, 2, 6),
  big(0.125, 2, 6),
  medium(0.085, 2, 10),
  small(0.05, 2, 8),

  /// The extra large round stone where ways meet.
  hub(0.17, 2, 2),

  /// Snow, a leaf or a petal lying on a stone.
  topping(0.045, 3, 6),
  tuft(0.045, 4, 4),
  flower(0.045, 4, 6);

  /// Nominal radius in cells at scale 1.
  final double radius;

  /// Painted from the lowest layer up.
  final int layer;

  /// How many different pictures of this piece are to be rendered.
  final int variants;
  const PathPartKind(this.radius, this.layer, this.variants);
}

/// Which family of pictures a style takes its stones from.
enum PathStoneLook { pebble, pillow, plank, candy }

enum PathTopping { none, snow, leaf, petal }

class PathGardenStyle {
  final PathStoneLook look;

  /// Half width of the way in cells, before it breathes.
  final double halfWidth;

  /// Size of the stones, 1 = as [PathPartKind.radius] says.
  final double stone;

  /// Pieces on one cell of straight way.
  final int big, medium, small, moss, flowers, toppings, tufts;
  final PathTopping topping;
  const PathGardenStyle({
    this.look = PathStoneLook.pebble,
    this.halfWidth = 0.29,
    this.stone = 1,
    this.big = 3,
    this.medium = 6,
    this.small = 6,
    this.moss = 4,
    this.flowers = 3,
    this.toppings = 0,
    this.tufts = 0,
    this.topping = PathTopping.none,
  });
}

/// One row for each of the ten styles.
const kPathGardenStyles = <PathStyle, PathGardenStyle>{
  PathStyle.stone: PathGardenStyle(),
  PathStyle.cobble: PathGardenStyle(stone: 0.82, big: 4, medium: 7, moss: 3, flowers: 5),
  PathStyle.boardwalk: PathGardenStyle(look: PathStoneLook.plank, halfWidth: 0.27, big: 6, medium: 0, small: 0, moss: 2, flowers: 2, tufts: 4),
  PathStyle.cloudBrick: PathGardenStyle(look: PathStoneLook.pillow, stone: 1.1, big: 3, medium: 5, small: 4, moss: 2, flowers: 2),
  PathStyle.stardust: PathGardenStyle(look: PathStoneLook.candy, halfWidth: 0.26, stone: 0.9, big: 3, medium: 6, small: 7, moss: 1, flowers: 1),
  PathStyle.moss: PathGardenStyle(halfWidth: 0.30, stone: 0.92, big: 3, medium: 5, small: 5, moss: 8, flowers: 3),
  PathStyle.snowPine: PathGardenStyle(moss: 1, flowers: 0, toppings: 5, topping: PathTopping.snow),
  PathStyle.maple: PathGardenStyle(moss: 2, flowers: 1, toppings: 5, topping: PathTopping.leaf),
  PathStyle.sakura: PathGardenStyle(moss: 2, flowers: 2, toppings: 5, topping: PathTopping.petal),
  PathStyle.glass: PathGardenStyle(look: PathStoneLook.candy, halfWidth: 0.26, big: 3, medium: 6, small: 5, moss: 0, flowers: 0),
};

class PathPart {
  final PathPartKind kind;

  /// Which picture of this [kind], 0 until [PathPartKind.variants].
  final int variant;

  /// Centre on the ground, in grid coordinates.
  final double u, v;
  final double scale;

  /// Direction of the way here, radians in grid space; planks lie across it.
  final double heading;

  /// 0 lies on the grass, 0.5 is half buried in it.
  final double sink;
  const PathPart(this.kind, this.variant, this.u, this.v, this.scale, {this.heading = 0, this.sink = 0});

  double get radius => kind.radius * scale;
  double get depth => u + v;

  @override
  bool operator ==(Object other) =>
      other is PathPart &&
      other.kind == kind &&
      other.variant == variant &&
      other.u == u &&
      other.v == v &&
      other.scale == scale &&
      other.heading == heading &&
      other.sink == sink;
  @override
  int get hashCode => Object.hash(kind, variant, u, v, scale, heading, sink);
  @override
  String toString() => '${kind.name}#$variant(${u.toStringAsFixed(3)}, ${v.toStringAsFixed(3)} x${scale.toStringAsFixed(2)})';
}

/// One stretch of the centre line inside a cell, a cubic curve in grid space.
class PathLine {
  final (double, double) a, b, c, d;

  /// Width noise (-1 to 1) at both ends and the extra in the middle.
  final double _wa, _wd, _wm;

  /// The end where the way fades out into the grass.
  final bool fadeStart, fadeEnd;
  const PathLine._(this.a, this.b, this.c, this.d, this._wa, this._wd, this._wm, this._halfWidth, {this.fadeStart = false, this.fadeEnd = false});
  final double _halfWidth;

  (double, double) at(double t) {
    final s = 1 - t;
    final p = s * s * s, q = 3 * s * s * t, r = 3 * s * t * t, w = t * t * t;
    return (p * a.$1 + q * b.$1 + r * c.$1 + w * d.$1, p * a.$2 + q * b.$2 + r * c.$2 + w * d.$2);
  }

  double headingAt(double t) {
    final p = at(math.max(0, t - 0.02)), q = at(math.min(1, t + 0.02));
    return math.atan2(q.$2 - p.$2, q.$1 - p.$1);
  }

  double halfWidthAt(double t) {
    final ease = t * t * (3 - 2 * t), bump = math.sin(math.pi * t);
    final n = (_wa + (_wd - _wa) * ease + _wm * bump * bump).clamp(-1.0, 1.0);
    return _halfWidth * (1 + kPathWidthSwing * n);
  }

  /// 1 on the open way, down to 0.5 at a dead end.
  double fadeAt(double t) {
    var f = 1.0;
    if (fadeEnd) f = math.min(f, 1 - 0.5 * ((t - 0.4) / 0.6).clamp(0.0, 1.0));
    if (fadeStart) f = math.min(f, 1 - 0.5 * ((0.6 - t) / 0.6).clamp(0.0, 1.0));
    return f;
  }

  /// A good enough length for spacing pieces.
  double get length {
    var sum = 0.0, p = a;
    for (var i = 1; i <= 8; i++) {
      final q = at(i / 8);
      sum += math.sqrt(math.pow(q.$1 - p.$1, 2) + math.pow(q.$2 - p.$2, 2));
      p = q;
    }
    return sum;
  }
}

/// A small generator that gives the same numbers on the phone and on the web,
/// where integers are only exact up to 53 bits.
class _Rng {
  int _s;
  _Rng(int seed, int x, int y, int stream) : _s = _mix(_mix(_mix(_mix(seed) ^ x) ^ y) ^ stream);

  static int _mul(int a, int b) => ((a & 0xFFFF) * b + ((((a >>> 16) * b) & 0xFFFF) << 16)) & 0xFFFFFFFF;

  static int _mix(int h) {
    h = (h + 0x9E3779B9) & 0xFFFFFFFF;
    h = _mul(h ^ (h >>> 16), 0x85EBCA6B);
    h = _mul(h ^ (h >>> 13), 0xC2B2AE35);
    return (h ^ (h >>> 16)) & 0xFFFFFFFF;
  }

  /// 0 until 1.
  double next() {
    _s = _mix(_s);
    return _s / 0x100000000;
  }

  double between(double lo, double hi) => lo + (hi - lo) * next();
  int pick(int n) => (next() * n).floor();
}

/// Where the line crosses the edge of cell (x, y) on side [s], and its width
/// noise there. Both neighbours ask for the same edge and get the same answer.
(double, double, double) _gate(int seed, int x, int y, int s) {
  final axis = s % 2;
  final ex = s == 2 ? x - 1 : x, ey = s == 3 ? y - 1 : y;
  final r = _Rng(seed, ex, ey, 100 + axis);
  final shift = r.between(-0.045, 0.045), width = r.between(-1, 1);
  return axis == 0 ? (ex + 1.0, ey + 0.5 + shift, width) : (ex + 0.5 + shift, ey + 1.0, width);
}

/// The centre line through one path cell; empty when there is no path.
List<PathLine> pathGardenLines(IslandGround g, int x, int y, {int seed = kPathGardenSeed}) {
  final style = kPathGardenStyles[g.pathAt(x, y)];
  if (style == null) return const [];
  final half = style.halfWidth, mask = g.pathMask(x, y);
  final sides = [for (var s = 0; s < 4; s++) if (mask >> s & 1 == 1) s];
  final r = _Rng(seed, x, y, 1);
  final centre = (x + 0.5 + r.between(-0.03, 0.03), y + 0.5 + r.between(-0.03, 0.03));
  double swell() => r.between(-0.8, 0.8);
  // the control point straight inwards from an edge: lines of two cells meet without a kink
  (double, double) inward((double, double, double) p, int s, double by) => (p.$1 - kSides[s].$1 * by, p.$2 - kSides[s].$2 * by);

  PathLine through(int s, int t) {
    final p = _gate(seed, x, y, s), q = _gate(seed, x, y, t);
    return PathLine._((p.$1, p.$2), inward(p, s, 0.28), inward(q, t, 0.28), (q.$1, q.$2), p.$3, q.$3, swell(), half);
  }

  PathLine arm(int s, (double, double) to, {required bool fade}) {
    final p = _gate(seed, x, y, s), from = (p.$1, p.$2), bend = inward(p, s, 0.22);
    return PathLine._(from, bend, ((bend.$1 + to.$1) / 2, (bend.$2 + to.$2) / 2), to, p.$3, swell(), swell(), half, fadeEnd: fade);
  }

  switch (sides.length) {
    case 0:
      final a = (centre.$1 - 0.14, centre.$2), d = (centre.$1 + 0.14, centre.$2);
      return [PathLine._(a, (centre.$1 - 0.05, centre.$2 - 0.03), (centre.$1 + 0.05, centre.$2 + 0.03), d, swell(), swell(), swell(), half, fadeStart: true, fadeEnd: true)];
    case 1:
      // a dead end reaches a little past the middle and dies away there
      final s = sides.first;
      return [arm(s, (centre.$1 - kSides[s].$1 * 0.1, centre.$2 - kSides[s].$2 * 0.1), fade: true)];
    case 2:
      return [through(sides[0], sides[1])];
    case 3:
      final third = sides.firstWhere((s) => !sides.contains(oppositeSide(s)));
      final pair = sides.where((s) => s != third).toList();
      final main = through(pair[0], pair[1]);
      return [main, arm(third, main.at(0.5), fade: false)];
    default:
      return [through(0, 2), through(1, 3)];
  }
}

/// The pieces of one path cell, in the order they are to be painted.
///
/// With [far] (the zoomed out island) only the large pieces come back: big
/// stones, planks and the junction stone, exactly where they are up close.
List<PathPart> pathGardenCell(IslandGround g, int x, int y, {int seed = kPathGardenSeed, bool far = false}) {
  final path = g.pathAt(x, y);
  if (path == null) return const [];
  final style = kPathGardenStyles[path]!;
  final lines = pathGardenLines(g, x, y, seed: seed);
  final wet = g.isWater(x, y);
  final lengths = [for (final l in lines) l.length];
  final total = lengths.fold(0.0, (a, b) => a + b);
  final parts = <PathPart>[], stones = <PathPart>[];

  // a junction has more line, but not twice the pieces
  int count(int perCell) => perCell == 0 ? 0 : math.max(1, (perCell * math.min(1.5, math.max(0.7, total))).round());

  /// A line, weighted by length, and a place on it.
  (PathLine, double) somewhere(_Rng r, double along) {
    var left = along * total;
    for (var i = 0; i < lines.length; i++) {
      if (left <= lengths[i] || i == lines.length - 1) return (lines[i], (left / lengths[i]).clamp(0.0, 1.0));
      left -= lengths[i];
    }
    return (lines.last, r.next());
  }

  /// Beside the line: [off] is measured in half widths.
  (double, double) beside(PathLine l, double t, double off) {
    final p = l.at(t), h = l.headingAt(t), w = l.halfWidthAt(t) * off;
    return (p.$1 - math.sin(h) * w, p.$2 + math.cos(h) * w);
  }

  bool free(double u, double v, double radius) =>
      stones.every((s) => math.pow(s.u - u, 2) + math.pow(s.v - v, 2) >= math.pow((s.radius + radius) * 0.78, 2));

  bool inCell(double u, double v) => u > x + 0.02 && u < x + 0.98 && v > y + 0.02 && v < y + 0.98;

  void add(PathPart p) {
    if (parts.length < kMaxPathPartsPerCell) parts.add(p);
  }

  void stone(PathPart p) {
    if (parts.length >= kMaxPathPartsPerCell) return;
    parts.add(p);
    stones.add(p);
  }

  /// Stones spread along the way, [offLo] to [offHi] half widths from the line.
  /// The further out, the smaller and the deeper in the grass.
  void scatter(PathPartKind kind, int n, int stream, double offLo, double offHi) {
    final r = _Rng(seed, x, y, stream);
    for (var i = 0; i < n; i++) {
      for (var attempt = 0; attempt < 6; attempt++) {
        final (line, t) = somewhere(r, (i + r.between(0.15, 0.85)) / n);
        final off = r.between(offLo, offHi), side = (i + attempt).isEven ? 1.0 : -1.0;
        final (u, v) = beside(line, t, off * side);
        final scale = style.stone * r.between(0.88, 1.12) * (1 - 0.3 * math.min(1, off)) * line.fadeAt(t);
        if (!inCell(u, v) || !free(u, v, kind.radius * scale)) continue;
        stone(PathPart(kind, r.pick(kind.variants), u, v, scale, heading: line.headingAt(t), sink: (off - 0.45).clamp(0.0, 0.5)));
        break;
      }
    }
  }

  // the junction comes first, so that the other stones make room for it
  final junction = lines.length > 1;
  final plank = style.look == PathStoneLook.plank;
  if (junction && !plank) {
    final r = _Rng(seed, x, y, 2);
    final p = lines.first.at(0.5);
    stone(PathPart(PathPartKind.hub, r.pick(PathPartKind.hub.variants), p.$1, p.$2, r.between(0.92, 1.08) * style.stone));
  }

  if (plank) {
    final r = _Rng(seed, x, y, 3);
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      final n = math.max(2, (style.big * lengths[li]).round());
      for (var i = 0; i < n; i++) {
        final t = (i + 0.5) / n;
        final p = line.at(t);
        // where boards of two ways would pile up, the first one stays
        if (li > 0 && !stones.every((s) => math.pow(s.u - p.$1, 2) + math.pow(s.v - p.$2, 2) > 0.02)) continue;
        final h = line.headingAt(t);
        stone(PathPart(PathPartKind.plank, r.pick(PathPartKind.plank.variants), p.$1, p.$2,
            line.halfWidthAt(t) / style.halfWidth * r.between(0.9, 1.06) * line.fadeAt(t),
            heading: h + r.between(-0.07, 0.07)));
      }
    }
  } else {
    scatter(PathPartKind.big, count(style.big), 3, 0, 0.3);
  }

  if (!far) {
    scatter(PathPartKind.medium, count(style.medium), 4, 0.4, 0.8);
    scatter(PathPartKind.small, count(style.small), 5, 0.8, 1.25);

    final moss = _Rng(seed, x, y, 6);
    // nothing grows on open water
    for (var i = 0; !wet && i < count(style.moss); i++) {
      final (line, t) = somewhere(moss, (i + moss.next()) / count(style.moss));
      final off = moss.between(-1, 1);
      final (u, v) = beside(line, t, off);
      if (!inCell(u, v)) continue;
      add(PathPart(PathPartKind.moss, moss.pick(PathPartKind.moss.variants), u, v,
          moss.between(0.7, 1.2) * (1 - 0.3 * off.abs()) * line.fadeAt(t),
          sink: 0.4 * off.abs()));
    }

    final top = _Rng(seed, x, y, 7);
    final bare = stones.length;
    for (var i = 0; bare > 0 && i < count(style.toppings); i++) {
      final s = stones[top.pick(bare)];
      final u = s.u + top.between(-0.3, 0.3) * s.radius, v = s.v + top.between(-0.3, 0.3) * s.radius;
      if (!inCell(u, v)) continue;
      add(PathPart(PathPartKind.topping, top.pick(PathPartKind.topping.variants), u, v, top.between(0.75, 1.15)));
    }

    // flowers and tufts stand in clumps at the edge, mostly on one side
    void clumps(PathPartKind kind, int n, int stream, double offLo, double offHi) {
      final r = _Rng(seed, x, y, stream);
      final favoured = r.next() < 0.5 ? 1.0 : -1.0;
      var left = n;
      for (var attempt = 0; attempt < 8 && left > 0; attempt++) {
        final (line, t) = somewhere(r, r.next());
        final side = r.next() < 0.75 ? favoured : -favoured;
        final (cu, cv) = beside(line, t, r.between(offLo, offHi) * side);
        final size = math.min(left, 1 + r.pick(3));
        for (var i = 0; i < size; i++) {
          final u = cu + r.between(-0.05, 0.05), v = cv + r.between(-0.05, 0.05);
          if (!inCell(u, v)) continue;
          add(PathPart(kind, r.pick(kind.variants), u, v, r.between(0.7, 1.15) * line.fadeAt(t)));
          left--;
        }
      }
    }

    if (!wet) {
      clumps(PathPartKind.tuft, style.tufts, 8, 0.7, 1.15);
      clumps(PathPartKind.flower, count(style.flowers), 9, 1.0, 1.3);
    }
  }

  // a walkway over water stands on posts
  if (wet && plank && !far) {
    final r = _Rng(seed, x, y, 10);
    for (final line in lines) {
      for (final side in const [-1.0, 1.0]) {
        final (u, v) = beside(line, 0.5, side);
        add(PathPart(PathPartKind.post, r.pick(PathPartKind.post.variants), u, v, r.between(0.9, 1.1)));
      }
    }
  }

  parts.sort((a, b) {
    final c = a.kind.layer - b.kind.layer;
    return c != 0 ? c : a.depth.compareTo(b.depth);
  });
  return parts;
}
