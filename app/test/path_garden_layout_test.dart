import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/ground.dart';
import 'package:lumi/core/land.dart';
import 'package:lumi/island/path_garden_layout.dart';

const _x = 30, _y = 30;

IslandGround _ground(Iterable<(int, int)> cells, {PathStyle style = PathStyle.stone, Terrain terrain = Terrain.grass}) => IslandGround({
      for (final (x, y) in cells) y * kGrid + x: GroundCell(terrain, 0, style),
    });

/// The cell in the middle with neighbours on the given sides.
IslandGround _shape(List<int> sides, {PathStyle style = PathStyle.stone, Terrain terrain = Terrain.grass}) =>
    _ground([(_x, _y), for (final s in sides) (_x + kSides[s].$1, _y + kSides[s].$2)], style: style, terrain: terrain);

const _shapes = <String, List<int>>{
  '單格': [],
  '死路': [0],
  '直線': [0, 2],
  '轉角': [0, 1],
  '丁字': [0, 1, 2],
  '十字': [0, 1, 2, 3],
};

double _dist(double au, double av, double bu, double bv) => math.sqrt((au - bu) * (au - bu) + (av - bv) * (av - bv));

/// Distance of a point from the centre line, and the half width there.
(double, double) _fromLine(List<PathLine> lines, double u, double v) {
  var best = (double.infinity, 0.0);
  for (final l in lines) {
    for (var i = 0; i <= 200; i++) {
      final p = l.at(i / 200), d = _dist(u, v, p.$1, p.$2);
      if (d < best.$1) best = (d, l.halfWidthAt(i / 200));
    }
  }
  return best;
}

bool _isStone(PathPart p) => const [PathPartKind.big, PathPartKind.medium, PathPartKind.small, PathPartKind.hub, PathPartKind.plank].contains(p.kind);

