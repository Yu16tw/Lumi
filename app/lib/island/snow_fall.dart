/// Snowfall of the 雪絨 look: three depths of soft flakes over the picture, in
/// screen coordinates. Where a flake is comes from the clock alone, so there
/// are no particle objects, and each depth is one atlas call.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// One depth of the snow. Radii and drift are screen pixels, [fall] the seconds
/// a flake takes to cross the screen.
class SnowDepth {
  final int count, lightCount;
  final double minR, maxR, minFall, maxFall, alpha, drift;

  /// How much of the camera's movement this depth follows: what is near slides
  /// past faster than what is far.
  final double parallax;

  /// The wide soft flake close to the eye, instead of the small round one.
  final bool soft;
  const SnowDepth(this.count, this.lightCount, this.minR, this.maxR, this.minFall, this.maxFall, this.alpha,
      {required this.drift, required this.parallax, this.soft = false});
}

/// Far, middle, near. Power saving and the whole-island view use [SnowDepth.lightCount].
const kSnowDepths = [
  SnowDepth(24, 10, 1.2, 1.8, 16, 20, 0.45, drift: 6, parallax: 0.04),
  SnowDepth(18, 4, 2.2, 3.2, 11, 14, 0.65, drift: 8, parallax: 0.10),
  SnowDepth(6, 0, 4.0, 5.5, 8, 10, 0.40, drift: 10, parallax: 0.20, soft: true),
];

class SnowFall {
  static const _side = 64, _margin = 12.0;
  ui.Image? _flake, _bokeh;
  final List<Float32List> _at = [for (final d in kSnowDepths) Float32List(d.count * 4)];
  final List<Float32List> _src = [
    for (final d in kSnowDepths)
      Float32List.fromList([for (var i = 0; i < d.count; i++) ...[0, 0, _side.toDouble(), _side.toDouble()]]),
  ];

  /// For tests: flakes of each depth in the last frame, and where they were.
  final List<int> drawn = [0, 0, 0];
  Float32List positions(int depth) => Float32List.sublistView(_at[depth], 0, drawn[depth] * 4);

  static double _hash(int a, int b) {
    final v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// Cream in the middle, a breath of lilac around it: it shows against a pale
  /// sky and snow as well as against the night.
  static ui.Image _dot(List<ui.Color> colors, List<double> stops) {
    const mid = ui.Offset(_side / 2, _side / 2);
    final r = ui.PictureRecorder();
    ui.Canvas(r).drawCircle(mid, _side / 2, ui.Paint()..shader = ui.Gradient.radial(mid, _side / 2, colors, stops));
    final p = r.endRecording(), i = p.toImageSync(_side, _side);
    p.dispose();
    return i;
  }

  /// [time] and [pan] stay at zero for "fewer moving things": the flakes then
  /// hang still. [light] is power saving or the far view; [density] 0..1.
  void paint(ui.Canvas c, ui.Size view, double time, {required bool light, required double density, ui.Offset pan = ui.Offset.zero}) {
    _flake ??= _dot(const [ui.Color(0xFFFFF4E8), ui.Color(0xFFFFF4E8), ui.Color(0xD9B4A6E0), ui.Color(0x00B4A6E0)], const [0, 0.52, 0.74, 1]);
    _bokeh ??= _dot(const [ui.Color(0xF2FFF4E8), ui.Color(0xB3FFF4E8), ui.Color(0x73B4A6E0), ui.Color(0x00B4A6E0)], const [0, 0.42, 0.72, 1]);
    final w = view.width + 2 * _margin, h = view.height + 2 * _margin;
    for (var k = 0; k < kSnowDepths.length; k++) {
      final d = kSnowDepths[k];
      final n = ((light ? d.lightCount : d.count) * density.clamp(0.0, 1.0)).round();
      drawn[k] = n;
      if (n == 0) continue;
      final at = _at[k];
      for (var i = 0; i < n; i++) {
        final seed = i + 101 * k;
        final r = d.minR + (d.maxR - d.minR) * _hash(seed, 1);
        final fall = d.minFall + (d.maxFall - d.minFall) * _hash(seed, 2);
        final phase = 2 * math.pi * _hash(seed, 3);
        // two slow swings of different length, together never more than [drift]
        final sway = d.drift * (0.7 * math.sin(time * (0.35 + 0.3 * _hash(seed, 4)) + phase) + 0.3 * math.sin(time * 0.9 + 2 * phase));
        // evenly across the width, so that the flakes never bunch up
        final x = ((i + _hash(seed, 9)) / n * w + sway - pan.dx * d.parallax) % w - _margin;
        final y = ((_hash(seed, 5) + time / fall) * h - pan.dy * d.parallax) % h - _margin;
        // the sprite's soft edge lies outside the radius
        final s = r * 2.7 / _side;
        at
          ..[i * 4] = s
          ..[i * 4 + 1] = 0
          ..[i * 4 + 2] = x - s * _side / 2
          ..[i * 4 + 3] = y - s * _side / 2;
      }
      c.drawRawAtlas(d.soft ? _bokeh! : _flake!, Float32List.sublistView(at, 0, n * 4), Float32List.sublistView(_src[k], 0, n * 4), null, null, null,
          ui.Paint()
            ..color = ui.Color.fromRGBO(0, 0, 0, d.alpha)
            ..filterQuality = ui.FilterQuality.low);
    }
  }

  void dispose() {
    _flake?.dispose();
    _bokeh?.dispose();
    _flake = _bokeh = null;
  }
}
