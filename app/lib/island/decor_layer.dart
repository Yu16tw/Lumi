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
  // a souvenir with a picture of its own goes by its item id, not its festival
  if (_paintNoel(canvas, d.id) || _paintTrinket(canvas, d.id)) {
    canvas.restore();
    return;
  }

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

/// The six Christmas ornaments (plan_christmas_theme.md 5.1). False for any
/// other id. Berry pink and fir green never touch: cream or gold sits between.
bool _paintNoel(Canvas canvas, String id) {
  Paint fill(Color c) => Paint()..color = c;
  final cream = fill(const Color(0xFFFFF4E8)), shade = fill(const Color(0xFFD8E7F5)), pink = fill(const Color(0xFFF4D7E5));
  final berry = fill(const Color(0xFFE98BA6)), fir = fill(const Color(0xFF95C29B)), lilac = fill(const Color(0xFFD9C9F2));
  final gold = fill(const Color(0xFFF8E4A8)), lamp = fill(const Color(0xFFFFD58A)), wood = fill(const Color(0xFFB08D6A));
  final coal = fill(const Color(0xFF5B4A3A));
  void box(double x, double y, double w, double h, Paint p, [double r = 3]) =>
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);
  void dot(double x, double y, double r, Paint p) => canvas.drawCircle(Offset(x, y), r, p);
  Paint line(Paint p, double w) => Paint()
    ..color = p.color
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  switch (id) {
    case 'noel_snowman': // two balls of snow, one scarf end longer than the other
      dot(0, -12, 13, shade);
      dot(-1, -13, 12, cream);
      dot(0, -30, 9, cream);
      box(-10, -24, 20, 5, berry);
      box(-9, -21, 5, 14, berry);
      box(4, -21, 5, 8, berry);
      dot(-3, -32, 1.4, coal);
      dot(3, -32, 1.4, coal);
      canvas.drawLine(const Offset(8, -16), const Offset(16, -18), line(wood, 2));
      dot(16, -11, 9, fill(const Color(0x55FFD58A)));
      box(12, -16, 8, 10, lamp);
    case 'noel_mugs': // three mugs on a little rack
      box(-18, -36, 4, 38, wood, 2);
      box(14, -36, 4, 38, wood, 2);
      box(-20, -38, 40, 5, wood, 2);
      for (final (x, p) in [(-12.0, berry), (-3.0, gold), (6.0, lilac)]) {
        canvas.drawLine(Offset(x + 3, -33), Offset(x + 3, -27), line(coal, 1));
        canvas.drawCircle(Offset(x + 8, -22), 3, line(p, 2));
        box(x, -28, 8, 12, p, 2);
        box(x, -28, 8, 3, cream, 1);
      }
      box(-16, -8, 32, 4, wood, 2);
    case 'noel_gifts': // three boxes, the smallest with the biggest bow
      void gift(double x, double y, double w, double h, Paint body, Paint ribbon) {
        box(x, y, w, h, body);
        box(x + w / 2 - 2, y, 4, h, ribbon, 1);
      }
      gift(-19, -18, 22, 20, pink, cream);
      gift(3, -13, 16, 15, lilac, gold);
      gift(-12, -30, 13, 12, gold, berry);
      dot(-10, -34, 5, berry);
      dot(-1, -34, 5, berry);
      dot(-5.5, -32, 2.5, cream);
    case 'noel_socks': // three stockings that are no pair
      box(-19, -40, 4, 42, wood, 2);
      box(15, -40, 4, 42, wood, 2);
      canvas.drawLine(const Offset(-17, -36), const Offset(17, -36), line(wood, 2));
      for (final (x, h, p) in [(-14.0, 20.0, berry), (-3.0, 26.0, lilac), (8.0, 16.0, fir)]) {
        box(x, -36, 7, h, p);
        box(x, -36 + h - 7, 11, 7, p);
        box(x - 1, -36, 9, 5, cream, 2);
      }
    case 'noel_sled': // an empty sled, room for one friend
      canvas.drawPath(
          Path()
            ..moveTo(-18, 0)
            ..lineTo(12, 0)
            ..quadraticBezierTo(22, -1, 18, -12),
          line(coal, 3));
      box(-12, -9, 3, 9, wood, 1);
      box(5, -9, 3, 9, wood, 1);
      box(-18, -16, 34, 8, wood);
      box(-18, -32, 5, 18, wood, 2);
      box(-12, -20, 24, 6, pink);
    case 'noel_sign': // a striped post pointing to somewhere warm
      box(-3, -40, 6, 42, cream);
      for (var y = -36.0; y < 0; y += 10) {
        box(-3, y, 6, 4, berry, 1);
      }
      canvas.drawPath(
          Path()
            ..moveTo(-12, -35)
            ..lineTo(13, -35)
            ..lineTo(21, -28)
            ..lineTo(13, -21)
            ..lineTo(-12, -21)
            ..close(),
          gold);
      box(-7, -30, 16, 3, wood, 1);
      for (final x in const [-9.0, 9.0]) {
        dot(x, -40, 6, fill(const Color(0x55FFD58A)));
        dot(x, -40, 3, lamp);
      }
      canvas.drawLine(const Offset(-9, -40), const Offset(9, -40), line(wood, 1));
    default:
      return false;
  }
  return true;
}

