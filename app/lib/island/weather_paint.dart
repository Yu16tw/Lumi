/// The weather over the island, drawn as a few cheap layers on top of the
/// picture. The light of the hour is never touched, so the ground is not
/// recorded anew; no particle objects, no saveLayer, no blur, no shaders.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../core/weather.dart';

/// What may be drawn in one frame.
class WeatherBudget {
  final int drops, beams, fogLayers, roofs, roofPoints, leaves;
  final bool moving;
  const WeatherBudget({required this.drops, required this.beams, required this.fogLayers, required this.roofs, required this.roofPoints, required this.leaves, required this.moving});

  static const kDrops = 140, kSaverDrops = 40;

  /// [far]: zoomed out to the whole island. [density]: 0..1 from the settings.
  factory WeatherBudget.of({required bool saver, required bool far, required bool calm, double density = 1}) {
    final light = saver || far, roofs = !light && !calm;
    return WeatherBudget(
      drops: calm || far ? 0 : ((saver ? kSaverDrops : kDrops) * density.clamp(0.0, 1.0)).round(),
      beams: light ? 2 : 5,
      fogLayers: light ? 1 : 2,
      roofs: roofs ? 24 : 0,
      roofPoints: roofs ? 160 : 0,
      leaves: far ? 0 : 10,
      moving: !light && !calm,
    );
  }
}

/// Roof points of one building, 0..1 across its picture: the topmost solid spot
/// in a few columns.
List<Offset> roofPoints(bool Function(double u, double v) solid) {
  final out = <Offset>[];
  for (var i = 0; i < 9; i++) {
    final u = 0.14 + i * 0.09;
    for (var v = 0.02; v < 0.8; v += 1 / 64) {
      if (solid(u, v)) {
        out.add(Offset(u, v + 0.02));
        break;
      }
    }
  }
  if (out.isEmpty) return out;
  // only the top of the picture is roof; further down are ledges and the plot
  final top = out.map((p) => p.dy).reduce(math.min);
  return [for (final p in out) if (p.dy <= top + 0.22) p];
}

class WeatherPainter {
  final Float32List _rain = Float32List(WeatherBudget.kDrops * 4);
  final Float32List _glint = Float32List(9 * 2);
  int _roofsLeft = 0, _pointsLeft = 0;

  /// For tests: what the last frame really drew.
  int drops = 0, beams = 0, fogLayers = 0, roofs = 0, roofDots = 0;

  static double _hash(int a, int b) {
    final v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }

  void beginFrame(WeatherBudget b) {
    _roofsLeft = b.roofs;
    _pointsLeft = b.roofPoints;
    drops = beams = fogLayers = roofs = roofDots = 0;
  }

  /// Wet shine of one roof, in world coordinates; call right after its building
  /// so that whatever stands in front still covers it.
  void roof(Canvas c, List<Offset> points, double wet, double rain, double time, int id) {
    if (wet <= 0 || _roofsLeft <= 0 || _pointsLeft <= 0) return;
    final n = math.min(points.length, math.min(_pointsLeft, _glint.length ~/ 2));
    if (n == 0) return;
    _roofsLeft--;
    _pointsLeft -= n;
    roofs++;
    roofDots += n;
    // two groups that brighten in turn, slowly: a shimmer, never a flash
    for (var g = 0; g < 2; g++) {
      var k = 0;
      for (var i = g; i < n; i += 2) {
        // rain makes the spot hop a little as drops land on it
        final splash = rain > 0 ? 2.5 * rain * ((time * 1.6 + _hash(id, i)) % 1) : 0.0;
        _glint[k++] = points[i].dx;
        _glint[k++] = points[i].dy - splash;
      }
      final a = wet * (0.34 + 0.18 * math.sin(time * 1.5 + id + g * math.pi));
      c.drawRawPoints(ui.PointMode.points, Float32List.sublistView(_glint, 0, k), Paint()
        ..color = const Color(0xFFF2FAFF).withValues(alpha: a.clamp(0.0, 1.0))
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round);
    }
  }

