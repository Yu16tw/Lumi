import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/cozy/fishing_repo.dart';
import '../core/cues.dart';
import '../core/economy/live.dart';
import '../core/economy/rules.dart';
import '../core/star_fishing.dart';
import '../data.dart';
import '../widgets/minigame_frame.dart' show Spark, paintStudyFrame;
import '../widgets/res_ui.dart';
import '../widgets/study.dart';

/// Thirty frames a second are plenty for drifting clouds.
const kFishingFrame = Duration(milliseconds: 33);

/// A lit star stops twinkling after this long, so a phone left on the table
/// draws nothing while the star waits.
const kStarRest = 8.0;

enum _Stage { intro, fishing, done }

/// 雲海釣星星: no time bar and no way to miss. Leaving at any moment brings
/// home whatever is in the basket.
class StarFishingScreen extends StatefulWidget {
  final IslandLife life;

  /// Fixed in tests.
  final math.Random? rng;
  final List<Bottle>? bottles;
  const StarFishingScreen({super.key, required this.life, this.rng, this.bottles});

  @override
  State<StarFishingScreen> createState() => StarFishingState();
}

@visibleForTesting
class StarFishingState extends State<StarFishingScreen> with WidgetsBindingObserver {
  static const _accent = Color(0xFF6D7FB8);

  late FishingRound round;
  var _stage = _Stage.intro;
  Timer? _timer;
  bool _awake = true;
  Basket? _basket;
  List<Bottle> _bottles = const [];
  Set<String> _found = const {};
  int _bigLeft = kBigRewards;

  /// Seconds of fishing, for gentle idle motion.
  double clock = 0;
  final List<Spark> sparks = [];
  final repaint = ValueNotifier<int>(0);

  bool get calm => MediaQuery.disableAnimationsOf(context);

  /// Whether frames are being drawn right now.
  @visibleForTesting
  bool get moving => _timer != null;

  @override
  void initState() {
    super.initState();
    round = FishingRound(widget.rng ?? math.Random());
    WidgetsBinding.instance.addObserver(this);
    unawaited(_read());
  }

