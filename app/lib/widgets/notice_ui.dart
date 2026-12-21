import 'package:flutter/material.dart';

import '../core/models.dart';
import '../data.dart';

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

Creature creatureById(String id) => creatures.firstWhere((c) => c.id == id, orElse: () => creatures.first);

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
        border: Border.all(color: Colors.white, width: size * 0.05),
        boxShadow: [BoxShadow(color: c.main.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(c.expr(e), fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium),
    );
  }
}

const statusColors = <OccStatus, Color>{
  OccStatus.pending: Color(0xFFEDE6F6),
  OccStatus.done: Color(0xFFD5EBD9),
  OccStatus.snoozed: Color(0xFFF8E7B4),
  OccStatus.skipped: Color(0xFFE8E4EC),
  OccStatus.unconfirmed: Color(0xFFF6DCE4),
};

const statusIcons = <OccStatus, IconData>{
  OccStatus.pending: Icons.mail_outline_rounded,
  OccStatus.done: Icons.check_circle_rounded,
  OccStatus.snoozed: Icons.hourglass_top_rounded,
  OccStatus.skipped: Icons.redo_rounded,
  OccStatus.unconfirmed: Icons.help_outline_rounded,
};

class StatusChip extends StatelessWidget {
  final OccStatus status;
  final String? text;
  const StatusChip(this.status, {super.key, this.text});

  @override
  Widget build(BuildContext context) {
    final c = statusColors[status]!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(statusIcons[status], size: 14, color: deepen(c, 0.6)),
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
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [BoxShadow(color: Lumi.deepLavender.withValues(alpha: 0.12), blurRadius: 12)],
      ),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: i == index ? Lumi.deepLavender : Colors.transparent,
                  borderRadius: BorderRadius.circular(26),
                ),
                alignment: Alignment.center,
                child: Text(labels[i],
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: i == index ? Colors.white : Lumi.inkSoft)),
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
  const SoftChoice({super.key, required this.label, required this.selected, required this.onTap, this.leading, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Lumi.lavender;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.fromLTRB(leading == null ? 14 : 8, 8, 14, 8),
        decoration: BoxDecoration(
          color: selected ? c : Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: selected ? deepen(c, 0.25) : const Color(0xFFE9E1F1), width: 1.5),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Text(label,
              style: TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 14, color: selected ? deepen(c, 0.7) : Lumi.inkSoft)),
        ]),
      ),
    );
  }
}

/// A floating note / magic letter card.
class NoteCard extends StatelessWidget {
  final Widget child;
  final Color tint;
  final VoidCallback? onTap;
  final bool faded;
  const NoteCard({super.key, required this.child, required this.tint, this.onTap, this.faded = false});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: faded ? 0.72 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Color.lerp(tint, Colors.white, 0.7)!],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(color: deepen(tint, 0.1).withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 12, 12), child: child),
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
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Row(children: [
          const Icon(Icons.auto_awesome_rounded, size: 16, color: Lumi.deepLavender),
          const SizedBox(width: 6),
          Expanded(
              child: Text(text,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Lumi.ink))),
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
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
          ),
          boxShadow: [BoxShadow(color: Lumi.deepLavender.withValues(alpha: 0.15), blurRadius: 10)],
        ),
        child: Text(text, style: const TextStyle(fontSize: 14.5, height: 1.4, color: Lumi.ink)),
      );
}
