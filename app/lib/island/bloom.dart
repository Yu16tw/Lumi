import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Soft halos around windows, lamps and crystals. For every kind of building one
/// small blurred copy of its light layer is made once and added over the
/// picture, so there is no blur and no extra layer while playing, and the halo
/// never flickers.
class GlowStamps {
  static const side = 128, most = 40;

  /// Room around the sprite, as a share of its side.
  static const margin = 0.25;

  final Map<String, ui.Image> _stamps = {};
  int get length => _stamps.length;
  int get bytes => _stamps.length * side * side * 4;

  /// Adds the halo of [id] over the sprite that covers [sprite]; [light] is its
  /// emissive picture, only read the first time.
  void paint(Canvas canvas, String id, ui.Image light, Rect sprite, double strength) {
    if (strength <= 0.004) return;
    var stamp = _stamps.remove(id);
    stamp ??= _bake(light);
    _stamps[id] = stamp; // the most recently used is last
    if (_stamps.length > most) _stamps.remove(_stamps.keys.first)!.dispose();
    canvas.drawImageRect(
        stamp,
        Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
        sprite.inflate(sprite.width * margin),
        Paint()
          ..blendMode = BlendMode.plus
          ..filterQuality = FilterQuality.low
          ..color = Color.fromRGBO(0, 0, 0, strength.clamp(0.0, 1.0)));
  }

  static ui.Image _bake(ui.Image light) {
    final r = ui.PictureRecorder();
    const inner = side / (1 + 2 * margin), edge = inner * margin;
    Canvas(r).drawImageRect(
        light,
        Rect.fromLTWH(0, 0, light.width.toDouble(), light.height.toDouble()),
        const Rect.fromLTWH(edge, edge, inner, inner),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5, tileMode: TileMode.decal)
          // a quarter of the way to cream, so that no light turns neon
          ..colorFilter = const ColorFilter.matrix(<double>[
            0.75, 0, 0, 0, 63.75, //
            0, 0.75, 0, 0, 61,
            0, 0, 0.75, 0, 58,
            0, 0, 0, 1, 0,
          ]));
    final picture = r.endRecording(), image = picture.toImageSync(side, side);
    picture.dispose();
    return image;
  }

  void clear() {
    for (final s in _stamps.values) {
      s.dispose();
    }
    _stamps.clear();
  }
}
