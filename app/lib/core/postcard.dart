import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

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
  static Future<ui.Image> compose(ui.Image shot, Rect crop, {required bool frame, DateTime? stamp, String caption = '雲海空島'}) async {
    final size = sizeFor(crop.width / crop.height, frame: frame);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec, Offset.zero & size);
    final photo = frame ? Rect.fromLTWH(side, side, width - 2 * side, size.height - side - foot) : Offset.zero & size;
    if (frame) {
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
      if (stamp != null) write(stampOf(stamp), Offset(width - side - 14, y + 8), 40, const Color(0xFFD9906A), right: true);
      for (final (dx, r, a) in [(0.0, 9.0, 0.9), (30.0, 6.0, 0.6), (54.0, 4.0, 0.4)]) {
        c.drawCircle(Offset(side + 22 + dx, y + 92), r, Paint()..color = const Color(0xFFF2C14E).withValues(alpha: a));
      }
    } else if (stamp != null) {
      write(stampOf(stamp), Offset(width - 40, size.height - 84), 40, const Color(0xFFFFE3B0), right: true, shadows: const [Shadow(color: Color(0x99503A58), blurRadius: 10)]);
    }
    final pic = rec.endRecording();
    try {
      return await pic.toImage(size.width.round(), size.height.round());
    } finally {
      pic.dispose();
    }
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

/// Saves to the gallery or opens Android's share sheet. No storage permission:
/// MediaStore on Android 10 and newer, the document picker before that.
class PhotoFiles {
  static const _ch = MethodChannel('lumi/photo');

  /// True when saved, false when the user cancelled.
  static Future<bool> save(Uint8List png, String name) async => await _ch.invokeMethod<bool>('save', {'name': name, 'bytes': png}) ?? false;
  static Future<bool> share(Uint8List png, String name) async => await _ch.invokeMethod<bool>('share', {'name': name, 'bytes': png}) ?? false;
}
