import 'dart:math' as math;

/// The shape of 雲海空島.
///
/// 72 x 72 cells in 6 x 6 squares of 12 x 12. 26 of the 36 squares are land: the
/// corners and a few pieces of the edge are missing, so that the island is round
/// and uneven, with a bay in the east. The visible coast is a smooth line around
/// the squares (see [coastLine]); between the two lies a rim that is never built on.
const kGrid = 72;
const kZoneCells = 12;
const kZonesPerSide = 6;

/// One row per zy, '#' is land. The 4 x 4 squares in the middle are the whole
/// island of the versions before (database 4 to 8), moved by one square.
const _rows = ['..##..', '.#####', '######', '#####.', '.#####', '.###..'];

/// How far everything moved when the island grew: one square in both directions.
const kGrownBy = kZoneCells;

bool isLand(int zx, int zy) => zx >= 0 && zy >= 0 && zx < kZonesPerSide && zy < kZonesPerSide && _rows[zy][zx] == '#';

String zoneId(int zx, int zy) => 'zone_${zx}_$zy';
String zoneOfCell(int x, int y) => zoneId(x ~/ kZoneCells, y ~/ kZoneCells);

({int zx, int zy}) zoneXY(String id) {
  final p = id.split('_');
  return (zx: int.parse(p[1]), zy: int.parse(p[2]));
}

/// All 26 pieces of land.
final List<String> kLand = [
  for (var zy = 0; zy < kZonesPerSide; zy++)
    for (var zx = 0; zx < kZonesPerSide; zx++)
      if (isLand(zx, zy)) zoneId(zx, zy),
];
Iterable<String> allZones() => kLand;

/// A new game begins at the south coast, next to the cliffs and the waterfalls.
/// (Islands from before keep their squares in the middle.)
const kFirstZones = ['zone_2_4', 'zone_2_5', 'zone_3_4', 'zone_3_5'];

/// A new game lies this many cells further south than the old heart of the island,
/// and this is the first look at it: the little square with the falls below.
const kFirstSouth = 28;
const kFirstView = (37.5, 66.0, 0.8);

/// Everybody has this many squares without paying.
const kFreeZones = 4;

enum ZoneTier { open, secret }

/// The four hidden places with the rarest buildings.
const kSecretZones = {'zone_1_1', 'zone_1_4', 'zone_4_1', 'zone_4_4'};
ZoneTier zoneTier(String id) => kSecretZones.contains(id) ? ZoneTier.secret : ZoneTier.open;

const zoneNames = <String, String>{
  // the middle, where the first islands began
  'zone_2_2': '學院中庭', 'zone_2_3': '星光廣場', 'zone_3_2': '花園小徑', 'zone_3_3': '毛球草地',
  // around it
  'zone_1_2': '花語坡', 'zone_1_3': '睡蓮灣', 'zone_2_1': '鐘聲步道', 'zone_3_1': '櫻雲小丘', //
  'zone_4_2': '望星崖', 'zone_4_3': '雲泉谷', 'zone_2_4': '樂音草原', 'zone_3_4': '風車原野',
  // hidden places
  'zone_1_1': '晨霧林間', 'zone_1_4': '晨露秘境', 'zone_4_1': '星願高台', 'zone_4_4': '極光花園',
  // the coast
  'zone_2_0': '北風雲崖', 'zone_3_0': '望月岬', 'zone_5_1': '彩虹瀑頂', 'zone_0_2': '晨曦海階', 'zone_5_2': '浮石灘', //
  'zone_0_3': '薄荷灣', 'zone_5_4': '暖陽岬角', 'zone_1_5': '蒲公英坡', 'zone_2_5': '飛瀑庭', 'zone_3_5': '雲海露台',
};

/// Edge-sharing neighbours.
List<String> zoneNeighbours(String id) {
  final z = zoneXY(id);
  return [
    for (final d in const [(1, 0), (-1, 0), (0, 1), (0, -1)])
      if (isLand(z.zx + d.$1, z.zy + d.$2)) zoneId(z.zx + d.$1, z.zy + d.$2),
  ];
}

bool canUnlockZone(String id, Set<String> unlocked) =>
    !unlocked.contains(id) && zoneNames.containsKey(id) && zoneNeighbours(id).any(unlocked.contains);

/// Starlight for the next piece of land. It depends on how many have been opened,
/// not on where they lie: everybody may grow in any direction, and islands that
/// began in the middle pay the same as those that begin at the coast. A hidden
/// place costs [kSecretExtra] more.
const kSecretExtra = 600;
int zoneCost(String id, Set<String> unlocked) {
  final n = math.max(0, unlocked.length - kFreeZones);
  final base = 260 + 35 * n + 0.9 * n * n;
  return (base / 10).round() * 10 + (zoneTier(id) == ZoneTier.secret ? kSecretExtra : 0);
}

