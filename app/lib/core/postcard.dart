import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';

import 'host.dart';
import 'links.dart';

/// The shapes a postcard comes in. [photo] is the 4:5 instant picture; the
/// other two come out in exactly the size the platforms show.
enum CardShape {
  photo('4:5', null),
  story('9:16', 9 / 16),
  square('1:1', 1);

  const CardShape(this.label, this.ratio);
  final String label;

  /// Width over height of the finished picture; null: it follows the finder.
  final double? ratio;
}

/// The invitation in the corner of every postcard.
const kCardName = 'LUMI';
const kCardTitle = '雲上的魔法學院';
const kCardInvite = '來雲上逛逛・$kWebPlayShort';

/// Turns a picture of the island into a postcard: cropped to the view finder,
/// optionally in an instant-camera frame with caption and date.
class Postcard {
  static const width = 1200.0;
  static const side = 64.0, foot = 210.0;

  /// The finished [CardShape.story] and [CardShape.square] pictures are this wide.
  static const sharedWidth = 1080.0;

  /// Width over height of the view finder, so that what is inside it is exactly
  /// what ends up in the picture.
  static double photoAspect(CardShape shape, {required bool frame}) {
    final r = shape.ratio;
    if (r == null) return 4 / 5;
    return frame ? (width - 2 * side) / (width / r - side - foot) : r;
  }

  /// Size of the finished picture for a view finder of the given shape.
  static Size sizeFor(double aspect, {required bool frame, CardShape shape = CardShape.photo}) {
    final r = shape.ratio;
    if (r != null) return Size(sharedWidth, (sharedWidth / r).roundToDouble());
    final inner = frame ? width - 2 * side : width;
    return Size(width, (inner / aspect + (frame ? side + foot : 0)).roundToDouble());
  }