  /// Everything that lies over the whole picture, in screen coordinates:
  /// sunlight, the tint of a rainy day, mist, then the rain itself.
  void overlay(Canvas c, Size size, Weather w, WeatherBudget b, double time) {
    if (w.beams > 0.01) _beams(c, size, w.beams, b, time);
    if (w.rain > 0.01) {
      c.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF93A3C4).withValues(alpha: 0.12 * w.rain));
    }
    if (w.mist > 0.01) _fog(c, size, w.mist, b, time);
    if (w.rain > 0.01) _drops(c, size, w.rain, b, time);
  }

  void _beams(Canvas c, Size s, double strength, WeatherBudget b, double time) {
    const warm = Color(0xFFF8E4A8);
    for (var i = 0; i < b.beams; i++) {
      final drift = b.moving ? math.sin(time * 0.05 + i * 1.7) * s.width * 0.04 : 0.0;
      final x = s.width * ((i + 0.6) / (b.beams + 0.4)) + drift, wide = s.width * (0.07 + 0.05 * _hash(i, 3)), lean = s.height * 0.42;
      final top = Offset(x, -20), foot = Offset(x - lean, s.height * 0.92);
      final a = strength * (0.06 + 0.04 * _hash(i, 4));
      final path = Path()
        ..addPolygon([top + Offset(-wide * 0.5, 0), top + Offset(wide * 0.5, 0), foot + Offset(wide * 1.2, 0), foot + Offset(-wide * 1.2, 0)], true);
      // soft edges: the light fades out to both sides
      final across = Offset(foot.dy - top.dy, top.dx - foot.dx) / (foot - top).distance;
      final mid = Offset.lerp(top, foot, 0.5)!;
      c.drawPath(path, Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.linear(mid - across * wide * 0.85, mid + across * wide * 0.85,
            [warm.withValues(alpha: 0), warm.withValues(alpha: a), warm.withValues(alpha: 0)], const [0, 0.5, 1]));
      beams++;
    }
  }

  /// A pale veil and a few very wide, soft puffs that drift by.
  void _fog(Canvas c, Size s, double strength, WeatherBudget b, double time) {
    c.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, s.height),
              [const Color(0xFFFFF4E8).withValues(alpha: 0.08 * strength), const Color(0xFFD8E7F5).withValues(alpha: 0.24 * strength)]));
    final puff = ui.Gradient.radial(Offset.zero, 1, [
      const Color(0xFFF4F8FF).withValues(alpha: 0.34 * strength),
      const Color(0xFFF4F8FF).withValues(alpha: 0.18 * strength),
      const Color(0xFFF4F8FF).withValues(alpha: 0),
    ], const [0, 0.55, 1]);
    for (var i = 0; i < b.fogLayers; i++) {
      final drift = b.moving ? math.sin(time * (0.028 + 0.011 * i) + i * 2.1) * s.width * 0.22 : 0.0;
      for (var k = 0; k < 3; k++) {
        c.save();
        c.translate(s.width * (0.1 + 0.42 * k + 0.2 * i) + drift, s.height * (i == 0 ? 0.72 : 0.34) + s.height * 0.07 * (_hash(k, i + 11) - 0.5));
        c.scale(s.width * (0.42 + 0.2 * _hash(k, i)), s.height * (0.09 + 0.05 * _hash(k, i + 5)));
        c.drawCircle(Offset.zero, 1, Paint()..shader = puff);
        c.restore();
      }
      fogLayers++;
    }
  }

  void _drops(Canvas c, Size s, double strength, WeatherBudget b, double time) {
    final n = math.min(b.drops, WeatherBudget.kDrops);
    if (n <= 0) return;
    const slant = 0.18;
    for (var i = 0; i < n; i++) {
      final long = 9 + 8 * _hash(i, 1), speed = 430 + 190 * _hash(i, 2);
      final span = s.height + long * 2;
      final y = (_hash(i, 5) * span + time * speed) % span - long;
      final x = _hash(i, 9) * (s.width + s.height * slant) - y * slant;
      _rain
        ..[i * 4] = x
        ..[i * 4 + 1] = y
        ..[i * 4 + 2] = x - long * slant
        ..[i * 4 + 3] = y + long;
    }
    c.drawRawPoints(ui.PointMode.lines, Float32List.sublistView(_rain, 0, n * 4), Paint()
      ..color = const Color(0xFFEAF4FF).withValues(alpha: 0.55 * strength)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round);
    drops = n;
  }

  /// A little leaf held over the head; [at] is where the stem ends in the hand.
  static void leaf(Canvas c, Offset at, double grow, double tilt, ColorFilter filter) {
    if (grow <= 0) return;
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(tilt);
    c.scale(grow);
    final stem = Paint()
      ..colorFilter = filter
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF5F8F6A);
    c.drawPath(Path()..moveTo(8, 26)..quadraticBezierTo(9, 10, 0, 0), stem);
    final blade = Path()
      ..moveTo(-26, 7)
      ..quadraticBezierTo(-19, -18, 3, -16)
      ..quadraticBezierTo(23, -13, 28, -2)
      ..quadraticBezierTo(14, 7, 0, 2)
      ..quadraticBezierTo(-12, -2, -26, 7)
      ..close();
    c.drawPath(blade, Paint()
      ..colorFilter = filter
      ..color = const Color(0xFF9FD0A0));
    c.drawPath(blade, stem..strokeWidth = 1.8);
    c.drawPath(Path()..moveTo(-21, 2)..quadraticBezierTo(0, -10, 23, -4), stem..strokeWidth = 1.3);
    c.restore();
  }
}
