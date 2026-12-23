import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/economy/rules.dart';
import '../core/minigames.dart';
import '../widgets/minigame_frame.dart';

/// 觀星台「接流星・連星座」: slow shooting stars, caught with a touch, light up
/// the points of a constellation one after the other.
class StargazeScreen extends MinigameScreen {
  const StargazeScreen({super.key, required super.life, super.rng, super.seconds});
  @override
  State<StargazeScreen> createState() => StargazeState();
}

@visibleForTesting
class StargazeState extends MinigameState<StargazeScreen> {
  late StargazeRound round;
  Size _size = const Size(360, 640);

  @override
  Minigame get game => Minigame.stargaze;
  @override
  IconData get icon => Icons.auto_awesome_rounded;
  @override
  Color get accent => const Color(0xFF8A6242);
  @override
  String get how => '流星會慢慢飄過夜空，點一下就能接住，每一顆都會點亮星座的一個角落。沒接到也沒關係，下一顆馬上就來。';
  @override
  double get left => round.left;
  @override
  double get length => round.seconds;
  @override
  bool get over => round.over;
  @override
  int get score => round.caught;
  @override
  int get special => round.finished;
  @override
  String get scoreName => '流星';
  @override
  String get specialName => '星座';

  @override
  void begin(math.Random rng) => round = StargazeRound(rng, seconds: widget.seconds ?? kRoundSeconds, height: _size.height / _size.width);

  @override
  void step(double dt) => round.update(dt);

  void touch(Offset p) {
    if (phase != RoundPhase.playing) return;
    final done = round.finished;
    final s = round.tap(p.dx / _size.width, p.dy / _size.width);
    if (s == null) return;
    cue(round.finished > done ? Cue.constellation : Cue.catchStar);
    sparkle(Offset(s.x, s.y) * _size.width, starTints[s.tint], round.finished > done ? 22 : 9);
    setState(() {});
  }

  @override
  Widget stage(Size size) {
    if (size != _size) {
      _size = size;
      if (phase == RoundPhase.intro) begin(widget.rng ?? math.Random());
    }
    return Listener(
      key: const Key('stargaze-stage'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => touch(e.localPosition),
      child: RepaintBoundary(child: CustomPaint(painter: _SkyPainter(this), size: Size.infinite)),
    );
  }
}

const starTints = [Color(0xFFFFE9A8), Color(0xFFBFE0FF), Color(0xFFF7C8DD), Color(0xFFD5C4FF)];

class _SkyPainter extends CustomPainter {
  final StargazeState s;
  _SkyPainter(this.s) : super(repaint: s.repaint);

  /// Fixed background stars: x, y, radius, phase.
  static final List<(double, double, double, double)> _small = () {
    final r = math.Random(12);
    return List.generate(70, (_) => (r.nextDouble(), r.nextDouble(), 0.6 + r.nextDouble() * 1.4, r.nextDouble()));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, t = s.clock, calm = s.calm;
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter,
              const [Color(0xFF2A2852), Color(0xFF57509A), Color(0xFFB79BD6), Color(0xFFF3CFE0)], const [0, 0.45, 0.8, 1]));
    for (final (x, y, r, p) in _small) {
      final k = calm ? 0.6 : 0.45 + 0.35 * math.sin(t * 1.4 + p * 6.28);
      canvas.drawCircle(Offset(x * w, y * size.height * 0.75), r, Paint()..color = Colors.white.withValues(alpha: k));
    }
    // cloud bank at the bottom
    for (var i = 0; i < 7; i++) {
      final cx = w * (i / 6), cy = size.height - 16 + (calm ? 0 : 5 * math.sin(t * 0.5 + i));
      canvas.drawCircle(Offset(cx, cy), 46.0 + 12 * (i % 3), Paint()..color = const Color(0xFFFFF4E8).withValues(alpha: 0.55));
    }

    _constellation(canvas, size);

    for (final f in s.round.stars) {
      final at = Offset(f.x, f.y) * w, col = starTints[f.tint], g = f.glow;
      final back = Offset(-f.vx, -f.vy) * w * 0.75;
      canvas.drawLine(
          at,
          at + back,
          Paint()
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(at, at + back, [col.withValues(alpha: 0.75 * g), col.withValues(alpha: 0)]));
      canvas.drawCircle(at, 24, Paint()..shader = ui.Gradient.radial(at, 24, [col.withValues(alpha: 0.65 * g), col.withValues(alpha: 0)]));
      _star(canvas, at, 13, Colors.white.withValues(alpha: g), turn: calm ? 0 : t * 0.6);
      _star(canvas, at, 9.5, col.withValues(alpha: g), turn: calm ? 0 : t * 0.6);
    }
    for (final p in s.sparks) {
      p.paint(canvas);
    }
    paintStudyFrame(canvas, size);
  }

  void _constellation(Canvas canvas, Size size) {
    final r = s.round, c = r.shape;
    final side = math.min(size.width * 0.62, size.height * 0.27);
    final o = Offset((size.width - side) / 2, math.max(92, size.height * 0.14));
    Offset at((double, double) p) => o + Offset(p.$1, p.$2) * side;
    final glow = r.afterglow > 0 ? 1.0 : 0.0;
    final line = Paint()
      ..strokeWidth = 2 + glow
      ..strokeCap = StrokeCap.round;
    for (final (a, b) in c.lines) {
      final on = a < r.lit && b < r.lit;
      canvas.drawLine(at(c.points[a]), at(c.points[b]), line..color = Colors.white.withValues(alpha: on ? 0.85 : 0.13));
    }
    // a finished constellation sends one soft ring outwards
    if (r.afterglow > 0 && !s.calm) {
      final k = (1 - r.afterglow / 2.2).clamp(0.0, 1.0);
      canvas.drawCircle(
          o + Offset(side / 2, side / 2),
          side * (0.3 + 0.45 * k),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * (1 - k)
            ..color = const Color(0xFFFFE9A8).withValues(alpha: 0.7 * (1 - k)));
    }
    for (final (i, p) in c.points.indexed) {
      final on = i < r.lit, next = i == r.lit;
      final q = at(p);
      if (on) {
        canvas.drawCircle(q, 18, Paint()..shader = ui.Gradient.radial(q, 18, [const Color(0xCCFFE9A8), const Color(0x00FFE9A8)]));
        _star(canvas, q, 9, const Color(0xFFFFF3C4));
      } else {
        canvas.drawCircle(
            q,
            next && !s.calm ? 5.5 + 1.5 * math.sin(s.clock * 3) : 5,
            Paint()
              ..color = Colors.white.withValues(alpha: next ? 0.9 : 0.4)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8);
      }
    }
    final tp = TextPainter(
      text: TextSpan(
          text: glow > 0 ? '「${c.name}」完成了' : c.name,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.6 + 0.4 * glow), fontSize: 14, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width - 40);
    tp.paint(canvas, Offset((size.width - tp.width) / 2, o.dy + side + 12));
  }

  void _star(Canvas canvas, Offset at, double r, Color color, {double turn = 0}) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + turn + i * math.pi / 5, q = i.isEven ? r : r * 0.48;
      final o = at + Offset(math.cos(a) * q, math.sin(a) * q);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(p..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SkyPainter old) => true;
}
