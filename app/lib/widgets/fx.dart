import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Interaction FX: soft 3D hearts / sparkles that float up and fade.
class FxLayer extends StatefulWidget {
  const FxLayer({super.key});

  @override
  State<FxLayer> createState() => FxLayerState();
}

class _Particle {
  final String asset;
  final Offset origin;
  final Offset drift;
  final double size;
  final double delay;
  final double spin;
  _Particle(this.asset, this.origin, this.drift, this.size, this.delay, this.spin);
}

class _Burst {
  final List<_Particle> parts;
  final AnimationController ctrl;
  _Burst(this.parts, this.ctrl);
}

class FxLayerState extends State<FxLayer> with TickerProviderStateMixin {
  final _bursts = <_Burst>[];
  final _rng = math.Random();

  /// kind: 'love' (hearts + sparkles), 'sparkle', 'sleep'
  void burst(Offset globalPos, {String kind = 'love', double scale = 1}) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(globalPos);
    final parts = <_Particle>[];
    final n = kind == 'sleep' ? 3 : 7;
    for (var i = 0; i < n; i++) {
      final asset = switch (kind) {
        'sleep' => 'assets/fx/zzz.webp',
        'sparkle' => 'assets/fx/sparkle.webp',
        _ => i.isEven ? 'assets/fx/heart.webp' : 'assets/fx/sparkle.webp',
      };
      final a = -math.pi / 2 + (_rng.nextDouble() - 0.5) * 1.6;
      final dist = (70 + _rng.nextDouble() * 70) * scale;
      parts.add(_Particle(
        asset,
        local + Offset((_rng.nextDouble() - 0.5) * 30 * scale, 0),
        Offset(math.cos(a) * dist * 0.6, math.sin(a) * dist),
        (asset.contains('heart') ? 34 : 26) * scale * (0.75 + _rng.nextDouble() * 0.5),
        i * 0.06,
        (_rng.nextDouble() - 0.5) * 0.8,
      ));
    }
    final ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
    final b = _Burst(parts, ctrl);
    ctrl.addListener(() => setState(() {}));
    ctrl.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() => _bursts.remove(b));
        ctrl.dispose();
      }
    });
    setState(() => _bursts.add(b));
    ctrl.forward();
  }

  @override
  void dispose() {
    for (final b in _bursts) {
      b.ctrl.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final b in _bursts) {
      for (final p in b.parts) {
        final t = ((b.ctrl.value - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
        if (t <= 0) continue;
        final e = Curves.easeOutCubic.transform(t);
        final pos = p.origin + p.drift * e;
        final pop = t < 0.18 ? Curves.easeOutBack.transform(t / 0.18) : 1.0;
        final fade = t > 0.6 ? 1 - (t - 0.6) / 0.4 : 1.0;
        final s = p.size * pop;
        children.add(Positioned(
          left: pos.dx - s / 2,
          top: pos.dy - s / 2,
          child: Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: p.spin * e,
              child: Image.asset(p.asset, width: s, height: s),
            ),
          ),
        ));
      }
    }
    return IgnorePointer(child: Stack(clipBehavior: Clip.none, children: children));
  }
}

/// Gentle twinkling motes drifting across the sky.
class AmbientMotes extends StatefulWidget {
  final int count;
  final Color color;
  const AmbientMotes({super.key, this.count = 26, this.color = const Color(0xFFFFFBEF)});

  @override
  State<AmbientMotes> createState() => _AmbientMotesState();
}

class _AmbientMotesState extends State<AmbientMotes> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // with "fewer moving things" the motes stay, but stand still
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == !_c.isAnimating) return;
    still ? _c.stop() : _c.repeat();
  }

  late final List<List<double>> _m = List.generate(widget.count, (i) {
    final r = math.Random(i * 7 + 3);
    return [r.nextDouble(), r.nextDouble(), 1.2 + r.nextDouble() * 2.6, r.nextDouble(), 0.3 + r.nextDouble()];
  });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(painter: _MotePainter(_m, _c.value, widget.color), size: Size.infinite),
      ),
    );
  }
}

class _MotePainter extends CustomPainter {
  final List<List<double>> motes;
  final double t;
  final Color color;
  _MotePainter(this.motes, this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in motes) {
      final ph = (t * m[4] + m[3]) % 1.0;
      final x = (m[0] + 0.04 * math.sin((t + m[3]) * math.pi * 4)) * size.width;
      final y = ((m[1] - ph * 0.25) % 1.0) * size.height;
      final tw = 0.5 + 0.5 * math.sin((t * 10 + m[3] * 6) * math.pi);
      final r = m[2];
      final p = Paint()
        ..color = color.withValues(alpha: 0.25 + 0.55 * tw)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.9);
      canvas.drawCircle(Offset(x, y), r, p);
      canvas.drawCircle(Offset(x, y), r * 0.45, Paint()..color = color.withValues(alpha: 0.9 * tw));
    }
  }

  @override
  bool shouldRepaint(covariant _MotePainter old) => old.t != t;
}
