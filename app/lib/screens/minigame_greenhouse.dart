import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/economy/rules.dart';
import '../core/minigames.dart';
import '../data.dart';
import '../widgets/minigame_frame.dart';
import '../widgets/res_ui.dart';
import '../widgets/study.dart';

/// 溫室「晨露澆水趣」: rest a finger on the glowing flowers to water them, and
/// brush over the ones in bloom to pick them.
class GreenhouseScreen extends MinigameScreen {
  const GreenhouseScreen({super.key, required super.life, super.rng, super.seconds});
  @override
  State<GreenhouseScreen> createState() => GreenhouseState();
}

@visibleForTesting
class GreenhouseState extends MinigameState<GreenhouseScreen> {
  late GreenhouseRound round;
  Size _size = const Size(360, 640);
  Offset? finger;
  double _lastWater = -1;

  @override
  Minigame get game => Minigame.greenhouse;
  @override
  IconData get icon => Icons.local_florist_rounded;
  @override
  Color get accent => const Color(0xFF6CB394);
  @override
  String get how => '手指停在花上就會灑下晨露，花會一階一階長大。開花後輕輕滑過去就能採收。花不會枯掉，慢慢來就好；偶爾會開出稀有的月光花。';
  @override
  double get left => round.left;
  @override
  double get length => round.seconds;
  @override
  bool get over => round.over;
  @override
  int get score => round.harvested;
  @override
  int get special => round.moons;
  @override
  String get scoreName => '採收';
  @override
  String get specialName => '月光花';

  @override
  void begin(math.Random rng) => round = GreenhouseRound(rng, seconds: widget.seconds ?? kRoundSeconds);

  /// The bed of flower pots inside the glass house.
  static Rect bedOf(Size s) {
    final side = math.min(s.width - 36, s.height * 0.56);
    return Rect.fromCenter(center: Offset(s.width / 2, s.height * 0.55), width: side, height: side);
  }

  int potAt(Offset p) {
    final b = bedOf(_size);
    if (!b.contains(p)) return -1;
    final c = ((p.dx - b.left) / b.width * GreenhouseRound.size).floor().clamp(0, GreenhouseRound.size - 1);
    final r = ((p.dy - b.top) / b.height * GreenhouseRound.size).floor().clamp(0, GreenhouseRound.size - 1);
    return r * GreenhouseRound.size + c;
  }

  @override
  void step(double dt) {
    round.update(dt);
    final f = finger;
    if (f != null) _pour(f, GreenhouseRound.flow * dt);
  }

  void _pour(Offset at, double amount) {
    if (phase != RoundPhase.playing) return;
    final i = potAt(at);
    if (i < 0) return;
    final b = bedOf(_size), cell = b.width / GreenhouseRound.size;
    final c = b.topLeft + Offset((i % GreenhouseRound.size + 0.5) * cell, (i ~/ GreenhouseRound.size + 0.42) * cell);
    switch (round.touch(i, amount)) {
      case TouchResult.nothing:
        return;
      case TouchResult.water:
        if (clock - _lastWater > 0.28) {
          _lastWater = clock;
          sparkle(c - Offset(0, cell * 0.3), resColors[Res.dew]!, 2);
        }
        return;
      case TouchResult.grow:
        cue(Cue.water);
        sparkle(c, const Color(0xFFB9E3C2), 6);
      case TouchResult.bloom:
        cue(Cue.water);
        sparkle(c, const Color(0xFFFFE9A8), 10);
      case TouchResult.harvest:
        cue(Cue.harvest);
        sparkle(c, const Color(0xFFF7C8DD), 12);
      case TouchResult.moonflower:
        cue(Cue.constellation);
        sparkle(c, const Color(0xFFBFD4FF), 24);
    }
    setState(() {});
  }

  @override
  Widget stage(Size size) {
    _size = size;
    return Listener(
      key: const Key('greenhouse-stage'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        finger = e.localPosition;
        _pour(e.localPosition, GreenhouseRound.drop);
      },
      onPointerMove: (e) => finger = e.localPosition,
      onPointerUp: (_) => finger = null,
      onPointerCancel: (_) => finger = null,
      child: RepaintBoundary(child: CustomPaint(painter: _GreenhousePainter(this), size: Size.infinite)),
    );
  }
}

const _petals = [Color(0xFFF7B7CE), Color(0xFFF8D58A), Color(0xFFC9B3F2), Color(0xFFF6B79A), Color(0xFFA9D3F2)];

