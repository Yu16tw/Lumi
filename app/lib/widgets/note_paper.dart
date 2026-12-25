import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/note_book.dart';
import '../core/notes.dart';
import '../data.dart';
import 'study.dart';

/// The colour a note wears: its paper when it has one, else its own colour.
Color noteTint(Note n, NoteMeta m) =>
    Color(notePapers[m.paper]?.color ?? noteColors[n.colorTag] ?? noteColors['cream']!);

IconData weatherIcon(String id) => switch (id) {
      'sunny' => Icons.wb_sunny_rounded,
      'cloudy' => Icons.cloud_rounded,
      'rain' => Icons.water_drop_rounded,
      'wind' => Icons.air_rounded,
      'snow' => Icons.ac_unit_rounded,
      _ => Icons.nights_stay_rounded,
    };

/// A sheet of the chosen paper, with its own quiet pattern.
class NotePaper extends StatelessWidget {
  const NotePaper({super.key, required this.paper, required this.tint, required this.child});
  final String? paper;
  final Color tint;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: studyPaper(color: Color.lerp(tint, Wood.paper, paper == null ? 0.72 : 0.35)!),
        child: CustomPaint(
          painter: paper == null ? null : _PaperPainter(paper!),
          child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 12, 12), child: child),
        ),
      );
}

class _PaperPainter extends CustomPainter {
  _PaperPainter(this.paper);
  final String paper;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(7);
    final ink = Paint();
    Offset spot() => Offset(8 + r.nextDouble() * math.max(0, size.width - 16), 8 + r.nextDouble() * math.max(0, size.height - 16));
    switch (paper) {
      case 'wood':
        ink
          ..color = Wood.oak.withValues(alpha: 0.22)
          ..strokeWidth = 1;
        for (var y = 46.0; y < size.height - 8; y += 27) {
          canvas.drawLine(Offset(12, y), Offset(size.width - 12, y), ink);
        }
      case 'dawn':
        canvas.drawRect(
            Offset.zero & size,
            Paint()
              ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.center, colors: [Color(0x66F8E4A8), Color(0x00F8E4A8)])
                  .createShader(Offset.zero & size));
      case 'night':
        ink.color = Wood.brass.withValues(alpha: 0.55);
        for (var i = 0; i < 16; i++) {
          final o = spot(), s = 2.0 + r.nextDouble() * 2.5;
          canvas.drawPath(
              Path()
                ..moveTo(o.dx, o.dy - s)
                ..quadraticBezierTo(o.dx, o.dy, o.dx + s, o.dy)
                ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + s)
                ..quadraticBezierTo(o.dx, o.dy, o.dx - s, o.dy)
                ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - s),
              ink);
        }
      case 'snow':
        ink.color = const Color(0xFFD8E7F5);
        for (var i = 0; i < 34; i++) {
          canvas.drawCircle(spot(), 1.2 + r.nextDouble() * 2.2, ink);
        }
    }
  }

  @override
  bool shouldRepaint(_PaperPainter old) => old.paper != paper;
}

/// A small pastel label.
class NoteTag extends StatelessWidget {
  const NoteTag(this.text, {super.key, this.color, this.icon});
  final String text;
  final Color? color;
  final IconData? icon;

  static const _pastel = [Color(0xFFD9C9F2), Color(0xFFF4D7E5), Color(0xFFD8E7F5), Color(0xFFF8E4A8), Color(0xFFD9EBDD), Color(0xFFF4CDBB)];

  /// The same word always gets the same colour.
  static Color colorOf(String tag) {
    final i = kBuiltinTags.indexOf(tag);
    return _pastel[(i >= 0 ? i : tag.runes.fold(0, (a, c) => a + c)) % _pastel.length];
  }

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color ?? colorOf(text), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: Lumi.inkSoft), const SizedBox(width: 3)],
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}
