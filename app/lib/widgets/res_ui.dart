import 'fx.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/economy/live.dart';
import '../core/economy/rules.dart';
import '../data.dart';
import 'study.dart';

const resColors = <Res, Color>{
  Res.starlight: Color(0xFFF2C14E),
  Res.dew: Color(0xFF74C3E6),
  Res.cloud: Color(0xFFBBA8E4),
  Res.shard: Color(0xFFB07FE8),
};

/// Colours and pictures of the ten friends (docs/CREATURES.md).
const friendColors = <String, Color>{
  'lumia': Color(0xFFD9A878),
  'puffy': Color(0xFF9DBDE0),
  'fiona': Color(0xFFF2B27C),
  'noah': Color(0xFF8FA9D8),
  'milulu': Color(0xFFBDA4E8),
  'yulian': Color(0xFFC3A6E6),
  'nimo': Color(0xFF9CD3C5),
  'vera': Color(0xFFB4ACD0),
  'doris': Color(0xFFDE9CBC),
  'chichiro': Color(0xFF9CC0AC),
};

/// Draws one resource symbol. Used by the HUD and by the island itself, so a
/// glowing find on the grass looks like the counter it flies to.
void paintRes(Canvas c, Res r, Offset at, double s) {
  final col = resColors[r]!;
  final fill = Paint()..color = col;
  final edge = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = s * 0.10
    ..strokeJoin = StrokeJoin.round;
  switch (r) {
    case Res.starlight:
      final p = Path();
      for (var i = 0; i < 10; i++) {
        final a = -math.pi / 2 + i * math.pi / 5, q = i.isEven ? 0.52 * s : 0.25 * s;
        final o = at + Offset(math.cos(a) * q, math.sin(a) * q);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      p.close();
      c
        ..drawPath(p, edge)
        ..drawPath(p, fill);
    case Res.dew:
      final p = Path()
        ..moveTo(at.dx, at.dy - 0.52 * s)
        ..cubicTo(at.dx + 0.14 * s, at.dy - 0.22 * s, at.dx + 0.38 * s, at.dy - 0.02 * s, at.dx + 0.36 * s, at.dy + 0.18 * s)
        ..arcToPoint(Offset(at.dx - 0.36 * s, at.dy + 0.18 * s), radius: Radius.circular(0.36 * s))
        ..cubicTo(at.dx - 0.38 * s, at.dy - 0.02 * s, at.dx - 0.14 * s, at.dy - 0.22 * s, at.dx, at.dy - 0.52 * s)
        ..close();
      c
        ..drawPath(p, edge)
        ..drawPath(p, fill)
        ..drawCircle(at + Offset(-0.12 * s, 0.16 * s), 0.09 * s, Paint()..color = Colors.white.withValues(alpha: 0.85));
    case Res.cloud:
      final p = Path()
        ..addOval(Rect.fromCircle(center: at + Offset(-0.24 * s, 0.10 * s), radius: 0.22 * s))
        ..addOval(Rect.fromCircle(center: at + Offset(0.02 * s, -0.08 * s), radius: 0.29 * s))
        ..addOval(Rect.fromCircle(center: at + Offset(0.28 * s, 0.10 * s), radius: 0.21 * s))
        ..addRRect(RRect.fromLTRBR(at.dx - 0.44 * s, at.dy + 0.06 * s, at.dx + 0.48 * s, at.dy + 0.32 * s, Radius.circular(0.13 * s)));
      c
        ..drawPath(p, edge)
        ..drawPath(p, fill);
    case Res.shard:
      final t = at + Offset(0, -0.54 * s), b = at + Offset(0, 0.54 * s), l = at + Offset(-0.34 * s, -0.06 * s), q = at + Offset(0.34 * s, -0.06 * s);
      final p = Path()..addPolygon([t, q, b, l], true);
      c
        ..drawPath(p, edge)
        ..drawPath(p, fill)
        ..drawPath(Path()..addPolygon([t, at + Offset(0.06 * s, -0.02 * s), l], true), Paint()..color = Colors.white.withValues(alpha: 0.55));
  }
}

class _ResPainter extends CustomPainter {
  final Res res;
  const _ResPainter(this.res);
  @override
  void paint(Canvas canvas, Size size) => paintRes(canvas, res, size.center(Offset.zero), size.shortestSide * 0.86);
  @override
  bool shouldRepaint(covariant _ResPainter old) => old.res != res;
}

class ResIcon extends StatelessWidget {
  final Res res;
  final double size;
  const ResIcon(this.res, {super.key, this.size = 18});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _ResPainter(res));
}

/// 12345 -> 1.2萬, so four counters always fit next to each other.
String shortNumber(int n) => n < 10000 ? '$n' : '${(n / 10000).toStringAsFixed(n < 100000 ? 1 : 0)}萬';

/// "◆ 3 / 9": what is there and what is needed; [need] null = amount only.
class ResAmount extends StatelessWidget {
  final Res res;
  final int amount;
  final int? need;
  final double size;
  const ResAmount(this.res, this.amount, {super.key, this.need, this.size = 13});

