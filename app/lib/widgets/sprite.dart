import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data.dart';

/// Plays a pre-rendered frame sequence (transparent WebP frames).
class SpriteAnimation extends StatefulWidget {
  final List<String> frames;
  final double fps;
  final bool loop;
  final VoidCallback? onDone;
  final double? width;
  final double? height;
  final int startFrame;

  /// A joyful clip. Only matters for a friend that still has one single picture:
  /// it then hops instead of just breathing.
  final bool lively;

  const SpriteAnimation({
    super.key,
    required this.frames,
    required this.fps,
    this.loop = true,
    this.onDone,
    this.width,
    this.height,
    this.startFrame = 0,
    this.lively = false,
  });

  @override
  State<SpriteAnimation> createState() => _SpriteAnimationState();
}

class _SpriteAnimationState extends State<SpriteAnimation> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  int _frame = 0;
  bool _done = false;
  bool _cached = false, _still = false;

  /// Seconds since the clip began, for a friend with one single picture. A
  /// notifier, so that each frame only moves the picture and builds nothing else.
  final _time = ValueNotifier<double>(0);
  static const _hop = 0.85;

  @override
  void initState() {
    super.initState();
    _frame = widget.startFrame % widget.frames.length;
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (!_cached) {
      _cached = true;
      for (final f in widget.frames) {
        precacheImage(AssetImage(f), context);
      }
    }
  }

  @override
  void didUpdateWidget(covariant SpriteAnimation old) {
    super.didUpdateWidget(old);
    if (old.frames.first != widget.frames.first) {
      _frame = 0;
      _done = false;
      _cached = false;
      _ticker.stop();
      _ticker.start();
      didChangeDependencies();
    }
  }

  void _tick(Duration t) {
    final n = widget.frames.length;
    if (n == 1) {
      if (widget.loop && _still) return;
      final now = t.inMicroseconds / 1e6;
      if (!widget.loop && now >= _hop && !_done) {
        _done = true;
        widget.onDone?.call();
      }
      _time.value = now + widget.startFrame * 0.21;
      return;
    }
    // comfort setting: endless loops rest, what was asked for still plays
    if (widget.loop && _still) return;
    final raw = widget.startFrame + (t.inMicroseconds * widget.fps / 1e6).floor();
    int f;
    if (widget.loop) {
      f = raw % n;
    } else {
      f = raw.clamp(0, n - 1);
      if (raw >= n && !_done) {
        _done = true;
        widget.onDone?.call();
      }
    }
    if (f != _frame && mounted) setState(() => _frame = f);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  Widget _portrait() {
    return LayoutBuilder(
      builder: (context, box) {
        final h = widget.height ?? (box.maxHeight.isFinite ? box.maxHeight : 160.0);
        return ValueListenableBuilder<double>(
          valueListenable: _time,
          child: Image.asset(widget.frames.first,
              width: widget.width, height: widget.height, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium),
          builder: (context, time, picture) {
            final m = _still && widget.loop ? (up: 0.0, stretch: 1.0, tilt: 0.0) : portraitMotion(time, lively: widget.lively, hop: _hop);
            return Transform(
              alignment: const Alignment(0, 0.9),
              transform: Matrix4.identity()
                ..translateByDouble(0, -m.up * h, 0, 1)
                ..rotateZ(m.tilt)
                ..scaleByDouble(2 - m.stretch, m.stretch, 1, 1),
              child: picture,
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: widget.frames.length == 1
            ? _portrait()
            : Image.asset(
                widget.frames[_frame],
                width: widget.width,
                height: widget.height,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
              ),
      );
}

/// How a friend with a single picture moves: height above the ground (0-1), stretch
/// and tilt. Breathing when calm, a springy hop when happy.
({double up, double stretch, double tilt}) portraitMotion(double seconds, {required bool lively, double hop = 0.85}) {
  if (!lively) {
    return (up: 0, stretch: 1 + 0.014 * math.sin(seconds * 2.1), tilt: 0.012 * math.sin(seconds * 1.05));
  }
  final p = (seconds % hop) / hop;
  final air = math.sin(math.pi * ((p - 0.18) / 0.64).clamp(0.0, 1.0));
  // crouch before the jump, stretch in the air, soft landing
  final squash = p < 0.18 ? math.sin(p / 0.18 * math.pi) : (p > 0.82 ? math.sin((p - 0.82) / 0.18 * math.pi) : 0.0);
  return (up: 0.13 * air, stretch: 1 + 0.05 * air - 0.09 * squash, tilt: 0.05 * math.sin(p * 2 * math.pi));
}

/// A creature that idles and does a happy hop when tapped.
class LivingCreature extends StatefulWidget {
  final Creature creature;
  final double size;
  final int phase;
  final VoidCallback? onLongPress;
  final ValueChanged<Offset>? onHappy;

  const LivingCreature({
    super.key,
    required this.creature,
    required this.size,
    this.phase = 0,
    this.onLongPress,
    this.onHappy,
  });

  @override
  State<LivingCreature> createState() => _LivingCreatureState();
}

class _LivingCreatureState extends State<LivingCreature> {
  AnimClip _clip = clips[0];

  void _hop(TapDownDetails d) {
    if (_clip.id == 'happy') return;
    setState(() => _clip = clips[1]);
    widget.onHappy?.call(d.globalPosition);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.creature;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: _hop,
      onLongPress: widget.onLongPress,
      child: SpriteAnimation(
        key: ValueKey(_clip.id),
        frames: c.frames(_clip),
        fps: _clip.fps,
        loop: _clip.id == 'idle',
        startFrame: _clip.id == 'idle' ? widget.phase : 0,
        width: widget.size,
        height: widget.size,
        lively: _clip.id == 'happy',
        onDone: () => setState(() => _clip = clips[0]),
      ),
    );
  }
}
