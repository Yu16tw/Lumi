import 'dart:math' as math;
import 'dart:ui';

import '../core/themes.dart';
import 'iso.dart';

/// The quiet particles above a district. Nothing is stored: every particle is a
/// function of the time, so a hundred of them cost no memory and no garbage.
void paintMood(Canvas c, ThemeDistrict d, Offset middle, double time, {required int count, required double night, double lift = 0, double high = 150}) {
  final wide = d.radius * kTileW * 0.9;
  double r(int i, int k) => (math.sin((i * 12.9898 + k * 78.233 + d.x * 3.1 + d.y * 7.7)) * 43758.5453) % 1;
  final p = Paint();
  for (var i = 0; i < count; i++) {
    final speed = 0.5 + r(i, 1) * 0.7;
    final span = switch (d.series.mood) { Mood.snow || Mood.leaves || Mood.petals || Mood.confetti || Mood.ribbons => 9.0, Mood.fireflies || Mood.stars => 6.0, _ => 7.5 };
    final k = (time * speed / span + r(i, 2)) % 1; // 0-1: one life
    final fade = math.sin(math.pi * k);
    final x0 = (r(i, 3) - 0.5) * 2 * wide, y0 = (r(i, 4) - 0.5) * wide * 0.9;
    final sway = math.sin(time * (0.7 + r(i, 5)) + i * 1.7);
    final size = 0.75 + r(i, 6) * 0.6;
    Offset at(double up) => middle + Offset(x0, y0 - lift - up);
    switch (d.series.mood) {
      case Mood.snow:
        c.drawCircle(at(high * (1 - k)) + Offset(sway * 9, 0), 1.9 * size, p..color = Color.fromRGBO(255, 255, 255, 0.9 * fade));
      case Mood.petals:
        _tumble(c, at(high * (1 - k)) + Offset(sway * 16 + 22 * k, 0), time * 1.4 + i, 3.6 * size, 2.2 * size, p..color = Color.fromRGBO(255, 190 + (r(i, 7) * 30).round(), 214, 0.9 * fade));
      case Mood.leaves:
        final col = const [Color(0xFFE2703A), Color(0xFFF0A03C), Color(0xFFC94430), Color(0xFFEDBB4E)][i % 4];
        _leaf(c, at(high * (1 - k)) + Offset(sway * 20, 0), time * 1.1 + i, 4.6 * size, p..color = col.withValues(alpha: 0.92 * fade));
      case Mood.fireflies:
        final blink = 0.5 + 0.5 * math.sin(time * 2.3 + i * 2.4);
        final f = at(16 + 58 * r(i, 8)) + Offset(sway * 16, math.cos(time * 0.8 + i) * 9);
        c.drawCircle(f, 5.5 * size, p..color = Color.fromRGBO(222, 255, 150, 0.22 * blink * fade));
        c.drawCircle(f, 1.7 * size, p..color = Color.fromRGBO(240, 255, 190, 0.95 * blink * fade));
      case Mood.stars:
        _spark(c, at(30 + 95 * r(i, 8)), 3.6 * size * fade, p..color = Color.fromRGBO(255, 243, 196, 0.5 + 0.4 * night));
      case Mood.sunbeams:
        final f = at(12 + high * 0.55 * k);
        c.drawCircle(f, 4.5 * size, p..color = Color.fromRGBO(255, 232, 150, 0.16 * fade * (1 - 0.6 * night)));
        c.drawCircle(f, 1.5 * size, p..color = Color.fromRGBO(255, 244, 190, 0.85 * fade));
      case Mood.puffs:
        final f = at(10 + high * 0.45 * k) + Offset(18 * k, 0);
        p.color = Color.fromRGBO(255, 255, 255, 0.34 * fade);
        c.drawCircle(f, 7 * size * (0.7 + 0.5 * k), p);
        c.drawCircle(f + Offset(6 * size, 1.5), 5 * size * (0.7 + 0.5 * k), p);
      case Mood.steam:
        final f = at(6 + high * 0.5 * k) + Offset(sway * 7, 0);
        c.drawCircle(f, (4 + 9 * k) * size, p..color = Color.fromRGBO(255, 255, 255, 0.20 * fade));
      case Mood.pages:
        _tumble(c, at(14 + high * 0.6 * k) + Offset(sway * 12, 0), math.sin(time * 0.9 + i) * 0.7, 3.8 * size, 2.7 * size, p..color = Color.fromRGBO(255, 250, 236, 0.9 * fade), square: true);
      case Mood.gears:
        _gear(c, at(12 + high * 0.5 * k), time * (i.isEven ? 1.2 : -1.2) + i, 3.8 * size, p..color = Color.fromRGBO(233, 190, 120, 0.85 * fade));
      case Mood.confetti:
        final col = const [Color(0xFFF9B8CF), Color(0xFFBFD8F8), Color(0xFFFFE3A0), Color(0xFFCDEBC8), Color(0xFFD9C2F5)][i % 5];
        _tumble(c, at(high * (1 - k)) + Offset(sway * 10, 0), time * 2 + i, 2.9 * size, 1.8 * size, p..color = col.withValues(alpha: 0.95 * fade), square: true);
      case Mood.ribbons:
        final col = const [Color(0xFFFFD58A), Color(0xFFF6A3C0), Color(0xFFBFD8F8)][i % 3], f = at(high * (1 - k)) + Offset(sway * 12, 0);
        final path = Path()..moveTo(f.dx - 5, f.dy);
        path.cubicTo(f.dx - 2, f.dy - 5 * sway, f.dx + 2, f.dy + 5 * sway, f.dx + 6, f.dy);
        c.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round..color = col.withValues(alpha: 0.9 * fade));
    }
  }
}

