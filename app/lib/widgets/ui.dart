import 'package:flutter/material.dart';

import '../data.dart';

/// Height of [lines] lines of text at the font size the phone is set to.
double textRoom(BuildContext context, double fontSize, [int lines = 1]) => MediaQuery.textScalerOf(context).scale(fontSize) * 1.5 * lines;

Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 450),
      reverseTransitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (context, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        if (MediaQuery.disableAnimationsOf(context)) return FadeTransition(opacity: c, child: child);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(c), child: child),
        );
      },
    );

/// "LUMI" wordmark: chunky rounded letters with a soft cream outline glow.
class LumiTitle extends StatelessWidget {
  final double size;
  const LumiTitle({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      letterSpacing: size * 0.12,
      height: 1.0,
    );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Stack(children: [
        Text('LUMI',
            style: base.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = size * 0.16
                ..strokeJoin = StrokeJoin.round
                ..color = Lumi.cream,
              shadows: const [Shadow(color: Color(0x553A6E80), blurRadius: 18, offset: Offset(0, 6))],
            )),
        ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFB79CEE), Color(0xFFF2A9C8)],
          ).createShader(r),
          child: Text('LUMI', style: base.copyWith(color: Colors.white)),
        ),
      ]),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: Lumi.cream.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(30),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: const Text('雲上的魔法學院',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Lumi.inkSoft, letterSpacing: 4)),
      ),
    ]);
  }
}

class HintBubble extends StatelessWidget {
  final String text;
  const HintBubble({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 30),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Text(text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13.5, color: Lumi.inkSoft, fontWeight: FontWeight.w600, height: 1.35)),
    );
  }
}

/// Soft, pillowy button (no flat icons on their own: always label + shape).
class PuffyButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback onTap;
  final bool selected;
  final double height;
  const PuffyButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.color = Lumi.deepLavender,
    this.selected = true,
    this.height = 56,
  });

  @override
  State<PuffyButton> createState() => _PuffyButtonState();
}

class _PuffyButtonState extends State<PuffyButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final on = widget.selected;
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Container(
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            gradient: on
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.lerp(c, Colors.white, 0.35)!, c],
                  )
                : null,
            color: on ? null : Colors.white.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(widget.height / 2),
            border: Border.all(color: Colors.white.withValues(alpha: on ? 0.7 : 0.9), width: 2.5),
            boxShadow: [
              BoxShadow(color: c.withValues(alpha: on ? 0.45 : 0.15), blurRadius: 14, offset: const Offset(0, 6)),
            ],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
            if (widget.icon != null) ...[
              Icon(widget.icon, color: on ? Colors.white : c, size: widget.height * 0.42),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(widget.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: on ? Colors.white : Color.lerp(c, Lumi.ink, 0.35),
                      fontSize: widget.height * 0.3,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                    )),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: child,
    );
  }
}

class Chip2 extends StatelessWidget {
  final String text;
  final Color color;
  const Chip2(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5), width: 1.4),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color.lerp(color, Lumi.ink, 0.55))),
    );
  }
}

/// Pastel sky gradient used behind codex/detail pages.
class SkyBackdrop extends StatelessWidget {
  final Color tint;
  final Widget child;
  const SkyBackdrop({super.key, required this.tint, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(tint, Colors.white, 0.35)!, Lumi.cream, Color.lerp(tint, Lumi.cream, 0.6)!],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: child,
    );
  }
}

/// Bookmarks that stick out of a book: one per chapter.
class BookmarkTabs extends StatelessWidget {
  final List<String> labels;

  /// -1 when none is open.
  final int selected;
  final ValueChanged<int> onTap;
  final Key Function(int)? keyOf;
  const BookmarkTabs({super.key, required this.labels, required this.selected, required this.onTap, this.keyOf});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Material(
                  key: keyOf?.call(i),
                  color: i == selected ? Lumi.lavender : Colors.white.withValues(alpha: 0.7),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: i == selected ? 10 : 7, horizontal: 2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(labels[i], style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Lumi.ink)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}
