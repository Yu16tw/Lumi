import 'dart:async';

import 'package:flutter/material.dart';

import '../data.dart';
import '../widgets/fx.dart';
import '../widgets/sprite.dart';
import '../widgets/ui.dart';
import 'codex.dart';
import 'friend_story.dart';
import '../widgets/study.dart';

enum Mode { turn, expr, pose, anim }

const _modeLabels = {Mode.turn: '轉一圈', Mode.expr: '表情', Mode.pose: '姿勢', Mode.anim: '動畫'};

class DetailScreen extends StatefulWidget {
  final Creature creature;
  const DetailScreen({super.key, required this.creature});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final _fx = GlobalKey<FxLayerState>();
  Mode _mode = Mode.turn;
  int _view = 1;
  String _expr = 'default';
  String _pose = 'idle';
  AnimClip _clip = clips[0];
  double _drag = 0;
  Timer? _spin;
  Timer? _zzz;

  Creature get c => widget.creature;

  /// Counts the hops a friend with a single picture has been asked for; 0 = calm.
  int _joy = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final v in c.moving ? views.keys : const ['three_quarter']) {
      precacheImage(AssetImage(c.view(v)), context);
    }
  }

  @override
  void dispose() {
    _spin?.cancel();
    _zzz?.cancel();
    super.dispose();
  }

  void _toggleSpin() {
    setState(() {
      if (_spin != null) {
        _spin!.cancel();
        _spin = null;
      } else {
        _spin = Timer.periodic(const Duration(milliseconds: 700), (_) {
          setState(() => _view = (_view + 1) % views.length);
        });
      }
    });
  }

  void _setMode(Mode m) {
    _spin?.cancel();
    _spin = null;
    setState(() => _mode = m);
    _syncZzz();
  }

  void _syncZzz() {
    _zzz?.cancel();
    _zzz = null;
    final sleeping = (_mode == Mode.anim && _clip.id == 'sleep') || (_mode == Mode.pose && _pose == 'sleep');
    if (sleeping) {
      _zzz = Timer.periodic(const Duration(milliseconds: 1800), (_) => _zzzBurst());
      WidgetsBinding.instance.addPostFrameCallback((_) => _zzzBurst());
    }
  }

  final _viewerKey = GlobalKey();

  void _zzzBurst() {
    final box = _viewerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !mounted) return;
    final p = box.localToGlobal(Offset(box.size.width * 0.66, box.size.height * 0.3));
    _fx.currentState?.burst(p, kind: 'sleep', scale: 1.1);
  }

  Widget _viewerContent(double size) {
    if (!c.moving) return SpriteAnimation(key: ValueKey('still$_joy'), frames: [c.still], fps: 10, loop: _joy == 0, lively: _joy > 0, width: size, height: size, onDone: () => setState(() => _joy = 0));
    switch (_mode) {
      case Mode.turn:
        return Image.asset(c.view(views.keys.elementAt(_view)),
            key: ValueKey('v$_view'), width: size, height: size, gaplessPlayback: true);
      case Mode.expr:
        return Image.asset(c.expr(_expr), key: ValueKey('e$_expr'), width: size, height: size);
      case Mode.pose:
        return Image.asset(c.pose(_pose), key: ValueKey('p$_pose'), width: size, height: size);
      case Mode.anim:
        return SpriteAnimation(
          key: ValueKey('a${_clip.id}'),
          frames: c.frames(_clip),
          fps: _clip.fps,
          width: size,
          height: size,
        );
    }
  }

  Widget _controls() {
    switch (_mode) {
      case Mode.turn:
        return Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: [
          for (var i = 0; i < views.length; i++)
            _Pill(
              label: views.values.elementAt(i),
              on: _view == i,
              color: c.deep,
              onTap: () => setState(() => _view = i),
            ),
          _Pill(label: _spin == null ? '自動轉' : '停止', on: _spin != null, color: c.deep, onTap: _toggleSpin),
        ]);
      case Mode.expr:
        return SizedBox(
          height: 84,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final e in c.expressions)
                GestureDetector(
                  onTap: () => setState(() => _expr = e),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    width: 70,
                    decoration: BoxDecoration(
                      color: _expr == e ? c.main.withValues(alpha: 0.45) : Wood.paper.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: _expr == e ? c.deep : Colors.white, width: 2),
                    ),
                    child: Column(children: [
                      Expanded(child: Padding(padding: const EdgeInsets.all(3), child: Image.asset(c.expr(e)))),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(expressionLabels[e] ?? e,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Lumi.inkSoft)),
                      ),
                    ]),
                  ),
                ),
            ],
          ),
        );
      case Mode.pose:
        return Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
          for (final p in poses.entries)
            _Pill(
              label: p.value,
              on: _pose == p.key,
              color: c.deep,
              onTap: () {
                setState(() => _pose = p.key);
                _syncZzz();
              },
            ),
        ]);
      case Mode.anim:
        return Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
          for (final a in clips)
            _Pill(
              label: a.label,
              on: _clip.id == a.id,
              color: c.deep,
              onTap: () {
                setState(() => _clip = a);
                _syncZzz();
              },
            ),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final viewer = (w - 32).clamp(200.0, 520.0);
    return Scaffold(
      body: SkyBackdrop(
        tint: c.main,
        child: Stack(children: [
          const AmbientMotes(count: 14, color: Colors.white),
          SafeArea(
            child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 0),
                child: Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 10),
                  ClipOval(
                    child: Container(
                      color: Colors.white,
                      width: 46,
                      height: 46,
                      child: Image.asset(c.avatar, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${c.zh}  ${c.name}',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Lumi.ink)),
                      Text(c.title,
                          style: const TextStyle(fontSize: 13, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              // viewer
              Center(
                child: GestureDetector(
                  key: _viewerKey,
                  onTapDown: (d) {
                    _fx.currentState?.burst(d.globalPosition, scale: 1.3);
                    if (!c.moving) setState(() => _joy++);
                  },
                  onHorizontalDragUpdate: c.moving && _mode == Mode.turn
                      ? (d) {
                          _drag += d.delta.dx;
                          if (_drag.abs() > 46) {
                            setState(() => _view = (_view + (_drag > 0 ? -1 : 1)) % views.length);
                            _drag = 0;
                          }
                        }
                      : null,
                  child: SizedBox(
                    width: viewer,
                    height: viewer,
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned(
                        bottom: viewer * 0.06,
                        child: Container(
                          width: viewer * 0.62,
                          height: viewer * 0.12,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(viewer),
                            gradient: RadialGradient(colors: [
                              Colors.white.withValues(alpha: 0.75),
                              Colors.white.withValues(alpha: 0.0),
                            ]),
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: _viewerContent(viewer),
                      ),
                    ]),
                  ),
                ),
              ),
              if (!c.moving)
                const Padding(
                  key: Key('still-note'),
                  padding: EdgeInsets.symmetric(horizontal: 24),
                  child: Text('點一下，牠會開心地跳起來。轉身、表情和更多動作正在製作，之後更新就會出現。',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, height: 1.5, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                ),
              if (c.moving && _mode == Mode.turn)
                const Center(
                  child: Text('左右滑動可以轉身',
                      style: TextStyle(fontSize: 12, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                ),
              const SizedBox(height: 10),
              if (c.moving) Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  for (final m in Mode.values)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: PuffyButton(
                          label: _modeLabels[m]!,
                          height: 44,
                          color: c.deep,
                          selected: _mode == m,
                          onTap: () => _setMode(m),
                        ),
                      ),
                    ),
                ]),
              ),
              if (c.moving) ...[const SizedBox(height: 12), _controls()],
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('屬性', style: TextStyle(fontWeight: FontWeight.w800, color: c.deep)),
                      const SizedBox(width: 8),
                      Chip2(c.element, color: c.deep),
                    ]),
                    const SizedBox(height: 12),
                    Text(c.story,
                        style: const TextStyle(fontSize: 15, height: 1.65, color: Lumi.ink, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 14),
                    Text('個性', style: TextStyle(fontWeight: FontWeight.w800, color: c.deep)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 8, children: [for (final t in c.traits) Chip2(t, color: c.deep)]),
                    const SizedBox(height: 14),
                    Text('喜歡', style: TextStyle(fontWeight: FontWeight.w800, color: c.deep)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 8, children: [for (final t in c.likes) Chip2(t, color: c.main)]),
                    const SizedBox(height: 14),
                    Text('配色', style: TextStyle(fontWeight: FontWeight.w800, color: c.deep)),
                    const SizedBox(height: 8),
                    Row(children: [
                      for (final col in [c.light, c.main, c.deep])
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: col,
                            shape: BoxShape.circle,
                            border: Border.all(color: Wood.line, width: 3),
                            boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6)],
                          ),
                        ),
                    ]),
                  ]),
                ),
              ),
              // friends with written stories (friends_lore_v2.json) tell them here
              FriendLorePanel(id: c.id, margin: const EdgeInsets.fromLTRB(16, 16, 16, 0)),
            ]),
          ),
          Positioned.fill(child: FxLayer(key: _fx)),
        ]),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool on;
  final Color color;
  final VoidCallback onTap;
  const _Pill({required this.label, required this.on, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? color : Wood.paper.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Wood.line, width: 2),
          boxShadow: [BoxShadow(color: color.withValues(alpha: on ? 0.35 : 0.08), blurRadius: 8, offset: const Offset(0, 3))],
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w800, color: on ? Colors.white : Color.lerp(color, Lumi.ink, 0.4))),
      ),
    );
  }
}