  Future<void> _read() async {
    final bottles = widget.bottles ?? await loadBottles();
    final found = await foundBottles(widget.life.repo.db);
    final record = await widget.life.repo.minigameRecord(Minigame.starfishing);
    if (!mounted) return;
    setState(() {
      _bottles = bottles;
      _found = found;
      _bigLeft = math.max(0, kBigRewards - record.today);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _awake = state == AppLifecycleState.resumed;
    // really gone to the background: the basket is brought home now
    if ((state == AppLifecycleState.paused || state == AppLifecycleState.hidden) && round.caught > 0) unawaited(finish());
    _run();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    repaint.dispose();
    super.dispose();
  }

  /// Starts or stops the frame timer to match what there is to see.
  void _run() {
    final resting = round.phase == FishingPhase.lit && (calm || round.litFor >= kStarRest) && sparks.isEmpty;
    if (_stage == _Stage.fishing && _awake && !resting) {
      _timer ??= Timer.periodic(kFishingFrame, (_) => _tick());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _tick() {
    final dt = kFishingFrame.inMicroseconds / 1e6;
    final before = round.phase;
    clock += dt;
    round.update(dt);
    for (final s in sparks) {
      s.age += dt;
    }
    sparks.removeWhere((s) => s.age > Spark.life);
    if (before != round.phase) {
      cue(Cue.select);
      setState(() {});
      repaint.value++;
    } else if (!calm) {
      repaint.value++;
    }
    _run();
  }

  void start() {
    if (_stage == _Stage.done) round = FishingRound(widget.rng ?? math.Random());
    cue(Cue.feedToss);
    sparks.clear();
    setState(() {
      _basket = null;
      _stage = _Stage.fishing;
    });
    _run();
  }

  /// A touch anywhere on the sea.
  void touch(Size size) {
    if (_stage != _Stage.fishing || !round.pull()) return;
    cue(round.full ? Cue.constellation : Cue.catchStar);
    final at = starAt(size);
    final r = math.Random(round.caught);
    for (var i = 0; i < (calm ? 0 : 10); i++) {
      final a = r.nextDouble() * 2 * math.pi, v = 30 + r.nextDouble() * 70;
      sparks.add(Spark(at, Offset(math.cos(a) * v, math.sin(a) * v - 20), const Color(0xFFFFE9A8), 2 + r.nextDouble() * 3));
    }
    setState(() {});
    repaint.value++;
    if (round.full) {
      unawaited(finish());
    } else {
      _run();
    }
  }

  static Offset starAt(Size size) => Offset(size.width * 0.5, size.height * 0.68);

  /// Brings the basket home, once.
  Future<void> finish() async {
    if (_stage != _Stage.fishing) return;
    final stars = round.caught;
    setState(() => _stage = _Stage.done);
    _run();
    final bottles = _bottles.isNotEmpty ? _bottles : widget.bottles ?? await loadBottles();
    final basket = await widget.life.act((e) => finishFishing(e, stars, bottles));
    cue(Cue.deliver);
    await _read();
    if (!mounted) return;
    setState(() => _basket = basket);
    await showLevelUp(context, widget.life);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _stage != _Stage.fishing || round.caught == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(finish());
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF3A3566),
          body: LayoutBuilder(builder: (context, box) {
            final size = box.biggest;
            return Stack(fit: StackFit.expand, children: [
              Listener(
                key: const Key('fishing-stage'),
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => touch(size),
                child: RepaintBoundary(child: CustomPaint(painter: _SeaPainter(this), size: Size.infinite)),
              ),
              SafeArea(child: Column(children: [_top(), const Spacer(), if (_stage == _Stage.fishing) _bottom()])),
              if (_stage != _Stage.fishing) Center(child: SafeArea(child: _card(size.height))),
            ]);
          }),
        ),
      );

  Widget _top() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          Material(
            color: Wood.paper.withValues(alpha: 0.85),
            shape: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
            child: InkWell(
              key: const Key('fishing-back'),
              customBorder: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.arrow_back_rounded, color: Lumi.inkSoft)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
              decoration: studyPaper(color: Wood.paper.withValues(alpha: 0.9), edge: Wood.line, cut: 8, inner: false, lift: 0.5),
              child: Text('籃子裡的星星 ${round.caught}／$kBasketSize',
                  key: const Key('fishing-count'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Lumi.ink)),
            ),
          ),
        ]),
      );

  Widget _bottom() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: studyPaper(color: Wood.paper.withValues(alpha: 0.92), edge: Wood.line, cut: 8, inner: false, lift: 0.4),
              child: Text(
                round.phase == FishingPhase.lit ? '星星亮起來了，想收的時候點一下。' : '釣線垂在雲裡，慢慢等。',
                key: const Key('fishing-hint'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Lumi.ink, fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('fishing-leave'),
            style: TextButton.styleFrom(backgroundColor: Wood.paper.withValues(alpha: 0.92), foregroundColor: Lumi.inkSoft),
            onPressed: round.caught == 0 ? () => Navigator.of(context).maybePop() : finish,
            child: const Text('先到這裡就好', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      );

  Widget _card(double height) {
    final done = _stage == _Stage.done;
    final b = _basket;
    const soft = TextStyle(fontSize: 13, height: 1.55, color: Lumi.inkSoft);
    return Container(
      key: Key(done ? 'fishing-result' : 'fishing-intro'),
      margin: const EdgeInsets.symmetric(horizontal: 26),
      constraints: BoxConstraints(maxHeight: height * 0.76, maxWidth: 420),
      decoration: studyPaper(color: Lumi.cream.withValues(alpha: 0.98), cut: 14, lift: 2.4),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.star_rounded, size: 40, color: _accent),
          const SizedBox(height: 6),
          Text(done ? '帶著星星回家' : minigameNames[Minigame.starfishing]!,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Lumi.ink)),
          const SizedBox(height: 8),
          if (!done) const Text('把釣線垂進雲海，等星星亮起來。它會一直等你，什麼時候收都可以。', textAlign: TextAlign.center, style: soft),
          if (done) ...[
            Text('籃子裡有 ${round.caught} 顆星星', textAlign: TextAlign.center, style: soft),
            const SizedBox(height: 12),
            if (b == null)
              const SizedBox(height: 28, width: 28, child: CircularProgressIndicator(strokeWidth: 3))
            else ...[
              Container(key: const Key('fishing-reward'), child: BundleRow(b.bundle, size: 16)),
              for (final i in b.trinkets) ...[
                const SizedBox(height: 8),
                Text('雲海送來「${i.nameZh}」，已經收好了。', textAlign: TextAlign.center, style: soft),
              ],
              if (b.bottle != null) ...[const SizedBox(height: 10), _note(b.bottle!)],
            ],
          ],
          const SizedBox(height: 10),
          Text(_bigLeft > 0 ? '今天還有 $_bigLeft 籃大份的星光' : '之後是小份的星光，想釣多久都可以', textAlign: TextAlign.center, style: soft),
          if (_found.isNotEmpty)
            TextButton.icon(
              key: const Key('fishing-bottles'),
              onPressed: _showBottles,
              icon: const Icon(Icons.mail_outline_rounded, size: 18),
              label: Text('漂流瓶 ${_found.length}／${_bottles.length}'),
            ),
          const SizedBox(height: 10),
          Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
            OutlinedButton(key: const Key('fishing-home'), onPressed: () => Navigator.of(context).pop(), child: const Text('回空島')),
            FilledButton(
              key: const Key('fishing-start'),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              onPressed: done && b == null ? null : start,
              child: Text(done ? '再釣一籃' : '垂下釣線', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _note(Bottle bottle) => Container(
        key: ValueKey(bottle.id),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: studyPaper(color: Wood.paper, edge: Wood.line, cut: 8, inner: false, lift: 0.3),
        child: Text(bottle.text, style: const TextStyle(fontSize: 13.5, height: 1.6, color: Lumi.ink)),
      );

  void _showBottles() {
    final mine = [for (final b in _bottles) if (_found.contains(b.id)) b];
    cue(Cue.openSheet);
    unawaited(showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Lumi.cream,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: ListView.separated(
            key: const Key('fishing-bottle-list'),
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            itemCount: mine.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _note(mine[i]),
          ),
        ),
      ),
    ));
  }
}

