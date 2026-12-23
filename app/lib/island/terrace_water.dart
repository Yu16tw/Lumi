import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../core/island.dart';
import 'ground_tone.dart';
import 'island_game.dart' show Lighting;
import 'iso.dart';
import 'loops.dart' show ShaderPool;

/// Water that falls from a terrace into a pool. Neighbouring edges are one fall;
/// a long wall only lets water through its two middle cells, so that it does not
/// look like a dam.
class TerraceRun {
  /// 0: the face towards +x, 1: towards +y.
  final int side;

  /// The column (side 0) or row (side 1) of the high cells.
  final int line;

  /// First cell along the face and how many cells carry water.
  final int from, length;
  const TerraceRun(this.side, this.line, this.from, this.length);

  math.Point<int> cell(int i) => side == 0 ? math.Point(line, from + i) : math.Point(from + i, line);

  /// The left or right end of the lip, on the grid.
  Offset at(double along) => side == 0 ? gridToWorld(line + 1.0, from + along) : gridToWorld(from + along, line + 1.0);

  @override
  String toString() => 'TerraceRun($side, $line, $from, $length)';

  static List<TerraceRun> of(IslandGround g) {
    final edges = <(int, int), List<int>>{};
    for (final e in g.cells.entries) {
      if (e.value.elevation != 1) continue;
      final x = e.key % kGrid, y = e.key ~/ kGrid;
      for (var s = 0; s < 2; s++) {
        if (g.isWater(x + kSides[s].$1, y + kSides[s].$2)) (edges[(s, s == 0 ? x : y)] ??= []).add(s == 0 ? y : x);
      }
    }
    final out = <TerraceRun>[];
    for (final MapEntry(key: (side, line), value: along) in edges.entries) {
      along.sort();
      var start = 0;
      for (var i = 1; i <= along.length; i++) {
        if (i < along.length && along[i] == along[i - 1] + 1) continue;
        final n = i - start;
        out.add(n <= 2 ? TerraceRun(side, line, along[start], n) : TerraceRun(side, line, along[start] + (n - 2) ~/ 2, 2));
        start = i;
      }
    }
    return out;
  }
}

/// Draws the falls, their foam, rings and spray.
class TerraceWater {
  ui.FragmentProgram? program;
  ShaderPool? shaders;

  static final _edge = math.sqrt(kTileW * kTileW / 4 + kTileH * kTileH / 4);
  static const maxDrops = 10;

  /// One fall. With [onlyCell] just the part on that cell of the wall, for
  /// drawing a terrace again in front of somebody.
  void draw(Canvas c, TerraceRun r, Lighting l, double time, {required bool rich, required bool far, required bool calm, int? onlyCell}) {
    final a = r.at(0) - const Offset(0, kRise), dir = (r.at(1) - r.at(0));
    final width = _edge * r.length;
    final t = calm ? 0.0 : time;
    c.save();
    // x runs along the lip, y straight down
    c.transform(Float64List.fromList([dir.dx / _edge, dir.dy / _edge, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, a.dx, a.dy, 0, 1]));
    if (onlyCell != null) c.clipRect(Rect.fromLTWH(onlyCell * _edge, -2, _edge, kRise + 12), doAntiAlias: false);
    final (wr, wg, wb) = l.tone.of(GroundMat.water);
    final box = Rect.fromLTWH(0, 0, width, kRise);
    final filter = toned(l, GroundMat.water);
    if (far) {
      c.drawRect(box, Paint()..colorFilter = filter..color = const Color(0xFFA6DDF0));
    } else if (rich && program != null && shaders != null) {
      final sh = shaders!.of(('terrace', r.side, r.line, r.from), program!)
        ..setFloat(0, width)
        ..setFloat(1, kRise)
        ..setFloat(2, t)
        ..setFloat(3, l.night)
        ..setFloat(4, l.r * l.grade.gainR * wr)
        ..setFloat(5, l.g * l.grade.gainG * wg)
        ..setFloat(6, l.b * l.grade.gainB * wb);
      c.drawRect(box, Paint()..shader = sh);
    } else {
      c.drawRect(box, Paint()..colorFilter = filter..color = const Color(0xD99AD6EC));
      final streak = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.6
        ..colorFilter = filter;
      for (var i = 0; i < r.length * 4; i++) {
        final x = (i + 0.5) * _edge / 4, k = calm ? 0.5 : (t * (0.9 + (i * 37 % 40) / 100) + i * 0.29) % 1;
        c.drawLine(Offset(x, kRise * math.max(0.0, k * 1.35 - 0.35)), Offset(x, kRise * math.min(1.0, k * 1.35)), streak..color = const Color(0xCCFFFFFF));
      }
    }
    c.restore();
    if (far) return;
    _foot(c, r, l, t, rich: rich, calm: calm, onlyCell: onlyCell);
  }

  /// Where it hits the pool: a band of foam that stays, rings that spread, spray.
  void _foot(Canvas c, TerraceRun r, Lighting l, double time, {required bool rich, required bool calm, int? onlyCell}) {
    final filter = toned(l, GroundMat.water), out = r.side == 0 ? const Offset(4, 1.5) : const Offset(-4, 1.5);
    final n = r.length * 3;
    for (var i = 0; i < n; i++) {
      if (onlyCell != null && i ~/ 3 != onlyCell) continue;
      final at = r.at((i + 0.5) / 3) + out * 0.4;
      final b = calm ? 0.5 : 0.5 + 0.5 * math.sin(time * 2.6 + i * 2.1 + r.line + r.from);
      c.drawOval(Rect.fromCenter(center: at + Offset(0, b), width: 13 + 4 * b, height: 5 + 1.5 * b), Paint()..colorFilter = filter..color = const Color(0x99FFFFFF));
    }
    if (!rich || calm || onlyCell != null) return;
    final middle = r.at(r.length / 2) + out;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..colorFilter = filter;
    for (var i = 0; i < 3; i++) {
      final k = (time * 0.55 + i / 3) % 1;
      c.drawOval(Rect.fromCenter(center: middle + out * (k * 2), width: 14 + 30 * r.length * k, height: 6 + 11 * k), ring..color = Color.fromRGBO(255, 255, 255, 0.55 * (1 - k)));
    }
    // spray: every drop is a function of the time, nothing is kept
    final drop = Paint()..colorFilter = filter;
    for (var i = 0; i < maxDrops; i++) {
      final life = 0.5 + (i * 13 % 30) / 100, k = (time / life + i * 0.37) % 1;
      final from = r.at((i * 0.618 + r.line * 0.31) % 1 * r.length);
      final jump = Offset((i.isEven ? 1 : -1) * 7.0 * k, -11.0 * math.sin(math.pi * k));
      c.drawCircle(from + out * k + jump, 1.3 * (1 - k * 0.5), drop..color = Color.fromRGBO(255, 255, 255, 0.85 * (1 - k)));
    }
  }
}
