import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Three soft shadows of clouds that wander over the island from left to right.
/// One small picture is made when first needed and only stamped afterwards.
class CloudShadows {
  static const speed = 6.0; // world pixels per second
  static const _margin = 450.0;

  /// Width, height as a share of the island, start as a share of the way.
  static const _three = [(760.0, 0.24, 0.22), (620.0, 0.52, 0.56), (880.0, 0.74, 0.84)];

  ui.Image? _soft;

  /// Where the three lie at [time] over an island that covers [land].
  static List<Rect> places(Rect land, double time) {
    final span = land.width + 2 * _margin;
    return [
      for (final (w, y, start) in _three)
        Rect.fromCenter(center: Offset(land.left - _margin + (start * span + speed * time) % span, land.top + land.height * y), width: w, height: w / 2),
    ];
  }

  void paint(Canvas c, {required Path coast, required Rect view, required double time, required Color color, required double alpha}) {
    if (alpha < 0.004) return;
    final there = [for (final r in places(coast.getBounds(), time)) if (r.overlaps(view)) r];
    if (there.isEmpty) return;
    final soft = _soft ??= _bake();
    final paint = Paint()
      ..filterQuality = FilterQuality.low
      ..colorFilter = ColorFilter.mode(color.withValues(alpha: alpha), BlendMode.srcIn);
    c.save();
    c.clipPath(coast); // a shadow falls on land, not on the sky beside it
    for (final r in there) {
      c.drawImageRect(soft, const Rect.fromLTWH(0, 0, 128, 64), r, paint);
    }
    c.restore();
  }

  /// A few overlapping soft ovals, so that it looks like a cloud, not a spot.
  static ui.Image _bake() {
    final r = ui.PictureRecorder(), c = Canvas(r);
    for (final (x, y, radius) in const [(44.0, 34.0, 30.0), (68.0, 27.0, 27.0), (86.0, 37.0, 27.0), (62.0, 40.0, 24.0)]) {
      final at = Offset(x, y);
      c.drawCircle(at, radius, Paint()..shader = ui.Gradient.radial(at, radius, const [Color(0xFFFFFFFF), Color(0xB3FFFFFF), Color(0x00FFFFFF)], const [0, 0.55, 1]));
    }
    final picture = r.endRecording(), image = picture.toImageSync(128, 64);
    picture.dispose();
    return image;
  }

  void dispose() {
    _soft?.dispose();
    _soft = null;
  }
}