class _SeaPainter extends CustomPainter {
  final StarFishingState s;
  _SeaPainter(this.s) : super(repaint: s.repaint);

  /// Fixed background stars: x, y, radius.
  static final List<(double, double, double)> _small = () {
    final r = math.Random(21);
    return List.generate(60, (_) => (r.nextDouble(), r.nextDouble(), 0.6 + r.nextDouble() * 1.3));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, t = s.calm ? 0.0 : s.clock;
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter,
              const [Color(0xFF2A2852), Color(0xFF57509A), Color(0xFFB79BD6), Color(0xFFD8E7F5)], const [0, 0.4, 0.62, 1]));
    for (final (x, y, r) in _small) {
      canvas.drawCircle(Offset(x * w, y * h * 0.45), r, Paint()..color = Colors.white.withValues(alpha: 0.65));
    }
    final fishing = s._stage == _Stage.fishing;
    final star = StarFishingState.starAt(size);
    if (fishing) {
      // the line, from the top right down into the clouds
      final top = Offset(w * 0.86, h * 0.2);
      final sway = 4 * math.sin(t * 1.1);
      canvas.drawPath(
          Path()
            ..moveTo(top.dx, top.dy)
            ..quadraticBezierTo(star.dx + w * 0.12 + sway, h * 0.34, star.dx, star.dy - 18),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = Lumi.cream.withValues(alpha: 0.85));
      canvas.drawCircle(top, 5, Paint()..color = Wood.brass);
    }
    for (final (row, y, color) in [(0, 0.66, const Color(0xCCD9C9F2)), (1, 0.75, const Color(0xE6F4D7E5)), (2, 0.86, const Color(0xF2FFF4E8))]) {
      final paint = Paint()..color = color;
      for (var i = 0; i < 7; i++) {
        final x = w * i / 6 + 8 * math.sin(t * 0.35 + i + row * 2);
        canvas.drawCircle(Offset(x, h * y + 24 + 4 * math.sin(t * 0.6 + i * 1.7)), w * (0.11 + 0.02 * ((i + row) % 3)), paint);
      }
      canvas.drawRect(Rect.fromLTRB(0, h * y + 30, w, h), paint);
    }
    if (fishing) {
      final lit = s.round.phase == FishingPhase.lit;
      if (lit) {
        final k = 1 + (s.calm ? 0.0 : 0.08 * math.sin(s.round.litFor * 3));
        canvas.drawCircle(star, 44 * k, Paint()..shader = ui.Gradient.radial(star, 44 * k, const [Color(0xDDFFF3C4), Color(0x00FFE9A8)]));
        _star(canvas, star, 20 * k, const Color(0xFFFFE9A8));
      } else {
        canvas.drawCircle(star, 9, Paint()..color = Lumi.cream.withValues(alpha: 0.7));
      }
    }
    for (final p in s.sparks) {
      p.paint(canvas);
    }
    paintStudyFrame(canvas, size);
  }

  void _star(Canvas canvas, Offset c, double r, Color color) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5, d = i.isEven ? r : r * 0.48;
      final p = c + Offset(math.cos(a), math.sin(a)) * d;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SeaPainter old) => true;
}
