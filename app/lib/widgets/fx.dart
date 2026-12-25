import 'dart:math' as math;
import 'dart:ui' as ui;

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
    // the painter listens to the clock itself: nothing is rebuilt, and only the
    // layer of the motes is painted again
    return IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(painter: _MotePainter(_m, _c, widget.color), size: Size.infinite)),
    );
  }
}

class _MotePainter extends CustomPainter {
  final List<List<double>> motes;
  final Animation<double> clock;
  final Color color;
  _MotePainter(this.motes, this.clock, this.color) : super(repaint: clock);

  /// The soft halo, blurred once and only stamped afterwards. Its blur was 0.9 of
  /// the radius for every size, so one picture serves them all.
  static const _r = 16.0, _half = _r * 3.8;
  static ui.Image? _soft;

  static ui.Image _bake() {
    final r = ui.PictureRecorder(), side = (_half * 2).ceil();
    Canvas(r).drawCircle(
        const Offset(_half, _half),
        _r,
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _r * 0.9));
    final picture = r.endRecording(), image = picture.toImageSync(side, side);
    picture.dispose();
    return image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value, soft = _soft ??= _bake();
    final src = Rect.fromLTWH(0, 0, soft.width.toDouble(), soft.height.toDouble());
    final halo = Paint()..filterQuality = FilterQuality.low, core = Paint();
    for (final m in motes) {
      final ph = (t * m[4] + m[3]) % 1.0;
      final x = (m[0] + 0.04 * math.sin((t + m[3]) * math.pi * 4)) * size.width;
      final y = ((m[1] - ph * 0.25) % 1.0) * size.height;
      final tw = 0.5 + 0.5 * math.sin((t * 10 + m[3] * 6) * math.pi);
      final r = m[2];
      canvas.drawImageRect(soft, src, Rect.fromCircle(center: Offset(x, y), radius: _half * r / _r),
          halo..colorFilter = ColorFilter.mode(color.withValues(alpha: 0.25 + 0.55 * tw), BlendMode.srcIn));
      canvas.drawCircle(Offset(x, y), r * 0.45, core..color = color.withValues(alpha: 0.9 * tw));
    }
  }

  @override
  bool shouldRepaint(covariant _MotePainter old) => old.color != color || old.motes != motes;
}

/// A number that hops and rolls to its new value. With "fewer moving things"
/// it simply changes.
class RollingNumber extends StatefulWidget {
  const RollingNumber(this.value, {super.key, required this.builder, this.from});
  final int value;

  /// Starts rolling from here when first shown.
  final int? from;
  final Widget Function(int value) builder;

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700), value: 1);
  late int _from = widget.from ?? widget.value;
  bool _started = false;

  int get _shown => _from + ((widget.value - _from) * Curves.easeOutCubic.transform(_c.value)).round();

  void _roll() {
    if (MediaQuery.disableAnimationsOf(context) || _from == widget.value) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _roll();
    }
  }

  @override
  void didUpdateWidget(RollingNumber old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    _from = _c.isAnimating ? _from + ((old.value - _from) * Curves.easeOutCubic.transform(_c.value)).round() : old.value;
    _roll();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Transform.scale(scale: 1 + 0.16 * math.sin(math.pi * _c.value), child: widget.builder(_shown)),
      );
}

/// Soft rings of light and a little stardust, once. Draws nothing with
/// "fewer moving things".
class HaloBurst extends StatefulWidget {
  const HaloBurst({super.key, this.color = const Color(0xFFF8E4A8), this.onDone, this.child});
  final Color color;
  final VoidCallback? onDone;
  final Widget? child;

  static const duration = Duration(milliseconds: 1500);

  @override
  State<HaloBurst> createState() => _HaloBurstState();
}

class _HaloBurstState extends State<HaloBurst> with SingleTickerProviderStateMixin {
  // the words of a celebration must stay readable even when the system
  // shortens animations
  late final AnimationController _c = AnimationController(vsync: this, duration: HaloBurst.duration, animationBehavior: AnimationBehavior.preserve);
  bool _started = false, _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_started) return;
    _started = true;
    _c.forward().whenComplete(() => widget.onDone?.call());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _still
      ? widget.child ?? const SizedBox.shrink()
      : CustomPaint(key: const Key('halo-burst'), painter: HaloPainter(_c, widget.color), child: widget.child);
}