void _tumble(Canvas c, Offset at, double turn, double w, double h, Paint p, {bool square = false}) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(turn)
    ..scale(1, 0.45 + 0.55 * math.cos(turn * 1.3).abs());
  final r = Rect.fromCenter(center: Offset.zero, width: w * 2, height: h * 2);
  square ? c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(0.8)), p) : c.drawOval(r, p);
  c.restore();
}

final Path _leafShape = () {
  final p = Path();
  const tips = [(0.0, 1.0), (62.0, 0.86), (122.0, 0.55), (238.0, 0.55), (298.0, 0.86)];
  for (var i = 0; i < 5; i++) {
    final (a, r) = tips[i];
    final (b, _) = i == 4 ? (360.0, 0.0) : tips[i + 1];
    for (final (ang, rad) in [(a, r), ((a + b) / 2, 0.36)]) {
      final o = Offset(math.sin(ang * math.pi / 180), -math.cos(ang * math.pi / 180)) * rad;
      (i == 0 && rad == r) ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
  }
  return p..close();
}();

void _leaf(Canvas c, Offset at, double turn, double s, Paint p) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(turn)
    ..scale(s, s * (0.5 + 0.5 * math.cos(turn * 0.9).abs()))
    ..drawPath(_leafShape, p)
    ..restore();
}

final Path _sparkShape = Path()
  ..addPolygon(const [Offset(0, -1), Offset(0.22, -0.22), Offset(1, 0), Offset(0.22, 0.22), Offset(0, 1), Offset(-0.22, 0.22), Offset(-1, 0), Offset(-0.22, -0.22)], true);
void _spark(Canvas c, Offset at, double s, Paint p) {
  if (s <= 0.05) return;
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..scale(s)
    ..drawPath(_sparkShape, p)
    ..restore();
}

final Path _gearShape = () {
  final p = Path()..fillType = PathFillType.evenOdd;
  for (var i = 0; i < 16; i++) {
    final r = i % 4 < 2 ? 1.0 : 0.74, a = i * math.pi / 8;
    final o = Offset(math.cos(a), math.sin(a)) * r;
    i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
  }
  return p
    ..close()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: 0.34));
}();
void _gear(Canvas c, Offset at, double turn, double s, Paint p) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(turn)
    ..scale(s)
    ..drawPath(_gearShape, p)
    ..restore();
}
