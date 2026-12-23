import 'dart:ui';

/// One move of the camera with a soft start and a soft end: pure sums, so it
/// can be tested without a game.
class CameraGlide {
  final Offset from, to;
  final double fromZoom, toZoom, seconds;

  /// Without [seconds] the time grows with the way, from 0.45 to 0.9 s.
  CameraGlide({required this.from, required this.to, required this.fromZoom, required this.toZoom, double? seconds})
      : seconds = seconds ?? secondsFor((to - from).distance);

  static double secondsFor(double distance) => (0.45 + distance / 4000).clamp(0.45, 0.9);

  static double ease(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    final u = -2 * t + 2;
    return t < 0.5 ? 4 * t * t * t : 1 - u * u * u / 2;
  }

  /// Where the camera is [elapsed] seconds after the start.
  (Offset, double) at(double elapsed) {
    if (elapsed >= seconds) return (to, toZoom);
    final k = ease(elapsed / seconds);
    return (Offset.lerp(from, to, k)!, fromZoom + (toZoom - fromZoom) * k);
  }
}