class HaloPainter extends CustomPainter {
  HaloPainter(this.t, this.color) : super(repaint: t);
  final Animation<double> t;
  final Color color;

  static const stars = 18;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v <= 0 || v >= 1) return;
    final c = size.center(Offset.zero), reach = math.max(90.0, size.shortestSide * 0.7);
    for (var i = 0; i < 2; i++) {
      final k = ((v - i * 0.16) / 0.75).clamp(0.0, 1.0);
      if (k <= 0 || k >= 1) continue;
      final r = reach * Curves.easeOutCubic.transform(k);
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14 * (1 - k) + 2
            ..color = color.withValues(alpha: 0.7 * (1 - k))
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }
    final e = Curves.easeOutCubic.transform(v);
    const tints = [Color(0xFFF8E4A8), Color(0xFFD9C9F2), Color(0xFFF4D7E5), Color(0xFFD9EBDD)];
    for (var i = 0; i < stars; i++) {
      final a = i * 2.39996, far = reach * (0.55 + 0.45 * ((i * 37) % 10) / 10);
      final at = c + Offset(math.cos(a) * far * e, math.sin(a) * far * e + 26 * v * v);
      _star(canvas, at, (3.5 + (i % 3) * 1.6) * (1 - v), tints[i % tints.length].withValues(alpha: 1 - v * v));
    }
  }

  static void _star(Canvas canvas, Offset at, double r, Color color) {
    final path = Path()..moveTo(at.dx, at.dy - r * 2);
    for (var i = 1; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4, d = i.isEven ? r * 2 : r * 0.7;
      path.lineTo(at.dx + math.cos(a) * d, at.dy + math.sin(a) * d);
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(HaloPainter old) => old.color != color;
}

/// A short moment over the whole screen: a line of thanks, the starlight rolling
/// up, rings and stardust. It takes no touches and leaves by itself. With
/// "fewer moving things" only the words are shown.
void celebrate(BuildContext context, {String? title, int? starlight, Widget Function(int value)? amount, Color color = const Color(0xFFF8E4A8)}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  var gone = false;
  void leave() {
    if (gone) return;
    gone = true;
    entry.remove();
  }

  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: Align(
        alignment: const Alignment(0, -0.35),
        child: HaloBurst(
          color: color,
          onDone: leave,
          child: SizedBox(
            width: 260,
            height: 200,
            child: Center(
              child: title == null
                  ? null
                  : Material(
                      key: const Key('celebration'),
                      color: const Color(0xF2FFF4E8),
                      shape: const StadiumBorder(side: BorderSide(color: Color(0xFFF8E4A8), width: 2)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF5B4636))),
                          if (starlight != null && amount != null) RollingNumber(starlight, from: 0, builder: amount),
                        ]),
                      ),
                    ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
}

/// A few motes of light travel on soft arcs from [from] into their counters.
/// Takes no touches, leaves by itself; nothing moves with "fewer moving things".
void flyStars(BuildContext context, {required Offset from, required List<({Offset at, Color color})> to, bool calm = false}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null || to.isEmpty || calm || MediaQuery.disableAnimationsOf(context)) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned.fill(
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          key: const Key('star-arc'),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          onEnd: () => entry.remove(),
          builder: (_, t, _) => CustomPaint(painter: _ArcPainter(from, to, t)),
        ),
      ),
    ),
  );
  overlay.insert(entry);
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.from, this.to, this.t);
  final Offset from;
  final List<({Offset at, Color color})> to;
  final double t;

  static const _motes = 5;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (n, s) in to.indexed) {
      for (var i = 0; i < _motes; i++) {
        final k = Curves.easeInOut.transform(((t - i * 0.08) / 0.68).clamp(0.0, 1.0));
        if (k <= 0 || k >= 1) continue;
        final bend = Offset.lerp(from, s.at, 0.5)! + Offset((i - 2) * 22.0 + (n - 1) * 14.0, 70);
        final p = Offset.lerp(Offset.lerp(from, bend, k), Offset.lerp(bend, s.at, k), k)!;
        canvas
          ..drawCircle(p, 9, Paint()..color = s.color.withValues(alpha: 0.28))
          ..drawCircle(p, 3.6, Paint()..color = Color.lerp(s.color, const Color(0xFFFFF4E8), 0.55)!);
      }
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.t != t;
}