class _GreenhousePainter extends CustomPainter {
  final GreenhouseState s;
  _GreenhousePainter(this.s) : super(repaint: s.repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size, t = s.clock, calm = s.calm;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, const [Color(0xFFD8E7F5), Color(0xFFEAF6EE), Color(0xFFD3ECD9)], const [0, 0.5, 1]));
    // ribs of the glass house
    final rib = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    final top = size.height * 0.16;
    for (var i = 0; i <= 4; i++) {
      final x = size.width * i / 4;
      canvas.drawPath(
          Path()
            ..moveTo(x, size.height)
            ..lineTo(x, size.height * 0.34)
            ..quadraticBezierTo(x, top, size.width / 2, top - 26),
          rib);
    }
    canvas.drawLine(Offset(0, size.height * 0.34), Offset(size.width, size.height * 0.34), rib);

    final b = GreenhouseState.bedOf(size), cell = b.width / GreenhouseRound.size;
    // a wooden potting tray under the flowers
    final tray = RRect.fromRectAndRadius(b.inflate(10), const Radius.circular(22));
    canvas.drawRRect(tray.shift(const Offset(0, 6)), Paint()..color = Wood.walnutDeep.withValues(alpha: 0.18));
    canvas.drawRRect(tray, Paint()..color = Wood.oak);
    canvas.drawRRect(tray.deflate(7), Paint()..color = const Color(0xFFFFF4E8).withValues(alpha: 0.9));
    canvas.drawRRect(
        tray.deflate(3.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Wood.brass);
    // slow motes of morning light; left out when things should hold still
    if (!calm) {
      for (var i = 0; i < 14; i++) {
        final k = (t * 0.045 + i * 0.137) % 1;
        final at = Offset(size.width * ((i * 0.618) % 1) + 10 * math.sin(t * 0.7 + i), size.height * (1 - k));
        canvas.drawCircle(at, 2.0 + i % 3, Paint()..color = Colors.white.withValues(alpha: 0.7 * math.sin(k * math.pi)));
      }
    }
    for (final (i, f) in s.round.flowers.indexed) {
      _pot(canvas, b.topLeft + Offset((i % GreenhouseRound.size + 0.5) * cell, (i ~/ GreenhouseRound.size + 0.5) * cell), cell, f, calm ? 0 : math.sin(t * 1.6 + i));
    }
    final p = s.finger;
    if (p != null && s.phase == RoundPhase.playing) {
      for (var i = 0; i < 4; i++) {
        final k = (t * 1.8 + i / 4) % 1;
        paintRes(canvas, Res.dew, p + Offset((i - 1.5) * 10, -34 + 34 * k), 11 * (1 - 0.4 * k));
      }
    }
    for (final q in s.sparks) {
      q.paint(canvas);
    }
    paintStudyFrame(canvas, size);
  }

  void _pot(Canvas canvas, Offset c, double cell, Flower f, double sway) {
    final ground = c + Offset(0, cell * 0.30);
    final bloom = f.stage == Growth.bloom;
    final col = f.moon && bloom ? const Color(0xFFDCE8FF) : _petals[f.tint];
    canvas.drawOval(Rect.fromCenter(center: ground + Offset(0, cell * 0.10), width: cell * 0.62, height: cell * 0.13), Paint()..color = const Color(0x22604A70));
    // progress ring: how much water this stage has had
    final ring = Rect.fromCircle(center: c, radius: cell * 0.42);
    if (!bloom) {
      final base = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(ring, -math.pi / 2, 2 * math.pi, false, base..color = const Color(0x3374C3E6));
      if (f.water > 0) canvas.drawArc(ring, -math.pi / 2, 2 * math.pi * f.water, false, base..color = const Color(0xFF74C3E6));
    } else {
      canvas.drawCircle(c, cell * 0.44, Paint()..shader = ui.Gradient.radial(c, cell * 0.44, [(f.moon ? const Color(0xFF9FBCFF) : const Color(0xFFFFE08A)).withValues(alpha: 0.75), const Color(0x00FFE08A)]));
    }
    // pot
    final w = cell * 0.36, h = cell * 0.20;
    canvas.drawPath(
        Path()..addPolygon([ground + Offset(-w / 2, -h * 0.2), ground + Offset(w / 2, -h * 0.2), ground + Offset(w * 0.36, h * 0.8), ground + Offset(-w * 0.36, h * 0.8)], true),
        Paint()..color = const Color(0xFFE8A98C));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: ground - Offset(0, h * 0.25), width: w * 1.16, height: h * 0.34), Radius.circular(h * 0.17)),
        Paint()..color = const Color(0xFFF2BFA4));
    if (f.stage == Growth.seed) {
      canvas.drawCircle(ground - Offset(0, h * 0.5), cell * 0.035, Paint()..color = const Color(0xFF8FBF86));
      return;
    }
    final tall = cell * switch (f.stage) { Growth.sprout => 0.17, Growth.bud => 0.29, _ => 0.36 };
    final tip = ground + Offset(sway * cell * 0.02, -h * 0.3 - tall);
    final green = Paint()
      ..color = const Color(0xFF7DB98A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.035
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        Path()
          ..moveTo(ground.dx, ground.dy - h * 0.3)
          ..quadraticBezierTo(ground.dx, (ground.dy + tip.dy) / 2, tip.dx, tip.dy),
        green);
    for (final side in const [-1, 1]) {
      final l = Offset.lerp(ground - Offset(0, h * 0.3), tip, side < 0 ? 0.35 : 0.55)!;
      canvas.save();
      canvas.translate(l.dx + side * cell * 0.055, l.dy);
      canvas.rotate(side * 0.5);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: cell * 0.12, height: cell * 0.055), Paint()..color = const Color(0xFF93CB9C));
      canvas.restore();
    }
    if (f.stage == Growth.bud) {
      canvas.drawOval(Rect.fromCenter(center: tip, width: cell * 0.10, height: cell * 0.14), Paint()..color = col);
    } else if (bloom) {
      final n = f.moon ? 8 : 6;
      for (var i = 0; i < n; i++) {
        final a = 2 * math.pi * i / n + sway * 0.04;
        final q = tip + Offset(math.cos(a), math.sin(a)) * cell * 0.105;
        canvas.drawCircle(q, cell * 0.075, Paint()..color = Colors.white);
        canvas.drawCircle(q, cell * 0.064, Paint()..color = col);
      }
      canvas.drawCircle(tip, cell * 0.062, Paint()..color = f.moon ? const Color(0xFFFFFFFF) : const Color(0xFFFFF0B8));
      canvas.drawCircle(tip, cell * 0.038, Paint()..color = f.moon ? const Color(0xFF9FBCFF) : Lumi.vanilla);
    }
  }

  @override
  bool shouldRepaint(covariant _GreenhousePainter old) => true;
}