// ---------------------------------------------------------------- the coast

/// Cells the rim may reach beyond the outermost squares.
const kRimMost = 7;

/// The coast as one closed line in grid coordinates, clockwise on the grid. It
/// runs around all squares without touching one, rounds every corner and swings
/// a little in and out.
final List<(double, double)> coastLine = _coast();

List<(double, double)> _coast() {
  const pad = 12, n = kGrid + 2 * pad;
  var f = List<double>.generate((n + 1) * (n + 1), (i) {
    final x = i % (n + 1) - pad, y = i ~/ (n + 1) - pad;
    // corners of cells: how much of the four cells around is land
    var k = 0.0;
    for (final (dx, dy) in const [(0, 0), (-1, 0), (0, -1), (-1, -1)]) {
      if (isLand((x + dx) < 0 ? -1 : (x + dx) ~/ kZoneCells, (y + dy) < 0 ? -1 : (y + dy) ~/ kZoneCells)) k += 0.25;
    }
    return k;
  });
  // two soft passes make a gentle slope out of the squares
  for (var pass = 0; pass < 2; pass++) {
    for (final step in [1, n + 1]) {
      final g = List<double>.filled(f.length, 0);
      for (var i = 0; i < f.length; i++) {
        final at = step == 1 ? i % (n + 1) : i ~/ (n + 1);
        var s = 0.0, w = 0;
        for (var d = -4; d <= 4; d++) {
          if (at + d < 0 || at + d > n) continue;
          s += f[i + d * step];
          w++;
        }
        g[i] = s / w;
      }
      f = g;
    }
  }
  const mid = kGrid / 2;
  double level(double x, double y) {
    final a = math.atan2(y - mid, x - mid);
    return 0.115 + 0.030 * math.sin(a * 5 + 0.7) + 0.022 * math.sin(a * 9 + 2.1) + 0.012 * math.sin(a * 17);
  }

  double at(int ix, int iy) => f[iy * (n + 1) + ix] - level((ix - pad).toDouble(), (iy - pad).toDouble());
  // marching squares: one step of the line per cell, joined afterwards
  final next = <(int, int, int), ((int, int, int), (double, double))>{};
  (double, double) cut(int ix, int iy, int side) {
    // side 0: along x, 1: along y
    final a = at(ix, iy), b = side == 0 ? at(ix + 1, iy) : at(ix, iy + 1), t = a / (a - b);
    return (ix - pad + (side == 0 ? t : 0), iy - pad + (side == 1 ? t : 0));
  }

  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      final a = at(x, y) > 0, b = at(x + 1, y) > 0, c = at(x + 1, y + 1) > 0, d = at(x, y + 1) > 0;
      final top = (x, y, 0), right = (x + 1, y, 1), bottom = (x, y + 1, 0), left = (x, y, 1);
      void line((int, int, int) from, (int, int, int) to) => next[from] = (to, cut(from.$1, from.$2, from.$3));
      switch ((a ? 1 : 0) | (b ? 2 : 0) | (c ? 4 : 0) | (d ? 8 : 0)) {
        case 1: line(left, top);
        case 2: line(top, right);
        case 3: line(left, right);
        case 4: line(right, bottom);
        case 5: line(left, top); line(right, bottom);
        case 6: line(top, bottom);
        case 7: line(left, bottom);
        case 8: line(bottom, left);
        case 9: line(bottom, top);
        case 10: line(top, right); line(bottom, left);
        case 11: line(bottom, right);
        case 12: line(right, left);
        case 13: line(right, top);
        case 14: line(top, left);
      }
    }
  }
  final start = next.keys.first, out = <(double, double)>[];
  var k = start;
  do {
    final (to, p) = next[k]!;
    out.add(p);
    k = to;
  } while (k != start && out.length < 4000);
  // evenly spaced and smooth
  final smooth = <(double, double)>[];
  for (var i = 0; i < out.length; i++) {
    var sx = 0.0, sy = 0.0;
    for (var d = -2; d <= 2; d++) {
      final q = out[(i + d) % out.length];
      sx += q.$1;
      sy += q.$2;
    }
    smooth.add((sx / 5, sy / 5));
  }
  return smooth;
}

/// Whether a point of the grid lies on the island (squares or rim).
bool onIsland(double x, double y) {
  var inside = false;
  final c = coastLine;
  for (var i = 0, j = c.length - 1; i < c.length; j = i++) {
    final a = c[i], b = c[j];
    if ((a.$2 > y) != (b.$2 > y) && x < (b.$1 - a.$1) * (y - a.$2) / (b.$2 - a.$2) + a.$1) inside = !inside;
  }
  return inside;
}
