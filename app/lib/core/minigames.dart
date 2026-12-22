/// The rules of the two one-minute games. Pure Dart: the screens only draw what
/// is here and pass on touches. Missing something is never counted or shown.
library;

import 'dart:math' as math;

const kRoundSeconds = 50.0;

// ---------------------------------------------------------------- shooting stars

class Constellation {
  final String name;

  /// Points in a unit square, joined by [lines] once both ends are lit.
  final List<(double, double)> points;
  final List<(int, int)> lines;
  const Constellation(this.name, this.points, this.lines);
}

const constellations = <Constellation>[
  Constellation('午睡的雲', [(0.10, 0.62), (0.28, 0.34), (0.52, 0.22), (0.76, 0.36), (0.92, 0.64), (0.50, 0.74)], [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0)]),
  Constellation('貓耳朵', [(0.14, 0.80), (0.22, 0.20), (0.44, 0.46), (0.60, 0.46), (0.80, 0.20), (0.88, 0.80)], [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5)]),
  Constellation('月光茶杯', [(0.16, 0.28), (0.26, 0.76), (0.62, 0.76), (0.72, 0.28), (0.92, 0.40), (0.86, 0.60)], [(0, 1), (1, 2), (2, 3), (3, 0), (3, 4), (4, 5), (5, 2)]),
  Constellation('小提燈', [(0.50, 0.08), (0.30, 0.30), (0.24, 0.66), (0.50, 0.90), (0.76, 0.66), (0.70, 0.30)], [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0)]),
  Constellation('長長的羽毛', [(0.10, 0.88), (0.30, 0.64), (0.46, 0.44), (0.62, 0.28), (0.88, 0.10), (0.70, 0.56)], [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 1)]),
];

class FallingStar {
  double x, y, age = 0;
  final double vx, vy, life;
  final int tint;
  FallingStar(this.x, this.y, this.vx, this.vy, this.life, this.tint);

  /// Fades in and out, so nothing ever pops up or vanishes suddenly.
  double get glow => math.min(age / 0.35, (life - age) / 0.7).clamp(0.0, 1.0);
}

/// Width is 1, height is [height]; the upper part belongs to the constellation.
class StargazeRound {
  StargazeRound(this.rng, {this.seconds = kRoundSeconds, this.height = 1.7}) : _shape = rng.nextInt(constellations.length);
  final math.Random rng;
  final double seconds, height;

  /// Finger-sized: about 40 dp on a small phone.
  static const reach = 0.13;
  static const kAtOnce = 5;

  double time = 0;
  int caught = 0, finished = 0, lit = 0;
  final List<FallingStar> stars = [];
  int _shape;
  double _next = 0.6, afterglow = 0;

  Constellation get shape => constellations[_shape];
  bool get over => time >= seconds;
  double get left => math.max(0, seconds - time);

  void update(double dt) {
    if (over) return;
    time += dt;
    for (final s in stars) {
      s
        ..age += dt
        ..x += s.vx * dt
        ..y += s.vy * dt;
    }
    stars.removeWhere((s) => s.age >= s.life);
    if (afterglow > 0) {
      afterglow -= dt;
      if (afterglow <= 0) {
        lit = 0;
        _shape = (_shape + 1 + rng.nextInt(constellations.length - 1)) % constellations.length;
      }
    }
    _next -= dt;
    if (_next <= 0) {
      // a slow, even pulse, with a pair now and then
      _next += 0.95;
      final n = rng.nextDouble() < 0.18 ? 2 : 1;
      for (var i = 0; i < n && stars.length < kAtOnce; i++) {
        final right = rng.nextBool(), life = 3.2 + rng.nextDouble();
        final x = right ? 0.08 + rng.nextDouble() * 0.45 : 0.47 + rng.nextDouble() * 0.45;
        final y = height * (0.36 + rng.nextDouble() * 0.16);
        stars.add(FallingStar(x, y, (right ? 1 : -1) * (0.05 + rng.nextDouble() * 0.06), height * (0.085 + rng.nextDouble() * 0.03), life, rng.nextInt(4)));
      }
    }
  }

  /// Catches the nearest star under the finger. Returns it, or null.
  FallingStar? tap(double x, double y) {
    if (over) return null;
    FallingStar? best;
    var d = reach;
    for (final s in stars) {
      final q = math.sqrt(math.pow(s.x - x, 2) + math.pow(s.y - y, 2));
      if (q < d) {
        d = q;
        best = s;
      }
    }
    if (best == null) return null;
    stars.remove(best);
    caught++;
    if (afterglow <= 0) {
      lit++;
      if (lit >= shape.points.length) {
        finished++;
        afterglow = 2.2;
      }
    }
    return best;
  }
}

// ---------------------------------------------------------------- greenhouse

enum Growth { seed, sprout, bud, bloom }

class Flower {
  Growth stage = Growth.seed;

  /// 0..1 on the way to the next stage.
  double water = 0;

  /// Short pause after growing or harvesting.
  double rest = 0;
  bool moon;
  int tint;
  Flower(this.tint, this.moon);
}

/// Three by three flower pots. A flower waits as long as it likes: it never
/// dries out and never wilts.
class GreenhouseRound {
  GreenhouseRound(this.rng, {this.seconds = kRoundSeconds}) {
    for (var i = 0; i < size * size; i++) {
      final f = Flower(rng.nextInt(5), _moon());
      f.stage = Growth.values[rng.nextInt(3)];
      f.water = rng.nextDouble() * 0.5;
      flowers.add(f);
    }
  }
  final math.Random rng;
  final double seconds;
  static const size = 3;

  /// Water per second under a resting finger, and per single tap.
  static const flow = 1.7, drop = 0.34;

  double time = 0;
  int harvested = 0, moons = 0;
  final List<Flower> flowers = [];

  bool get over => time >= seconds;
  double get left => math.max(0, seconds - time);
  bool _moon() => rng.nextDouble() < 0.08;

  void update(double dt) {
    if (over) return;
    time += dt;
    for (final f in flowers) {
      if (f.rest > 0) f.rest = math.max(0, f.rest - dt);
    }
  }

  /// Waters or harvests pot [i]. Returns what happened, for sound and sparkle.
  TouchResult touch(int i, double amount) {
    if (over || i < 0 || i >= flowers.length) return TouchResult.nothing;
    final f = flowers[i];
    if (f.rest > 0) return TouchResult.nothing;
    if (f.stage == Growth.bloom) {
      harvested++;
      final moon = f.moon;
      if (moon) moons++;
      flowers[i] = Flower(rng.nextInt(5), _moon())..rest = 0.45;
      return moon ? TouchResult.moonflower : TouchResult.harvest;
    }
    f.water += amount;
    if (f.water < 1) return TouchResult.water;
    f
      ..water = 0
      ..stage = Growth.values[f.stage.index + 1]
      ..rest = 0.30;
    return f.stage == Growth.bloom ? TouchResult.bloom : TouchResult.grow;
  }
}

enum TouchResult { nothing, water, grow, bloom, harvest, moonflower }
