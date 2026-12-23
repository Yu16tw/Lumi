import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'ground_tone.dart';
import 'island_game.dart' show Lighting;

/// Soft contact shadows: a tight dark core where something touches the ground and
/// a wide faint skirt, pushed a little away from the light (upper left). Both
/// shapes are blurred once when first needed and only stamped afterwards.
abstract final class ContactShadow {
  static const _size = 128.0;
  static ui.Image? _dot, _diamond;

  static ui.Image get dot => _dot ??= _bake(_size, _size, (c) {
        const mid = Offset(_size / 2, _size / 2);
        c.drawCircle(mid, _size / 2, Paint()..shader = ui.Gradient.radial(mid, _size / 2,
            const [Color(0xFFFFFFFF), Color(0xE6FFFFFF), Color(0x00FFFFFF)], const [0, 0.55, 1]));
      });

  /// The footprint of a building, its edge softened.
  static ui.Image get diamond => _diamond ??= _bake(_size, _size / 2, (c) {
        const w = _size, h = _size / 2, m = 0.10;
        c.drawPath(
            Path()..addPolygon(const [Offset(w / 2, h * m), Offset(w * (1 - m), h / 2), Offset(w / 2, h * (1 - m)), Offset(w * m, h / 2)], true),
            Paint()
              ..color = const Color(0xFFFFFFFF)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      });

  static ui.Image _bake(double w, double h, void Function(Canvas c) paint) {
    final r = ui.PictureRecorder();
    paint(Canvas(r));
    final picture = r.endRecording(), image = picture.toImageSync(w.toInt(), h.toInt());
    picture.dispose();
    return image;
  }

  static void _stamp(Canvas c, ui.Image shape, Offset at, double w, double h, Color color) {
    c.drawImageRect(
        shape,
        Rect.fromLTWH(0, 0, shape.width.toDouble(), shape.height.toDouble()),
        Rect.fromCenter(center: at, width: w, height: h),
        Paint()
          ..filterQuality = FilterQuality.low
          ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn));
  }

  /// Under a building whose footprint is [w] x [h] around [at]. The baked shape
  /// keeps a margin of a tenth for its soft edge, hence the factor of 1.25.
  static void building(Canvas c, Offset at, double w, double h, Lighting l, {double alpha = 1}) {
    _stamp(c, diamond, at + const Offset(6, 4), w * 1.18 * 1.25, h * 1.18 * 1.25, shade(l, 0.24 * alpha));
    _stamp(c, diamond, at + const Offset(0, 2), w * 1.02 * 1.25, h * 1.02 * 1.25, shade(l, 0.40 * alpha));
  }

  /// Under a friend; [lift] is how far it is off the ground.
  static void friend(Canvas c, Offset feet, Lighting l, {double lift = 0}) {
    final a = (1 - lift / 28).clamp(0.35, 1.0), spread = 1 + 0.25 * (lift / 14).clamp(0.0, 1.0);
    _stamp(c, dot, feet + const Offset(3, 1), 42 * spread, 19 * spread, shade(l, 0.22 * a));
    _stamp(c, dot, feet, 25, 11, shade(l, 0.42 * a));
  }

  /// Under a tree, shrub or stone of the coast that is [width] wide.
  static void prop(Canvas c, Offset foot, double width, Color color, double strength) {
    _stamp(c, dot, foot + const Offset(4, 2), width * 0.84, width * 0.36, color.withValues(alpha: 0.18 * strength));
    _stamp(c, dot, foot + const Offset(1, 1), width * 0.54, width * 0.23, color.withValues(alpha: 0.34 * strength));
  }
}