void main() {
  test('十種道路都有參數', () {
    expect(kPathGardenStyles.keys.toSet(), PathStyle.values.toSet());
  });

  test('沒有道路的格子沒有零件', () {
    final g = IslandGround();
    expect(pathGardenCell(g, _x, _y), isEmpty);
    expect(pathGardenLines(g, _x, _y), isEmpty);
  });

  group('中線', () {
    test('直線：一條，兩端在格邊中央附近', () {
      final line = pathGardenLines(_shape([0, 2]), _x, _y).single;
      for (final p in [line.at(0), line.at(1)]) {
        expect((p.$2 - (_y + 0.5)).abs(), lessThan(0.05));
      }
      expect({line.at(0).$1, line.at(1).$1}, {_x.toDouble(), _x + 1.0});
      for (var i = 0; i <= 20; i++) {
        expect((line.at(i / 20).$2 - (_y + 0.5)).abs(), lessThan(0.05));
      }
    });

    test('轉角：一條圓弧，切掉外角', () {
      final line = pathGardenLines(_shape([0, 1]), _x, _y).single;
      final mid = line.at(0.5);
      expect(mid.$1, inExclusiveRange(_x + 0.5, _x + 0.75));
      expect(mid.$2, inExclusiveRange(_y + 0.5, _y + 0.75));
    });

    test('死路停在格子中段；單格兩端淡出；丁字兩條、十字兩條', () {
      final end = pathGardenLines(_shape([0]), _x, _y).single;
      expect(end.fadeEnd, isTrue);
      expect(end.at(1).$1, inInclusiveRange(_x + 0.35, _x + 0.45));
      expect(end.fadeAt(1), lessThan(end.fadeAt(0)));
      final alone = pathGardenLines(_shape([]), _x, _y).single;
      expect(alone.fadeStart && alone.fadeEnd, isTrue);
      expect(pathGardenLines(_shape([0, 1, 2]), _x, _y), hasLength(2));
      expect(pathGardenLines(_shape([0, 1, 2, 3]), _x, _y), hasLength(2));
    });

    test('相鄰兩格在交界處位置、寬度、方向都接得上', () {
      // a winding way with every kind of neighbour
      final g = _ground([(10, 10), (11, 10), (12, 10), (12, 11), (12, 12), (13, 12), (11, 12), (12, 13), (13, 10), (13, 11)]);
      var joins = 0;
      for (var y = 9; y < 15; y++) {
        for (var x = 9; x < 15; x++) {
          final mask = g.pathMask(x, y);
          for (final s in [0, 1]) {
            if (mask >> s & 1 == 0) continue;
            (double, double, double, double) gate(int cx, int cy) {
              for (final l in pathGardenLines(g, cx, cy)) {
                for (final t in [0.0, 1.0]) {
                  final p = l.at(t);
                  final border = s == 0 ? p.$1 - (x + 1) : p.$2 - (y + 1);
                  if (border.abs() < 1e-9) return (p.$1, p.$2, l.halfWidthAt(t), l.headingAt(t) % math.pi);
                }
              }
              fail('($cx, $cy) 沒有碰到邊');
            }

            final a = gate(x, y), b = gate(x + kSides[s].$1, y + kSides[s].$2);
            expect(a.$1, closeTo(b.$1, 1e-9));
            expect(a.$2, closeTo(b.$2, 1e-9));
            expect(a.$3, closeTo(b.$3, 1e-9));
            // the two lines may run in opposite directions
            final turn = (a.$4 - b.$4).abs();
            expect(math.min(turn, math.pi - turn), lessThan(0.12));
            joins++;
          }
        }
      }
      expect(joins, greaterThan(8));
    });

    test('寬度起伏在 ±12% 之內，而且真的有起伏', () {
      var lo = 2.0, hi = 0.0;
      for (var x = 2; x < 40; x++) {
        final g = _ground([(x - 1, 5), (x, 5), (x + 1, 5)]);
        final line = pathGardenLines(g, x, 5).single;
        for (var i = 0; i <= 20; i++) {
          final f = line.halfWidthAt(i / 20) / kPathGardenStyles[PathStyle.stone]!.halfWidth;
          lo = math.min(lo, f);
          hi = math.max(hi, f);
        }
      }
      expect(lo, greaterThanOrEqualTo(1 - kPathWidthSwing - 1e-9));
      expect(hi, lessThanOrEqualTo(1 + kPathWidthSwing + 1e-9));
      expect(hi - lo, greaterThan(0.12));
    });
  });

  group('零件', () {
    for (final e in _shapes.entries) {
      test('${e.key}：十種道路都在格內、不超過上限、挨著中線', () {
        for (final style in PathStyle.values) {
          final g = _shape(e.value, style: style);
          final parts = pathGardenCell(g, _x, _y), lines = pathGardenLines(g, _x, _y);
          expect(parts.length, inInclusiveRange(6, kMaxPathPartsPerCell), reason: style.id);
          for (final p in parts) {
            expect(p.u, inExclusiveRange(_x, _x + 1), reason: '${style.id} $p');
            expect(p.v, inExclusiveRange(_y, _y + 1), reason: '${style.id} $p');
            expect(p.variant, inInclusiveRange(0, p.kind.variants - 1));
            expect(p.scale, greaterThan(0.2));
            expect(p.sink, inInclusiveRange(0, 0.5));
            final (d, w) = _fromLine(lines, p.u, p.v);
            expect(d, lessThan(w * 1.3 + 0.08), reason: '${style.id} $p');
          }
        }
      });
    }

    test('石頭不互相疊在一起', () {
      for (final sides in _shapes.values) {
        final stones = pathGardenCell(_shape(sides), _x, _y).where(_isStone).toList();
        for (var i = 0; i < stones.length; i++) {
          for (var j = i + 1; j < stones.length; j++) {
            final a = stones[i], b = stones[j];
            expect(_dist(a.u, a.v, b.u, b.v), greaterThanOrEqualTo((a.radius + b.radius) * 0.78 - 1e-9));
          }
        }
      }
    });

    test('中間大、邊緣小，外圈半埋在草裡', () {
      final sum = <PathPartKind, List<(double, double, double)>>{};
      for (var x = 2; x < 60; x++) {
        final g = _ground([(x - 1, 5), (x, 5), (x + 1, 5)]);
        final lines = pathGardenLines(g, x, 5);
        for (final p in pathGardenCell(g, x, 5).where(_isStone)) {
          (sum[p.kind] ??= []).add((p.radius, _fromLine(lines, p.u, p.v).$1, p.sink));
        }
      }
      double mean(PathPartKind k, double Function((double, double, double)) of) => sum[k]!.map(of).reduce((a, b) => a + b) / sum[k]!.length;
      expect(mean(PathPartKind.big, (s) => s.$1), greaterThan(mean(PathPartKind.medium, (s) => s.$1)));
      expect(mean(PathPartKind.medium, (s) => s.$1), greaterThan(mean(PathPartKind.small, (s) => s.$1)));
      expect(mean(PathPartKind.big, (s) => s.$2), lessThan(mean(PathPartKind.medium, (s) => s.$2)));
      expect(mean(PathPartKind.medium, (s) => s.$2), lessThan(mean(PathPartKind.small, (s) => s.$2)));
      expect(mean(PathPartKind.big, (s) => s.$3), 0);
      expect(mean(PathPartKind.small, (s) => s.$3), greaterThan(0.35));
    });

    test('死路尾端的石頭比路口端小', () {
      var near = <double>[], tip = <double>[];
      for (var y = 2; y < 60; y++) {
        final g = _ground([(5, y), (6, y)]);
        for (final p in pathGardenCell(g, 5, y).where((p) => p.kind == PathPartKind.big || p.kind == PathPartKind.medium)) {
          (p.u > 5.7 ? near : tip).add(p.scale);
        }
      }
      expect(tip.reduce((a, b) => a + b) / tip.length, lessThan(near.reduce((a, b) => a + b) / near.length));
    });

    test('岔路口有一顆大圓石，直線沒有', () {
      int hubs(List<int> s) => pathGardenCell(_shape(s), _x, _y).where((p) => p.kind == PathPartKind.hub).length;
      expect(hubs([0, 2]), 0);
      expect(hubs([0, 1]), 0);
      expect(hubs([0, 1, 2]), 1);
      expect(hubs([0, 1, 2, 3]), 1);
    });

    test('畫的順序：由下層到上層，同層由後到前', () {
      final parts = pathGardenCell(_shape([0, 1, 2, 3], style: PathStyle.sakura), _x, _y);
      for (var i = 1; i < parts.length; i++) {
        final a = parts[i - 1], b = parts[i];
        expect(a.kind.layer < b.kind.layer || (a.kind.layer == b.kind.layer && a.depth <= b.depth), isTrue);
      }
    });

    test('雪、落葉、花瓣只出現在對應的三種路', () {
      for (final style in PathStyle.values) {
        final n = pathGardenCell(_shape([0, 2], style: style), _x, _y).where((p) => p.kind == PathPartKind.topping).length;
        expect(n > 0, const [PathStyle.snowPine, PathStyle.maple, PathStyle.sakura].contains(style), reason: style.id);
      }
    });

    test('水上棧道露出木樁，不長花草青苔', () {
      final wet = pathGardenCell(_shape([0, 2], style: PathStyle.boardwalk, terrain: Terrain.water), _x, _y);
      final kinds = wet.map((p) => p.kind).toSet();
      expect(kinds, {PathPartKind.plank, PathPartKind.post});
      final dry = pathGardenCell(_shape([0, 2], style: PathStyle.boardwalk), _x, _y).map((p) => p.kind).toSet();
      expect(dry, containsAll([PathPartKind.plank, PathPartKind.tuft]));
      expect(dry, isNot(contains(PathPartKind.post)));
    });
  });

  group('拉遠版', () {
    test('只留大件，而且和近看的位置一模一樣', () {
      for (final style in PathStyle.values) {
        for (final sides in _shapes.values) {
          final g = _shape(sides, style: style);
          final near = pathGardenCell(g, _x, _y), far = pathGardenCell(g, _x, _y, far: true);
          expect(far, isNotEmpty);
          expect(far.length, lessThan(near.length));
          expect(far.every((p) => const [PathPartKind.big, PathPartKind.plank, PathPartKind.hub].contains(p.kind)), isTrue);
          expect(near, containsAll(far));
        }
      }
    });
  });

  group('可重現', () {
    test('同一種子每次相同，和別處鋪了什麼、鋪的先後無關', () {
      final a = _shape([0, 1]);
      final b = _ground([(50, 50), (_x, _y + 1), (_x + 1, _y), (_x, _y)]);
      for (final (x, y) in [(_x, _y), (_x + 1, _y), (_x, _y + 1)]) {
        expect(pathGardenCell(b, x, y), pathGardenCell(a, x, y));
      }
    });

    test('換種子、換格子就不一樣', () {
      final g = _ground([(10, 10), (11, 10), (12, 10), (13, 10)]);
      expect(pathGardenCell(g, 11, 10, seed: 1), isNot(pathGardenCell(g, 11, 10, seed: 2)));
      List<(double, double)> local(int x) => [for (final p in pathGardenCell(g, x, 10)) (p.u - x, p.v - 10)];
      expect(local(11), isNot(local(12)));
    });

    test('固定種子的結果不因改版悄悄改變', () {
      final parts = pathGardenCell(_shape([0, 2]), _x, _y);
      expect(parts.length, 21);
      expect(parts.first.toString(), 'moss#7(30.442, 30.493 x0.91)');
    });
  });

  test('整片鋪滿時每格仍在上限內', () {
    for (final style in PathStyle.values) {
      final g = _ground([for (var y = 0; y < 12; y++) for (var x = 0; x < 12; x++) (x, y)], style: style);
      for (var y = 0; y < 12; y++) {
        for (var x = 0; x < 12; x++) {
          expect(pathGardenCell(g, x, y).length, lessThanOrEqualTo(kMaxPathPartsPerCell));
        }
      }
    }
  });
}
