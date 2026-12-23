// Ornaments drawn with code until their pictures are rendered. [at] is the
// middle of the cell; an ornament is about 40 wide and 48 tall there.

import 'package:flutter/material.dart';

import '../core/decor.dart';
import '../widgets/res_ui.dart' show friendColors;

void paintDecor(Canvas canvas, DecorItem d, Offset at) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  if (d.flipped) canvas.scale(-1, 1);
  const seasons = {'summer': Color(0xFFD8E7F5), 'autumn': Color(0xFFF4CDBB), 'winter': Color(0xFFD8E7F5), 'spring': Color(0xFFF4D7E5)};
  final main = friendColors[d.owner] ?? seasons[d.owner] ?? const Color(0xFFD9C9F2);
  Paint fill(Color c) => Paint()..color = c;
  final body = fill(main), cream = fill(const Color(0xFFFFF4E8)), wood = fill(const Color(0xFFB08D6A));
  final dark = fill(Color.lerp(main, const Color(0xFF5B4A3A), 0.45)!);
  RRect box(double x, double y, double w, double h, [double r = 4]) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
  void dot(double x, double y, double r, Paint p) => canvas.drawCircle(Offset(x, y), r, p);
  canvas.drawOval(Rect.fromCenter(center: const Offset(0, 2), width: 40, height: 16), fill(const Color(0x33000000)));

  switch (d.owner) {
    case 'lumia': // a letter box with a pearl
      canvas.drawRRect(box(-3, -14, 6, 16), wood);
      canvas.drawRRect(box(-15, -36, 30, 23, 9), body);
      canvas.drawRRect(box(-9, -30, 18, 11, 2), cream);
      dot(0, -41, 6, cream);
    case 'puffy': // a pot of round leaves
      canvas.drawRRect(box(-10, -16, 20, 18), wood);
      for (final (x, y, r) in const [(-10.0, -23.0, 9.0), (9.0, -24.0, 10.0), (0.0, -35.0, 11.0)]) {
        dot(x, y, r, fill(const Color(0xFFAFD3AE)));
      }
      dot(2, -36, 3, body);
    case 'fiona': // a lily-of-the-valley lamp
      canvas.drawRRect(box(-2, -40, 4, 40), dark);
      canvas.drawRRect(box(-2, -42, 20, 4), dark);
      dot(16, -30, 8, fill(const Color(0xFFF8E4A8)));
      canvas.drawRRect(box(8, -34, 16, 6, 3), body);
    case 'noah': // a stack of books to nap on
      for (var i = 0; i < 4; i++) {
        canvas.drawRRect(box(i.isEven ? -16 : -12, -8 - i * 8, 28, 7, 2), i.isEven ? body : dark);
      }
      canvas.drawRRect(box(-10, -37, 20, 5, 2), cream);
    case 'milulu': // a bouncing cloud cushion
      canvas.drawRRect(box(-18, -12, 36, 14, 7), body);
      for (final (x, y, r) in const [(-10.0, -15.0, 9.0), (2.0, -19.0, 11.0), (12.0, -14.0, 8.0)]) {
        dot(x, y, r, cream);
      }
    case 'yulian': // an easel with a crescent
      final leg = Paint()..color = wood.color..strokeWidth = 3;
      canvas.drawLine(const Offset(-12, 2), const Offset(-4, -40), leg);
      canvas.drawLine(const Offset(12, 2), const Offset(4, -40), leg);
      canvas.drawRRect(box(-14, -40, 28, 22, 3), body);
      dot(1, -29, 7, fill(const Color(0xFFF8E4A8)));
      dot(5, -31, 6, body);
    case 'nimo': // a cloud pillow
      canvas.drawRRect(box(-19, -16, 38, 18, 9), cream);
      dot(-12, -16, 7, cream);
      dot(12, -16, 7, cream);
      canvas.drawRRect(box(-12, -9, 24, 5, 2), body);
    case 'vera': // a tea table with a candle
      canvas.drawRRect(box(-3, -14, 6, 16), wood);
      canvas.drawOval(const Rect.fromLTWH(-18, -20, 36, 11), body);
      canvas.drawRRect(box(-3, -33, 6, 15, 2), cream);
      dot(0, -37, 4, fill(const Color(0xFFF4C46A)));
    case 'doris': // a plate of strawberry sweets
      canvas.drawOval(const Rect.fromLTWH(-19, -12, 38, 14), cream);
      for (final x in const [-9.0, 2.0, 11.0]) {
        dot(x, -11, 6, fill(const Color(0xFFE88B94)));
        dot(x, -17, 2.4, fill(const Color(0xFF9CC79A)));
      }
    case 'chichiro': // an explorer's pack
      canvas.drawRRect(box(-13, -32, 26, 33, 9), body);
      canvas.drawRRect(box(-9, -16, 18, 13), dark);
      canvas.drawRRect(box(-15, -37, 30, 8), wood);
    case 'summer': // a floating cloud lamp
      canvas.drawRRect(box(-15, -10, 30, 10, 5), cream);
      dot(0, -24, 11, fill(const Color(0xFFF8E4A8)));
      canvas.drawRRect(box(-12, -20, 24, 7, 4), body);
    case 'autumn': // a little bookstall
      canvas.drawRRect(box(-16, -16, 32, 16, 2), wood);
      for (var i = 0; i < 4; i++) {
        canvas.drawRRect(box(-13 + i * 7, -26, 5, 11, 1), i.isEven ? body : dark);
      }
      canvas.drawRRect(box(-19, -42, 38, 8, 3), body);
      canvas.drawRRect(box(-17, -36, 3, 22), wood);
      canvas.drawRRect(box(14, -36, 3, 22), wood);
    case 'winter': // a snow lantern tower
      dot(0, -9, 11, cream);
      canvas.drawRRect(box(-9, -30, 18, 14, 3), body);
      dot(0, -23, 5, fill(const Color(0xFFF8E4A8)));
      dot(0, -37, 8, cream);
    default: // spring's picnic flag, and anything from a newer version
      canvas.drawRRect(box(-2, -36, 4, 36), wood);
      canvas.drawPath(Path()..moveTo(2, -36)..lineTo(22, -30)..lineTo(2, -23)..close(), body);
  }
  canvas.restore();
}

/// The same drawing for lists and cards.
class DecorThumb extends StatelessWidget {
  final DecorItem item;
  final double size;
  const DecorThumb(this.item, {super.key, this.size = 56});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _ThumbPainter(item));
}

class _ThumbPainter extends CustomPainter {
  final DecorItem item;
  const _ThumbPainter(this.item);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 52);
    paintDecor(canvas, item, const Offset(26, 44));
  }

  @override
  bool shouldRepaint(_ThumbPainter old) => old.item.id != item.id;
}
