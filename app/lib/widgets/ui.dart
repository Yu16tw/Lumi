import 'package:flutter/material.dart';

import '../core/ui_sfx.dart';
import '../data.dart';
import 'study.dart';

/// Height of [lines] lines of text at the font size the phone is set to.
double textRoom(BuildContext context, double fontSize, [int lines = 1]) => MediaQuery.textScalerOf(context).scale(fontSize) * 1.5 * lines;

/// The page travels with the route, so that the music can tell which screen it is.
Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      settings: RouteSettings(arguments: page),
      transitionDuration: const Duration(milliseconds: 450),
      reverseTransitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (context, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeInOutCubic, reverseCurve: Curves.easeInOutCubic);
        if (MediaQuery.disableAnimationsOf(context)) return FadeTransition(opacity: c, child: child);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(c), child: child),
        );
      },
    );

/// Sinks a little under the finger. Stays put when motion is turned down.
class PressSink extends StatelessWidget {
  const PressSink({super.key, required this.down, required this.child, this.depth = 0.975});
  final bool down;
  final double depth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: down && !still ? depth : 1,
      duration: Duration(milliseconds: still ? 0 : 120),
      curve: Curves.easeOutCubic,
      child: child,
    );
  }
}

/// A card that can be tapped: it answers the finger before the page turns.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.onTap, required this.child, this.sound = UiSound.tap});
  final VoidCallback onTap;

  /// Null where the tap already has a sound of its own.
  final UiSound? sound;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: uiTap(widget.onTap, widget.sound),
        child: PressSink(down: _down, child: widget.child),
      );
}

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
            colors: [Color(0xFFA9794F), Color(0xFF6B4A36)],
          ).createShader(r),
          child: Text('LUMI', style: base.copyWith(color: Colors.white)),
        ),
      ]),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: Lumi.cream.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(Wood.chip + Wood.round),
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
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      decoration: studyPaper(color: Wood.main.withValues(alpha: 0.94)),
      child: Text(text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13.5, color: Lumi.inkSoft, fontWeight: FontWeight.w600, height: 1.35)),
    );
  }
}

/// A small wooden plate (no flat icons on their own: always label + shape).
class PuffyButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback onTap;
  final bool selected;
  final double height;

  /// Null where the tap already has a sound of its own.
  final UiSound? sound;
  const PuffyButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.color = Lumi.deepLavender,
    this.selected = true,
    this.height = 56,
    this.sound = UiSound.tap,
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
        uiTap(widget.onTap, widget.sound)!();
      },
      child: PressSink(
        down: _down,
        depth: 0.96,
        child: Container(
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          // the colour of the button, stained like wood: parchment text stays easy to read
          decoration: studyPaper(
              color: on ? Color.lerp(c, Wood.walnutDeep, 0.34)! : Wood.main,
              edge: on ? Wood.walnutDeep : Wood.line,
              cut: Wood.button,
              lift: _down ? 0.3 : 1),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
            if (widget.icon != null) ...[
              Icon(widget.icon, color: on ? Wood.paper : c, size: widget.height * 0.42),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(widget.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: on ? Wood.paper : Color.lerp(c, Lumi.ink, 0.35),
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

  /// A leaf of a book: the inner fine line and brass corners.
  final bool book;
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(Wood.inset), this.color, this.book = false});

  @override
  Widget build(BuildContext context) =>
      Container(padding: padding, decoration: studyPaper(color: color ?? Wood.main.withValues(alpha: 0.96), inner: book), child: child);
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
        borderRadius: BorderRadius.circular(Wood.chip + Wood.round),
        border: Border.all(color: color.withValues(alpha: 0.5), width: 1.4),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color.lerp(color, Lumi.ink, 0.55))),
    );
  }
}

/// The study behind the pages: a little of the page's own colour, warm paper
/// and the shade of a wooden desk at the bottom.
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
          colors: [Color.lerp(tint, Wood.paperDeep, 0.7)!, Wood.paper, Wood.paperDeep, const Color(0xFFDFC9A2)],
          stops: const [0.0, 0.4, 0.82, 1.0],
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
                  color: i == selected ? Lumi.lavender : Wood.paper,
                  shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(Wood.buttonRadius)), side: BorderSide(color: Wood.line, width: 1.2)),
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
