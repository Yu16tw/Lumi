import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// What an hour does to the air: the two sides of the clouds, where the light
/// comes from, how the corners fall off and how strong the cloud shadows are.
/// Travels with Lighting, so it fades between the hours as the light does.
class HourMood {
  final Color cloudLit, cloudShade;

  /// Laid over the upper left; its alpha is the strength.
  final Color key;

  /// The picture is multiplied by this in the corners, by white in the middle.
  final Color corner;
  final double cloudShadow;
  const HourMood(this.cloudLit, this.cloudShade, this.key, this.corner, this.cloudShadow);

  static const dawn = HourMood(Color(0xFFF8EDE2), Color(0xFFE6CFE0), Color(0x1AF4D7E5), Color(0xFFF1E6F0), 0.05);
  static const day = HourMood(Color(0xFFF8F6F2), Color(0xFFC3CBEA), Color(0x0CFFF4E8), Color(0xFFE9E9F2), 0.07);
  static const dusk = HourMood(Color(0xFFF4D4C2), Color(0xFFAE93C0), Color(0x26F4CDBB), Color(0xFFDCC8DA), 0.05);
  static const night = HourMood(Color(0xFF8E88C4), Color(0xFF35315E), Color(0x0DD9C9F2), Color(0xFFC8C5E5), 0);

  static HourMood lerp(HourMood a, HourMood b, double t) => HourMood(
      Color.lerp(a.cloudLit, b.cloudLit, t)!,
      Color.lerp(a.cloudShade, b.cloudShade, t)!,
      Color.lerp(a.key, b.key, t)!,
      Color.lerp(a.corner, b.corner, t)!,
      a.cloudShadow + (b.cloudShadow - a.cloudShadow) * t);
}

/// Two gradients over the finished world: soft corners, then the light of the hour.
void paintCinema(Canvas c, Size size, HourMood m) {
  final all = Offset.zero & size, half = all.center.distance;
  const white = Color(0xFFFFFFFF);
  c.drawRect(
      all,
      Paint()
        ..blendMode = BlendMode.modulate
        ..shader = ui.Gradient.radial(all.center, half, [white, white, m.corner], const [0, 0.45, 1]));
  c.drawRect(
      all,
      Paint()
        // laid over, not added: nothing gets brighter than the light itself
        ..shader = ui.Gradient.linear(Offset.zero, all.bottomRight * 0.6, [m.key, m.key.withValues(alpha: 0)]));
}
