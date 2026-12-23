import 'dart:math' as math;
import 'dart:ui';

import '../core/festival.dart';
import '../core/themes.dart';
import 'iso.dart';
import 'moods.dart';

/// Festival decorations and air, painted by code: no pictures, no taps, no
/// cells taken, and nothing of the player's own layout is changed.

/// How many hanging spots are decorated, and how many particles drift.
int festivalSpots(bool fewer) => fewer ? 12 : 30;
int festivalParticles(bool fewer) => fewer ? 8 : 24;

const _series = {
  Festival.spring: ThemeSeries.spring, // petals
  Festival.summer: ThemeSeries.secret, // fireflies
  Festival.autumn: ThemeSeries.autumn, // leaves
  Festival.winter: ThemeSeries.winter, // snow
};

/// [calm] stops the sway; [at] is the foot of the ornament in world space.
void paintOrnament(Canvas c, Festival f, Offset at, double time, int seed, {required bool calm, required double night}) {
  final sway = calm ? 0.0 : math.sin(time * 1.3 + seed) * 1.6;
  final post = Paint()
    ..color = const Color(0xFF9C7A5A)
    ..strokeWidth = 1.6;
  final top = at - const Offset(0, 24);
  c.drawLine(at, top, post);
  final p = Paint();
  switch (f) {
    case Festival.spring: // a string of little pennants
      const colors = [Color(0xFFF4D7E5), Color(0xFFF8E4A8), Color(0xFFD9EBDD)];
      final end = top + const Offset(20, 5);
      c.drawLine(top, end, post);
      for (var i = 0; i < 3; i++) {
        final a = Offset.lerp(top, end, i / 3)!, b = Offset.lerp(top, end, (i + 0.8) / 3)!;
        final tip = Offset((a.dx + b.dx) / 2 + sway, (a.dy + b.dy) / 2 + 9);
        c.drawPath(Path()..addPolygon([a, b, tip], true), p..color = colors[(i + seed) % 3]);
      }
    case Festival.summer: // a paper lantern
      final o = top + Offset(8 + sway, 8);
      c.drawLine(top, o - const Offset(0, 6), post);
      if (night > 0) c.drawCircle(o, 14, p..color = Color.fromRGBO(248, 228, 168, 0.30 * night));
      c.drawOval(Rect.fromCenter(center: o, width: 11, height: 13), p..color = const Color(0xFFF4CDBB));
      c.drawOval(Rect.fromCenter(center: o, width: 4, height: 13), p..color = const Color(0xFFFFF4E8));
    case Festival.autumn: // pages hung out to air
      for (var i = 0; i < 3; i++) {
        final o = top + Offset(5.0 + i * 6 + sway * (i + 1) / 3, 3.0 + i * 1.5);
        c.drawRect(Rect.fromLTWH(o.dx, o.dy, 4.5, 8), p..color = i.isEven ? const Color(0xFFFFF4E8) : const Color(0xFFF8E4A8));
      }
    case Festival.winter: // a snow lamp
      final o = top - const Offset(0, 3);
      c.drawCircle(o, 12, p..color = Color.fromRGBO(248, 228, 168, 0.22 + 0.25 * night));
      c.drawCircle(o, 4.5, p..color = const Color(0xFFF8E4A8));
      c.drawOval(Rect.fromCenter(center: o - const Offset(0, 4.5), width: 11, height: 5), p..color = const Color(0xFFFFFFFF));
      c.drawCircle(at, 3, p..color = const Color(0xFFD8E7F5));
  }
}

/// The air of the season over the whole view, in screen space. Summer's
/// fireflies only come out from dusk on.
void paintSeasonAir(Canvas c, Festival f, Size view, double time, {required int count, required double night}) {
  if (count <= 0 || (f == Festival.summer && night <= 0)) return;
  final fireflies = f == Festival.summer;
  final middle = Offset(view.width / 2, view.height * (fireflies ? 0.7 : 0.6));
  // a district as wide as the screen
  final sky = ThemeDistrict(_series[f]!, 0, 0, view.width / 2 / (kTileW * 0.9), count);
  paintMood(c, sky, middle, time, count: count, night: night, high: fireflies ? 150 : view.height * 0.6);
}