  static String stampOf(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  /// [crop] is in pixels of [shot].
  ///
  /// [wood] turns the frame into the warm study one: its colour is the line
  /// around the picture (a collected frame brings its series' colour).
  static Future<ui.Image> compose(ui.Image shot, Rect crop, {required bool frame, DateTime? stamp, String caption = '雲海空島', Color? wood, CardShape shape = CardShape.photo}) async {
    final out = sizeFor(crop.width / crop.height, frame: frame, shape: shape);
    // drawn on a [width] wide sheet, then scaled to the size that goes out
    final scale = shape.ratio == null ? 1.0 : sharedWidth / width;
    final size = out / scale;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec, Offset.zero & out)..scale(scale);
    final photo = frame ? Rect.fromLTWH(side, side, width - 2 * side, size.height - side - foot) : Offset.zero & size;
    if (frame && wood != null) {
      _woodBehind(c, size, photo, wood);
    } else if (frame) {
      c.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFFFBF3));
      // paper: a hair of warm light from the upper left
      c.drawRect(
          Offset.zero & size,
          Paint()
            ..shader = ui.Gradient.linear(Offset.zero, Offset(size.width, size.height), const [Color(0x00F3E3CC), Color(0x33E9D2B4)]));
    }
    c
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(photo, Radius.circular(frame ? 10 : 0)))
      ..drawImageRect(shot, crop, photo, Paint()..filterQuality = FilterQuality.high);
    if (frame) {
      // soft vignette and a slightly faded look
      c.drawRect(
          photo,
          Paint()
            ..shader = ui.Gradient.radial(photo.center, photo.longestSide * 0.72, const [Color(0x00000000), Color(0x00000000), Color(0x2B5B3F66)], const [0, 0.62, 1]));
      c.drawRect(photo, Paint()..color = const Color(0x0FFFE3C2));
    }
    c.restore();

    // a story is covered at the very top and bottom by the app showing it
    final clear = !frame && shape == CardShape.story ? 190.0 : 0.0;
    _plaque(c, photo.bottomLeft + Offset(frame ? 22 : 40, -(frame ? 22 : 40) - clear));

    void write(String t, Offset at, double px, Color color, {bool right = false, List<Shadow>? shadows}) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontSize: px, color: color, fontWeight: FontWeight.w700, letterSpacing: px * 0.04, shadows: shadows)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: width * 0.62);
      tp.paint(c, right ? at - Offset(tp.width, 0) : at);
    }

    if (frame) {
      final y = photo.bottom + 66;
      write(caption, Offset(side + 14, y), 52, const Color(0xFF6B5475));
      for (final (dx, r, a) in [(0.0, 9.0, 0.9), (30.0, 6.0, 0.6), (54.0, 4.0, 0.4)]) {
        c.drawCircle(Offset(side + 22 + dx, y + 92), r, Paint()..color = const Color(0xFFF2C14E).withValues(alpha: a));
      }
      if (stamp != null) _postmark(c, Offset(width - side - 106, photo.bottom + foot / 2 - 4), stamp, const Color(0xFF9A5F55));
    } else if (stamp != null) {
      _postmark(c, Offset(width - 126, size.height - 126 - clear), stamp, const Color(0xFFFFEBC2));
    }
    final pic = rec.endRecording();
    try {
      return await pic.toImage(out.width.round(), out.height.round());
    } finally {
      pic.dispose();
    }
  }

  /// The small wooden sign: whose island this is, and where to try it.
  static void _plaque(Canvas c, Offset bottomLeft) {
    TextPainter words(String t, double px, Color color, FontWeight w) => TextPainter(
          text: TextSpan(text: t, style: TextStyle(fontSize: px, color: color, fontWeight: w)),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: 560);
    final name = words(kCardName, 40, const Color(0xFFFFEBC2), FontWeight.w900);
    final title = words(kCardTitle, 26, const Color(0xFFFFF4E8), FontWeight.w700);
    final invite = words(kCardInvite, 25, const Color(0xFFF8E4A8), FontWeight.w600);
    final w = math.max(name.width + 16 + title.width, invite.width) + 44;
    final box = Rect.fromLTWH(bottomLeft.dx, bottomLeft.dy - 108, w, 108);
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(16));
    c
      ..drawRRect(shape, Paint()..color = const Color(0xE66E4C31))
      ..drawRRect(
          shape.deflate(5),
          Paint()
            ..color = const Color(0xFFD8B063)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5);
    name.paint(c, box.topLeft + const Offset(22, 13));
    title.paint(c, box.topLeft + Offset(38 + name.width, 24));
    invite.paint(c, box.topLeft + const Offset(22, 62));
  }

  /// Warm wood around parchment, with brass at the corners.
  static void _woodBehind(Canvas c, Size size, Rect photo, Color accent) {
    final all = Offset.zero & size;
    c.drawRect(all, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(size.width, size.height), const [Color(0xFF9B7048), Color(0xFF6E4C31)]));
    final grain = Paint()
      ..color = const Color(0x1F3A2414)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    for (var y = 11.0; y < size.height; y += 23) {
      c.drawPath(Path()..moveTo(0, y)..cubicTo(size.width * 0.3, y - 7, size.width * 0.65, y + 8, size.width, y - 2), grain);
    }
    final paper = Rect.fromLTRB(24, 24, size.width - 24, size.height - 24);
    c.drawRRect(RRect.fromRectAndRadius(paper, const Radius.circular(14)), Paint()..color = const Color(0xFFF7EBD2));
    c.drawRRect(
        RRect.fromRectAndRadius(photo.inflate(9), const Radius.circular(15)),
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7);
    final brass = Paint()..color = const Color(0xFFD8B063);
    for (final (o, dx, dy) in [(all.topLeft, 1.0, 1.0), (all.topRight, -1.0, 1.0), (all.bottomLeft, 1.0, -1.0), (all.bottomRight, -1.0, -1.0)]) {
      c.drawPath(Path()..moveTo(o.dx, o.dy)..lineTo(o.dx + 62 * dx, o.dy)..lineTo(o.dx, o.dy + 62 * dy)..close(), brass);
      c.drawCircle(o + Offset(17 * dx, 17 * dy), 6, Paint()..color = const Color(0xFF7A5530));
    }
  }

  /// A round postmark: where and when.
  static void _postmark(Canvas c, Offset centre, DateTime d, Color ink) {
    c
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(-0.12);
    final ring = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    c.drawCircle(Offset.zero, 82, ring);
    c.drawCircle(Offset.zero, 70, ring..strokeWidth = 1.8);
    void middle(String t, double dy, double px) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontSize: px, color: ink, fontWeight: FontWeight.w800)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, Offset(-tp.width / 2, dy - tp.height / 2));
    }

    middle('LUMI', -40, 24);
    middle(stampOf(d), 0, 24);
    middle('雲海郵局', 39, 21);
    final wave = Paint()
      ..color = ink.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final dy in [-24.0, 0.0, 24.0]) {
      c.drawPath(Path()..moveTo(-170, dy)..quadraticBezierTo(-151, dy - 9, -132, dy)..quadraticBezierTo(-113, dy + 9, -90, dy), wave);
    }
    c.restore();
  }

  static Future<Uint8List> png(ui.Image img) async => (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();

  static String fileName(DateTime n) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'LUMI_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}${two(n.second)}.png';
  }

  /// The view finder in the middle of the screen; 4:5 unless a shape asks
  /// otherwise. Never more than half the screen high.
  static Rect finder(Size screen, [double aspect = 4 / 5]) {
    final w = math.min(screen.width - 40, screen.height * 0.50 * aspect);
    return Rect.fromCenter(center: Offset(screen.width / 2, screen.height * 0.38), width: w, height: w / aspect);
  }
}

/// Saves to the gallery or opens the share sheet (see host_io / host_web).
class PhotoFiles {
  /// True when saved, false when the user cancelled.
  static Future<bool> save(Uint8List png, String name) => hostSavePhoto(png, name);
  static Future<bool> share(Uint8List png, String name) => hostSharePhoto(png, name);
}
