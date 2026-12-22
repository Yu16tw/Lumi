import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/cues.dart';
import '../core/economy/live.dart';
import '../core/economy/rules.dart';
import '../data.dart';
import 'res_ui.dart';
import 'study.dart';

/// Base of the one-minute games: a card that explains, one calm minute, a card
/// that says thank you. There is nothing to lose: leaving early ends the round
/// like any other and brings its reward.
abstract class MinigameScreen extends StatefulWidget {
  final IslandLife life;

  /// Fixed in tests.
  final math.Random? rng;
  final double? seconds;
  const MinigameScreen({super.key, required this.life, this.rng, this.seconds});
}

enum RoundPhase { intro, playing, done }

abstract class MinigameState<W extends MinigameScreen> extends State<W> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  RoundPhase phase = RoundPhase.intro;
  RoundReward? _reward;
  bool _record = false, _paying = false;
  ({int plays, int best, int today})? _history;

  /// Seconds since the screen opened, for gentle idle motion.
  double clock = 0;
  final List<Spark> sparks = [];
  final repaint = ValueNotifier<int>(0);

  // ---- what a game has to provide
  Minigame get game;
  IconData get icon;
  Color get accent;
  String get how;
  double get left;
  double get length;
  bool get over;
  int get score;
  int get special;
  String get scoreName;
  String get specialName;
  void begin(math.Random rng);
  void step(double dt);
  Widget stage(Size size);

  bool get calm => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    begin(widget.rng ?? math.Random());
    _ticker.start();
    unawaited(_readHistory());
  }

  Future<void> _readHistory() async {
    final h = await widget.life.repo.minigameRecord(game);
    if (mounted) setState(() => _history = h);
  }

  @override
  void dispose() {
    _ticker.dispose();
    repaint.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    // a pause of the app or a hiccup never eats the minute
    final dt = math.min(0.1, (now - _last).inMicroseconds / 1e6);
    _last = now;
    clock += dt;
    for (final s in sparks) {
      s.age += dt;
    }
    sparks.removeWhere((s) => s.age > Spark.life);
    if (phase == RoundPhase.playing) {
      final before = left.ceil();
      step(dt);
      if (over) {
        unawaited(finish());
      } else if (left.ceil() != before) {
        setState(() {});
      }
    }
    repaint.value++;
  }

  void sparkle(Offset at, Color color, [int n = 8]) {
    if (calm) n = math.min(n, 3);
    final r = math.Random();
    for (var i = 0; i < n; i++) {
      final a = r.nextDouble() * 2 * math.pi, v = 30 + r.nextDouble() * 70;
      sparks.add(Spark(at, Offset(math.cos(a) * v, math.sin(a) * v - 20), color, 2 + r.nextDouble() * 3));
    }
  }

  void start() {
    cue(Cue.openSheet);
    if (phase == RoundPhase.done) begin(widget.rng ?? math.Random());
    setState(() => phase = RoundPhase.playing);
  }

  @protected
  Future<void> finish() async {
    if (phase != RoundPhase.playing || _paying) return;
    _paying = true;
    setState(() => phase = RoundPhase.done);
    try {
      final r = await widget.life.act((e) => e.finishMinigame(game, score, special));
      cue(Cue.deliver);
      if (mounted) {
        setState(() {
          _reward = r.reward;
          _record = r.record;
        });
        await _readHistory();
        if (mounted) await showLevelUp(context, widget.life);
      }
    } finally {
      _paying = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: phase != RoundPhase.playing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(finish());
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF3A3566),
          body: LayoutBuilder(
            builder: (context, box) => Stack(fit: StackFit.expand, children: [
              stage(box.biggest),
              SafeArea(child: Column(children: [_top(), const Spacer(), if (phase == RoundPhase.playing) _leave()])),
              if (phase != RoundPhase.playing) Center(child: SafeArea(child: _card(box.maxHeight))),
            ]),
          ),
        ),
      );

  Widget _top() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          Material(
            color: Wood.paper.withValues(alpha: 0.85),
            shape: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
            child: InkWell(
              key: const Key('minigame-back'),
              customBorder: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.arrow_back_rounded, color: Lumi.inkSoft)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 7, 14, 9),
              decoration: BoxDecoration(color: Wood.paper.withValues(alpha: 0.86), borderRadius: BorderRadius.circular(6)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text('$scoreName $score　$specialName $special',
                        key: const Key('minigame-score'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Lumi.ink)),
                  ),
                  Text('${left.ceil()} 秒', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Lumi.inkSoft)),
                ]),
                const SizedBox(height: 5),
                SoftBar(length <= 0 ? 0 : left / length, height: 6, color: accent),
              ]),
            ),
          ),
        ]),
      );

  Widget _leave() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextButton(
          key: const Key('minigame-leave'),
          style: TextButton.styleFrom(backgroundColor: Wood.paper.withValues(alpha: 0.7), foregroundColor: Lumi.inkSoft),
          onPressed: finish,
          child: const Text('先到這裡就好', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      );

  Widget _card(double height) {
    final done = phase == RoundPhase.done;
    final h = _history, r = _reward;
    const soft = TextStyle(fontSize: 13, height: 1.55, color: Lumi.inkSoft);
    return Container(
      key: Key(done ? 'minigame-result' : 'minigame-intro'),
      margin: const EdgeInsets.symmetric(horizontal: 26),
      constraints: BoxConstraints(maxHeight: height * 0.78, maxWidth: 420),
      decoration: BoxDecoration(
        color: Lumi.cream.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 26, offset: Offset(0, 10))],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 46, color: accent),
          const SizedBox(height: 8),
          Text(done ? (_record ? '新的最佳紀錄！' : '好舒服的一分鐘') : minigameNames[game]!,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Lumi.ink)),
          const SizedBox(height: 8),
          if (!done) Text(how, textAlign: TextAlign.center, style: soft),
          if (done) ...[
            Text('$scoreName $score・$specialName $special', textAlign: TextAlign.center, style: soft),
            const SizedBox(height: 12),
            if (r == null)
              const SizedBox(height: 28, width: 28, child: CircularProgressIndicator(strokeWidth: 3))
            else
              Container(
                key: const Key('minigame-reward'),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(color: Wood.paper, borderRadius: BorderRadius.circular(6)),
                child: Column(children: [
                  BundleRow(r.bundle, size: 16),
                  if (r.petals > 0) ...[const SizedBox(height: 6), PetalAmount(r.petals)],
                ]),
              ),
          ],
          const SizedBox(height: 10),
          if (h != null)
            Text(
                (h.today < kBigRewards ? '今天還有 ${kBigRewards - h.today} 次大份獎勵' : '今天的大份獎勵都收下了，想玩多久都可以，之後是小份的')
                    + (h.best > 0 ? '\n最佳紀錄 ${h.best}' : ''),
                textAlign: TextAlign.center,
                style: soft),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
            OutlinedButton(
              key: const Key('minigame-home'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('回空島'),
            ),
            FilledButton(
              key: const Key('minigame-start'),
              style: FilledButton.styleFrom(backgroundColor: accent),
              onPressed: done && r == null ? null : start,
              child: Text(done ? '再玩一次' : '開始', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ]),
        ]),
      ),
    );
  }
}

class Spark {
  static const life = 0.9;
  final Offset at, v;
  final Color color;
  final double size;
  double age = 0;
  Spark(this.at, this.v, this.color, this.size);

  void paint(Canvas c) {
    final t = age / life;
    c.drawCircle(at + v * age + Offset(0, 40 * age * age), size * (1 - t), Paint()..color = color.withValues(alpha: 1 - t));
  }
}

/// "月光花瓣 ×2"
class PetalAmount extends StatelessWidget {
  final int amount;
  final int? need;
  const PetalAmount(this.amount, {super.key, this.need});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.local_florist_rounded, size: 18, color: Color(0xFF8FA8E8)),
        const SizedBox(width: 4),
        Flexible(
          child: Text('月光花瓣 ${need == null ? '×$amount' : '$amount/$need'}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Lumi.ink)),
        ),
      ]);
}
