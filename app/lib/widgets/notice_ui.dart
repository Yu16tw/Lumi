import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import 'status_mark.dart';
import 'study.dart';
import 'ui.dart';

/// Small icons a reminder can wear. Keys are stored in the database.
const iconChoices = <String, IconData>{
  'letter': Icons.mail_rounded,
  'star': Icons.star_rounded,
  'pill': Icons.medication_rounded,
  'water': Icons.water_drop_rounded,
  'meal': Icons.restaurant_rounded,
  'run': Icons.directions_run_rounded,
  'moon': Icons.bedtime_rounded,
  'spa': Icons.spa_rounded,
  'book': Icons.menu_book_rounded,
  'work': Icons.work_rounded,
  'heart': Icons.favorite_rounded,
  'bell': Icons.notifications_rounded,
  'leaf': Icons.eco_rounded,
  'cake': Icons.cake_rounded,
  'pay': Icons.payments_rounded,
  'pets': Icons.pets_rounded,
  'home': Icons.home_rounded,
  'music': Icons.music_note_rounded,
  'sun': Icons.wb_sunny_rounded,
  'cart': Icons.shopping_basket_rounded,
  'sparkle': Icons.auto_awesome_rounded,
  'jar': Icons.emoji_events_rounded,
};

IconData iconFor(String key) => iconChoices[key] ?? Icons.star_rounded;

const categoryColorChoices = [
  0xFFF6D3E1, 0xFFD3E5F6, 0xFFF6D6C6, 0xFFD5EBD9, 0xFFDCD0F4, 0xFFF8E7B4, 0xFFE2DCF2, 0xFFFBE3A6, //
];

Color deepen(Color c, [double t = 0.45]) => Color.lerp(c, Lumi.ink, t)!;

class IconBubble extends StatelessWidget {
  final String icon;
  final int color;
  final double size;
  const IconBubble({super.key, required this.icon, required this.color, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final c = Color(color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
            center: const Alignment(-0.3, -0.4), colors: [Color.lerp(c, Colors.white, 0.55)!, c]),
        boxShadow: [BoxShadow(color: c.withValues(alpha: 0.7), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Icon(iconFor(icon), size: size * 0.52, color: deepen(c, 0.55)),
    );
  }
}

/// A creature's face (expression close-up) in a soft circle.
class CompanionFace extends StatelessWidget {
  final String creature;
  final String expression;
  final double size;
  const CompanionFace({super.key, required this.creature, this.expression = 'default', this.size = 56});

  @override
  Widget build(BuildContext context) {
    final c = creatureById(creature);
    final e = c.expressions.contains(expression) ? expression : 'default';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.light,
        border: Border.all(color: Wood.line, width: size * 0.05),
        boxShadow: [BoxShadow(color: c.main.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(c.expr(e), fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium),
    );
  }
}

const statusColors = <OccStatus, Color>{
  OccStatus.pending: Color(0xFFF1E3C6),
  OccStatus.done: Color(0xFFD5EBD9),
  OccStatus.snoozed: Color(0xFFF8E7B4),
  OccStatus.skipped: Color(0xFFE8E4EC),
  OccStatus.unconfirmed: Color(0xFFD9C9F2),
};

class StatusChip extends StatelessWidget {
  final OccStatus status;
  final String? text;
  const StatusChip(this.status, {super.key, this.text});

  @override
  Widget build(BuildContext context) {
    final c = statusColors[status]!;
    final bold = boldMarks;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: ShapeDecoration(color: c, shape: StudyBorder(cut: 4, side: BorderSide(color: deepen(c, bold ? 0.7 : 0.3), width: bold ? 1.6 : 0.8))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        StatusMark(status, color: deepen(c, bold ? 0.85 : 0.6)),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text ?? statusLabels[status]!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: deepen(c, 0.65))),
        ),
      ]),
    );
  }
}

/// Pill-shaped segmented tabs.
class PillTabs extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const PillTabs({super.key, required this.labels, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Wood.walnut, width: 1.6))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: uiTap(() => onChanged(i), UiSound.tab),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: EdgeInsets.symmetric(vertical: i == index ? 11 : 8),
                decoration: ShapeDecoration(
                  color: i == index ? Wood.walnut : Wood.paperDeep,
                  shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(Wood.buttonRadius)), side: BorderSide(color: Wood.walnut)),
                ),
                alignment: Alignment.center,
                child: Text(labels[i],
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: i == index ? Wood.paper : Lumi.inkSoft)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Selectable soft chip used across the editor and filters.
class SoftChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
  final Color? color;
  final UiSound? sound;
  const SoftChoice(
      {super.key, required this.label, required this.selected, required this.onTap, this.leading, this.color, this.sound = UiSound.toggle});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Lumi.lavender;
    return GestureDetector(
      onTap: uiTap(onTap, sound),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.fromLTRB(leading == null ? 14 : 8, 8, 14, 8),
        decoration: studyPaper(
            color: selected ? c : Wood.main, edge: selected ? deepen(c, 0.4) : Wood.line, cut: Wood.chip, lift: selected ? 0.5 : 0),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Flexible(
            child: Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14, color: selected ? deepen(c, 0.7) : Lumi.inkSoft)),
          ),
        ]),
      ),
    );
  }
}

/// A floating note / magic letter card.
class NoteCard extends StatefulWidget {
  final Widget child;
  final Color tint;
  final VoidCallback? onTap;
  final bool faded;

  /// Null where the tap already has a sound of its own.
  final UiSound? sound;
  const NoteCard({super.key, required this.child, required this.tint, this.onTap, this.faded = false, this.sound = UiSound.tap});

  @override
  State<NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<NoteCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Wood.gap),
      child: PressSink(
        down: _down && widget.onTap != null,
        child: Opacity(
          opacity: widget.faded ? 0.72 : 1,
          child: Container(
            decoration: studyPaper(color: Color.lerp(widget.tint, Wood.main, 0.72)!, lift: _down ? 0.4 : 1),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                customBorder: const StudyBorder(),
                // no system click on top of ours
                enableFeedback: false,
                onTap: uiTap(widget.onTap, widget.sound),
                onHighlightChanged: (on) => setState(() => _down = on),
                child: Padding(padding: const EdgeInsets.all(Wood.inset), child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Row(children: [
          const Icon(Icons.bookmark_rounded, size: 17, color: Wood.brass),
          const SizedBox(width: 6),
          Expanded(
              child: Text(text,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5, color: Lumi.ink, letterSpacing: 0.6))),
          ?trailing,
        ]),
      );
}

/// Speech bubble next to the companion.
class SpeechBubble extends StatelessWidget {
  final String text;
  const SpeechBubble(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: studyPaper(color: Wood.main.withValues(alpha: 0.94), lift: 0.6),
        child: Text(text, style: const TextStyle(fontSize: 14.5, height: 1.4, color: Lumi.ink)),
      );
}
