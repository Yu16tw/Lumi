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

  const SpriteAnimation({
    super.key,
    required this.frames,
    required this.fps,
    this.loop = true,
    this.onDone,
    this.width,
    this.height,
    this.startFrame = 0,
  });

  @override
  State<SpriteAnimation> createState() => _SpriteAnimationState();
}

class _SpriteAnimationState extends State<SpriteAnimation> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  int _frame = 0;
  bool _done = false;
  bool _cached = false, _still = false;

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      widget.frames[_frame],
      width: widget.width,
      height: widget.height,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    );
  }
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
        onDone: () => setState(() => _clip = clips[0]),
      ),
    );
  }
}