  @override
  Widget build(BuildContext context) {
    final short = need != null && amount < need!;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      ResIcon(res, size: size + 4),
      const SizedBox(width: 3),
      Text(need == null ? shortNumber(amount) : '${shortNumber(amount)}/$need',
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: short ? const Color(0xFFD9708F) : Lumi.ink)),
    ]);
  }
}

/// A bundle as a row of small counters, e.g. a reward.
class BundleRow extends StatelessWidget {
  final Bundle bundle;
  final double size;
  const BundleRow(this.bundle, {super.key, this.size = 13});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final r in Res.values)
          if (bundle[r] > 0) ResAmount(r, bundle[r], size: size),
      ]);
}

/// Portrait of one of the ten friends. The final picture comes first, then the
/// preview picture, then a soft badge with the first character of the name.
class FriendFace extends StatelessWidget {
  final String id;
  final double size;
  const FriendFace(this.id, {super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final col = friendColors[id] ?? Lumi.lavender;
    final name = friendSpecs[id]?.nameZh ?? '友';
    final px = (size * 3).round();
    Widget badge() => Center(
          child: Text(name.characters.first,
              style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w900, color: Color.lerp(col, Lumi.ink, 0.45))),
        );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.lerp(col, Colors.white, 0.66),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [BoxShadow(color: col.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset('assets/creatures/$id/avatar.webp',
          cacheWidth: px,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Image.asset('assets/friends_preview/$id.webp', cacheWidth: px, fit: BoxFit.cover, errorBuilder: (_, _, _) => badge())),
    );
  }
}

/// Rounded progress bar in the pastel style.
class SoftBar extends StatelessWidget {
  final double value, height;
  final Color color;
  const SoftBar(this.value, {super.key, this.height = 8, this.color = Lumi.deepLavender});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(
            value: value.clamp(0.0, 1.0), minHeight: height, color: color, backgroundColor: color.withValues(alpha: 0.18)),
      );
}

/// A friend and its post: skill, active hours, and the switch that sends it to
/// work or lets it stroll again. Friendship is not touched either way.
class StationTile extends StatelessWidget {
  final IslandLife life;
  final Post post;
  final Future<void> Function(String friend, bool working) onChanged;
  const StationTile({super.key, required this.life, required this.post, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final f = friendOfPost[post]!;
    final on = life.crew.has(f.id);
    final now = f.bonusAt(life.hour);
    final best = f.bestHours.contains(life.hour);
    final match = f.bestHours.isEmpty
        ? '全天穩定 +${(f.normal * 100).round()}%'
        : best
            ? '現在是活躍時段 +${(now * 100).round()}%'
            : '現在 +${(now * 100).round()}%，活躍時段 +${(f.best * 100).round()}%';
    return Container(
      key: Key('station-${f.id}'),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(
        color: Color.lerp(friendColors[f.id], Colors.white, on ? 0.72 : 0.88),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: on ? friendColors[f.id]! : Colors.white, width: 1.5),
      ),
      child: Row(children: [
        FriendFace(f.id, size: 44),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${f.nameZh}・${postNames[post]}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Lumi.ink)),
            Text(f.skill, style: const TextStyle(fontSize: 11.5, color: Lumi.inkSoft, height: 1.3)),
            Text('$match（${hoursText(f)}）',
                key: Key('match-${f.id}'),
                style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: best || f.bestHours.isEmpty ? const Color(0xFF3F9A78) : const Color(0xFFB07A3C))),
          ]),
        ),
        const SizedBox(width: 4),
        FilledButton(
          key: Key('assign-${f.id}'),
          style: FilledButton.styleFrom(
            backgroundColor: on ? Colors.white : Lumi.deepLavender,
            foregroundColor: on ? Lumi.inkSoft : Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => onChanged(f.id, !on),
          child: Text(on ? '去散步' : '指派', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        ),
      ]),
    );
  }
}

/// Celebrates a new academy level and tells what it opens.
Future<void> showLevelUp(BuildContext context, IslandLife life) async {
  final l = life.takeLevelUp();
  if (l == null || !context.mounted) return;
  final news = unlocksAt(l);
  cue(Cue.levelUp);
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('level-up'),
      backgroundColor: Lumi.cream,
      shape: const StudyBorder(cut: 8, side: BorderSide(color: Wood.line)),
      title: RollingNumber(l,
          from: l - 1,
          builder: (v) => Text('學院升到 Lv.$v 了！',
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink))),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const HaloBurst(child: SizedBox(width: 96, height: 80, child: Center(child: ResIcon(Res.starlight, size: 56)))),
        const SizedBox(height: 10),
        if (news.isEmpty)
          const Text('謝謝你把這座空島照顧得這麼好。', textAlign: TextAlign.center, style: TextStyle(color: Lumi.inkSoft))
        else
          for (final n in news)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text('✦ $n', textAlign: TextAlign.center, style: const TextStyle(color: Lumi.ink, fontWeight: FontWeight.w700)),
            ),
      ]),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Lumi.deepLavender),
          onPressed: () => Navigator.pop(ctx),
          child: const Text('太好了'),
        ),
      ],
    ),
  );
}
