import 'dart:math' as math;
import 'dart:ui' show Color;

import 'island.dart';

/// The quiet particles of a district.
enum Mood { pages, puffs, petals, sunbeams, leaves, snow, stars, fireflies, gears, confetti, steam, ribbons }

/// Twelve series; every building belongs to exactly one (see `THEMES` in
/// art/pipeline/buildings_catalog.py, which writes `theme_series`).
enum ThemeSeries {
  academy('academy', '雲端學院', '學院', Color(0xFF8E7CC3), Mood.pages),
  cloudVillage('cloud_village', '雲朵村落', '雲村', Color(0xFF8DB4DC), Mood.puffs),
  spring('spring', '四季・春花野餐', '春花', Color(0xFFE58FAE), Mood.petals),
  summer('summer', '四季・夏日晴空', '夏日', Color(0xFFE2A63B), Mood.sunbeams),
  autumn('autumn', '四季・秋日書香', '秋日', Color(0xFFC9784B), Mood.leaves),
  winter('winter', '四季・冬季雪境', '冬雪', Color(0xFF6FA9CF), Mood.snow),
  stargazing('stargazing', '星辰觀測', '星辰', Color(0xFF6A72B8), Mood.stars),
  secret('secret', '奇幻秘境', '秘境', Color(0xFF5E9C7B), Mood.fireflies),
  workshop('workshop', '星軌工坊', '工坊', Color(0xFFB0875A), Mood.gears),
  funfair('funfair', '夢幻遊園地', '遊園', Color(0xFFDB7FA8), Mood.confetti),
  moonSpring('moon_spring', '月夜溫泉', '月泉', Color(0xFF7D86C9), Mood.steam),
  festival('festival', '節慶典藏', '節慶', Color(0xFFD2834F), Mood.ribbons);

  final String id, nameZh, badge;
  final Color color;
  final Mood mood;
  const ThemeSeries(this.id, this.nameZh, this.badge, this.color, this.mood);
  static ThemeSeries of(String? id) => values.firstWhere((t) => t.id == id, orElse: () => academy);
}

/// A place where at least three buildings of one series stand close together.
class ThemeDistrict {
  final ThemeSeries series;

  /// Middle (grid coordinates) and how far it reaches, in cells.
  final double x, y, radius;
  final int count;
  const ThemeDistrict(this.series, this.x, this.y, this.radius, this.count);
}

const kDistrictCells = 6, kDistrictBuildings = 3;

/// Every 6 x 6 window that holds three or more buildings of a series; windows
/// of the same series that overlap become one district.
List<ThemeDistrict> districtsOf(Iterable<Placement> placements, BuildingCatalog catalog) {
  final by = <ThemeSeries, List<(double, double, int)>>{};
  for (final p in placements) {
    final d = catalog[p.defId];
    if (d == null) continue;
    (by[ThemeSeries.of(d.series)] ??= []).add((p.x + d.w / 2, p.y + d.h / 2, p.id));
  }
  final out = <ThemeDistrict>[];
  for (final e in by.entries) {
    final pts = e.value..sort((a, b) => a.$3.compareTo(b.$3));
    if (pts.length < kDistrictBuildings) continue;
    // the window's corner can always be slid to a building's x and another one's y
    final groups = <Set<int>>[];
    for (final a in pts) {
      for (final b in pts) {
        final inside = {
          for (var i = 0; i < pts.length; i++)
            if (pts[i].$1 >= a.$1 && pts[i].$1 <= a.$1 + kDistrictCells && pts[i].$2 >= b.$2 && pts[i].$2 <= b.$2 + kDistrictCells) i,
        };
        if (inside.length < kDistrictBuildings) continue;
        final touching = groups.where((g) => g.any(inside.contains)).toList();
        for (final g in touching) {
          inside.addAll(g);
          groups.remove(g);
        }
        groups.add(inside);
      }
    }
    for (final g in groups) {
      final xs = g.map((i) => pts[i].$1), ys = g.map((i) => pts[i].$2);
      final x = xs.reduce((a, b) => a + b) / g.length, y = ys.reduce((a, b) => a + b) / g.length;
      final far = g.map((i) => math.max((pts[i].$1 - x).abs(), (pts[i].$2 - y).abs())).reduce(math.max);
      out.add(ThemeDistrict(e.key, x, y, far + 1.5, g.length));
    }
  }
  return out;
}