/// The twelve ornaments of the little market. False for any other id.
bool _paintTrinket(Canvas canvas, String id) {
  Paint fill(Color c) => Paint()..color = c;
  final cream = fill(const Color(0xFFFFF4E8)), blue = fill(const Color(0xFFD8E7F5)), pink = fill(const Color(0xFFF4D7E5));
  final lilac = fill(const Color(0xFFD9C9F2)), gold = fill(const Color(0xFFF8E4A8)), mint = fill(const Color(0xFFD9EBDD));
  final peach = fill(const Color(0xFFF4CDBB)), wood = fill(const Color(0xFFB08D6A)), coal = fill(const Color(0xFF5B4A3A));
  final leaf = fill(const Color(0xFFAFD3AE)), glow = fill(const Color(0x55FFD58A));
  void box(double x, double y, double w, double h, Paint p, [double r = 3]) =>
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);
  void dot(double x, double y, double r, Paint p) => canvas.drawCircle(Offset(x, y), r, p);
  void oval(double x, double y, double w, double h, Paint p) => canvas.drawOval(Rect.fromLTWH(x, y, w, h), p);
  void stroke(double x0, double y0, double x1, double y1, Paint p, double w) => canvas.drawLine(
      Offset(x0, y0),
      Offset(x1, y1),
      Paint()
        ..color = p.color
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round);

  switch (id) {
    case 'trinket_airship': // a little balloon ship on a stand
      box(-9, -4, 18, 5, wood);
      stroke(0, -4, 0, -14, wood, 3);
      stroke(-8, -27, -5, -19, coal, 1);
      stroke(8, -27, 5, -19, coal, 1);
      oval(-18, -44, 36, 21, peach);
      oval(-7, -44, 14, 21, cream);
      box(-8, -20, 16, 8, wood, 4);
    case 'trinket_cloud_clock':
      box(-14, -6, 28, 7, wood);
      for (final (x, y, r) in const [(-10.0, -18.0, 11.0), (10.0, -18.0, 11.0), (0.0, -27.0, 14.0)]) {
        dot(x, y, r, blue);
      }
      dot(0, -22, 9, cream);
      stroke(0, -22, 0, -28, coal, 1.6);
      stroke(0, -22, 5, -22, coal, 1.6);
    case 'trinket_shell_lamp':
      dot(0, -20, 18, glow);
      canvas.drawArc(const Rect.fromLTWH(-17, -35, 34, 34), 3.14159, 3.14159, true, pink);
      for (final x in const [-11.0, 0.0, 11.0]) {
        stroke(0, -18, x, -30, cream, 1.6);
      }
      dot(0, -15, 5, gold);
      box(-11, -12, 22, 12, lilac, 6);
    case 'trinket_star_sand': // a corked bottle
      box(-12, -32, 24, 33, blue, 9);
      box(-10, -14, 20, 13, gold, 6);
      box(-6, -39, 12, 8, wood, 2);
      for (final (x, y) in const [(-4.0, -22.0), (5.0, -26.0), (2.0, -9.0)]) {
        dot(x, y, 2, cream);
      }
    case 'trinket_teapot_pot': // a teapot with leaves coming out
      stroke(-10, -12, -20, -22, mint, 5);
      oval(8, -20, 13, 13, mint);
      oval(-14, -23, 28, 24, mint);
      box(-9, -24, 18, 5, cream);
      for (final (x, y, r) in const [(-6.0, -29.0, 7.0), (6.0, -30.0, 7.0), (0.0, -37.0, 7.0)]) {
        dot(x, y, r, leaf);
      }
      dot(0, -10, 4, pink);
    case 'trinket_felt_whale':
      oval(-19, -24, 34, 26, blue);
      oval(-15, -10, 24, 11, cream);
      canvas.drawPath(
          Path()
            ..moveTo(10, -14)
            ..lineTo(22, -26)
            ..lineTo(21, -10)
            ..close(),
          blue);
      dot(-9, -15, 1.8, coal);
      dot(-13, -9, 3, pink);
      stroke(-4, -26, -7, -34, lilac, 2);
      stroke(-4, -26, -1, -34, lilac, 2);
    case 'trinket_moon_cushion':
      box(-19, -10, 38, 11, lilac, 6);
      final crescent = Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: const Offset(-1, -25), radius: 17)),
          Path()..addOval(Rect.fromCircle(center: const Offset(8, -30), radius: 14)));
      canvas.drawPath(crescent, gold);
      dot(-11, -21, 1.6, coal);
    case 'trinket_pinwheel':
      box(-8, -5, 16, 6, wood);
      stroke(0, -4, 0, -28, wood, 3);
      for (final (dx, dy, p) in [(0.0, -15.0, pink), (15.0, 0.0, gold), (0.0, 15.0, blue), (-15.0, 0.0, mint)]) {
        canvas.drawPath(
            Path()
              ..moveTo(0, -30)
              ..lineTo(dx, -30 + dy)
              ..lineTo((dx - dy) * 0.6, -30 + (dy + dx) * 0.6)
              ..close(),
            p);
      }
      dot(0, -30, 3, coal);
    case 'trinket_book_tower':
      for (final (i, p) in [lilac, peach, mint, pink, blue].indexed) {
        box(i.isEven ? -14 : -10, -8 - i * 8, 24, 7, p, 2);
        box(i.isEven ? 5 : 9, -7 - i * 8, 3, 5, cream, 1);
      }
      dot(0, -44, 4, gold);
    case 'trinket_honey_lamp':
      dot(0, -18, 20, glow);
      box(-13, -30, 26, 31, gold, 10);
      box(-10, -36, 20, 8, wood, 2);
      box(-8, -20, 16, 11, cream, 2);
      dot(0, -14.5, 3.5, peach);
    case 'trinket_lily_chime': // bells on a frame
      box(-18, -40, 4, 42, wood, 2);
      box(14, -40, 4, 42, wood, 2);
      box(-20, -42, 40, 5, wood, 2);
      for (final (x, h) in const [(-9.0, 14.0), (0.0, 22.0), (9.0, 17.0)]) {
        stroke(x, -37, x, -37 + h, leaf, 1.4);
        oval(x - 4.5, -38 + h, 9, 10, cream);
      }
    case 'trinket_telescope':
      stroke(0, -18, -12, 1, wood, 3);
      stroke(0, -18, 12, 1, wood, 3);
      stroke(0, -18, 0, -2, wood, 3);
      stroke(-12, -18, 10, -34, lilac, 9);
      stroke(10, -34, 16, -38, gold, 12);
      dot(0, -19, 4, coal);
    default:
      return false;
  }
  return true;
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
  bool shouldRepaint(_ThumbPainter old) => old.item.id != item.id || old.item.flipped != item.flipped;
}
