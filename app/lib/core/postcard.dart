import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';

import 'host.dart';

/// Turns a picture of the island into a postcard: cropped to the view finder,
/// optionally in an instant-camera frame with caption and date.
class Postcard {
  static const width = 1200.0;
  static const side = 64.0, foot = 210.0;

  /// Size of the finished picture for a view finder of the given shape.
  static Size sizeFor(double aspect, {required bool frame}) {
    final inner = frame ? width - 2 * side : width;
    return Size(width, (inner / aspect + (frame ? side + foot : 0)).roundToDouble());
  }

  static String stampOf(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  /// [crop] is in pixels of [shot].
  ///
  /// [wood] turns the frame into the warm study one: its colour is the line
  /// around the picture (a collected frame brings its series' colour).
  static Future<ui.Image> compose(ui.Image shot, Rect crop, {required bool frame, DateTime? stamp, String caption = '雲海空島', Color? wood}) async {
    final size = sizeFor(crop.width / crop.height, frame: frame);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec, Offset.zero & size);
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
      _postmark(c, Offset(width - 126, size.height - 126), stamp, const Color(0xFFFFEBC2));
    }
    final pic = rec.endRecording();
    try {
      return await pic.toImage(size.width.round(), size.height.round());
    } finally {
      pic.dispose();
    }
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

  /// The view finder in the middle of the screen, 4:5 like an instant photo.
  static Rect finder(Size screen) {
    final w = math.min(screen.width - 40, screen.height * 0.50 * 4 / 5);
    return Rect.fromCenter(center: Offset(screen.width / 2, screen.height * 0.38), width: w, height: w * 5 / 4);
  }
}

/// Saves to the gallery or opens the share sheet (see host_io / host_web).
class PhotoFiles {
  /// True when saved, false when the user cancelled.
  static Future<bool> save(Uint8List png, String name) => hostSavePhoto(png, name);
  static Future<bool> share(Uint8List png, String name) => hostSharePhoto(png, name);
}
