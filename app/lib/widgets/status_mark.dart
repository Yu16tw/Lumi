import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/services.dart';
import '../data.dart';

/// "色弱友善標記" in the settings: larger, heavier marks.
bool get boldMarks => Services.ready && Services.store.prefs.boldMarks;

/// Every state has an outline of its own, so it is told apart with no colour at
/// all: ring, filled circle with a tick, hourglass, arrow, dashed ring with "?".
class StatusMark extends StatelessWidget {
  final OccStatus status;
  final Color color;
  const StatusMark(this.status, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    final s = MediaQuery.textScalerOf(context).scale(boldMarks ? 17 : 14);
    return Semantics(
      label: statusLabels[status],
      child: CustomPaint(size: Size.square(s), painter: StatusMarkPainter(status, color, bold: boldMarks)),
    );
  }
}

class StatusMarkPainter extends CustomPainter {
  final OccStatus status;
  final Color color;
  final bool bold;
  const StatusMarkPainter(this.status, this.color, {this.bold = false});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, c = size.center(Offset.zero), r = w * 0.44;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * (bold ? 0.16 : 0.12)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    Offset p(double x, double y) => Offset(x * w, y * w);
    switch (status) {
      case OccStatus.pending:
        canvas.drawCircle(c, r - line.strokeWidth / 2, line);
      case OccStatus.done:
        canvas
          ..drawCircle(c, r, fill)
          ..drawPath(
              Path()..addPolygon([p(0.28, 0.52), p(0.44, 0.68), p(0.73, 0.36)], false),
              line..color = const Color(0xFFFFFFFF));
      case OccStatus.snoozed:
        canvas
          ..drawPath(Path()..addPolygon([p(0.2, 0.1), p(0.8, 0.1), p(0.5, 0.5)], true), fill)
          ..drawPath(Path()..addPolygon([p(0.5, 0.5), p(0.8, 0.9), p(0.2, 0.9)], true), fill)
          ..drawLine(p(0.14, 0.08), p(0.86, 0.08), line)
          ..drawLine(p(0.14, 0.92), p(0.86, 0.92), line);
      case OccStatus.skipped:
        canvas
          ..drawLine(p(0.08, 0.5), p(0.88, 0.5), line)
          ..drawPath(Path()..addPolygon([p(0.56, 0.18), p(0.9, 0.5), p(0.56, 0.82)], false), line);
      case OccStatus.unconfirmed:
        final ring = Rect.fromCircle(center: c, radius: r);
        for (var i = 0; i < 6; i++) {
          canvas.drawArc(ring, i * math.pi / 3, math.pi / 6, false, line);
        }
        canvas
          ..drawPath(
              Path()
                ..moveTo(0.38 * w, 0.40 * w)
                ..cubicTo(0.40 * w, 0.24 * w, 0.66 * w, 0.26 * w, 0.62 * w, 0.42 * w)
                ..cubicTo(0.60 * w, 0.50 * w, 0.50 * w, 0.50 * w, 0.50 * w, 0.60 * w),
              line)
          ..drawCircle(p(0.5, 0.73), line.strokeWidth * 0.6, fill);
    }
  }

  @override
  bool shouldRepaint(covariant StatusMarkPainter old) => old.status != status || old.color != color || old.bold != bold;
}

/// Medicine is always set apart from other reminders: a capsule with 「藥」.
class MedMark extends StatelessWidget {
  const MedMark({super.key});

  @override
  Widget build(BuildContext context) {
    final bold = boldMarks;
    return Semantics(
      label: '用藥',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: ShapeDecoration(
          color: const Color(0xFFFFF4E8),
          shape: StadiumBorder(side: BorderSide(color: Lumi.ink, width: bold ? 2 : 1.2)),
        ),
        child: const Text('藥', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Lumi.ink)),
      ),
    );
  }
}
