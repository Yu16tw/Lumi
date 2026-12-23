/// Warm little lights of the 雪絨 look, on the pines along the shore and on
/// short strings by the paths. They breathe slowly and never blink.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Where the lights hang in the picture of the pine (0..1), four swags from the
/// top down. Every point lies on the tree (tested against the picture).
const kPineSwags = <List<ui.Offset>>[
  [ ui.Offset(0.4361, 0.3007), ui.Offset(0.474, 0.3294), ui.Offset(0.526, 0.332), ui.Offset(0.557, 0.3187) ],
  [ ui.Offset(0.381, 0.4337), ui.Offset(0.4323, 0.4606), ui.Offset(0.4776, 0.4718), ui.Offset(0.5259, 0.4758), ui.Offset(0.5741, 0.4698), ui.Offset(0.6224, 0.4537) ],
  [ ui.Offset(0.3645, 0.57), ui.Offset(0.4097, 0.5899), ui.Offset(0.4548, 0.6042), ui.Offset(0.5017, 0.6234), ui.Offset(0.5452, 0.6158), ui.Offset(0.5955, 0.6076), ui.Offset(0.6355, 0.6049), ui.Offset(0.6806, 0.591) ],
  [ ui.Offset(0.3146, 0.6977), ui.Offset(0.3698, 0.7178), ui.Offset(0.397, 0.7277), ui.Offset(0.4382, 0.7373), ui.Offset(0.4794, 0.7433), ui.Offset(0.5191, 0.7467), ui.Offset(0.5712, 0.7336), ui.Offset(0.592, 0.731), ui.Offset(0.6441, 0.7336), ui.Offset(0.6927, 0.7178) ],
];

/// How many trees are lit at once.
const kLitTrees = 12, kLitTreesLight = 6;

// champagne, berry pink, cream: five, two, three of every ten
const _bulbs = [
  ui.Color(0xFFF8E4A8), ui.Color(0xFFFFF4E8), ui.Color(0xFFF8E4A8), ui.Color(0xFFF2B8CF), ui.Color(0xFFF8E4A8), //
  ui.Color(0xFFFFF4E8), ui.Color(0xFFF8E4A8), ui.Color(0xFFF2B8CF), ui.Color(0xFFF8E4A8), ui.Color(0xFFFFF4E8),
];

ui.Color bulbColor(int i) => _bulbs[i % _bulbs.length];

/// Brightness of one light: a slow breath of 12 % each way, every light on its
/// own beat. [calm] holds it still.
double breath(int i, double time, {required bool calm}) => calm ? 1 : 1 + 0.12 * math.sin(time * 1.1 + i * 2.39996);

/// Collects lights and draws them together: one atlas call for the bulbs and,
/// after dusk, one for their glow.
class Lights {
  static const _side = 32;
  ui.Image? _bulb, _glow;
  final List<double> _at = [];
  final List<int> _colors = [];

  int get length => _colors.length;

  static ui.Image _dot(List<ui.Color> colors, List<double> stops) {
    const mid = ui.Offset(_side / 2, _side / 2);
    final r = ui.PictureRecorder();
    ui.Canvas(r).drawCircle(mid, _side / 2, ui.Paint()..shader = ui.Gradient.radial(mid, _side / 2, colors, stops));
    final p = r.endRecording(), i = p.toImageSync(_side, _side);
    p.dispose();
    return i;
  }

  /// One light at [at] (world), [r] its radius.
  void add(ui.Offset at, double r, int i, double time, {required bool calm}) {
    final s = r * 2 / _side;
    _at.addAll([s, 0, at.dx - r, at.dy - r]);
    final b = bulbColor(i), k = (breath(i, time, calm: calm) / 1.12).clamp(0.0, 1.0);
    _colors.add(b.withValues(alpha: k).toARGB32());
  }

  void draw(ui.Canvas c, double night) {
    final n = _colors.length;
    if (n == 0) return;
    // a matte ball: full in the middle, a soft edge
    _bulb ??= _dot(const [ui.Color(0xFFFFFFFF), ui.Color(0xF2FFFFFF), ui.Color(0x00FFFFFF)], const [0, 0.72, 1]);
    _glow ??= _dot(const [ui.Color(0x55FFFFFF), ui.Color(0x1FFFFFFF), ui.Color(0x00FFFFFF)], const [0, 0.4, 1]);
    final at = Float32List.fromList(_at), colors = Int32List.fromList(_colors);
    final src = Float32List(n * 4);
    for (var i = 0; i < n; i++) {
      src[i * 4 + 2] = src[i * 4 + 3] = _side.toDouble();
    }
    c.drawRawAtlas(_bulb!, at, src, colors, ui.BlendMode.modulate, null, ui.Paint()..filterQuality = ui.FilterQuality.low);
    if (night > 0) {
      final wide = Float32List(n * 4);
      for (var i = 0; i < n; i++) {
        final s = at[i * 4] * 3.2, half = at[i * 4] * _side / 2;
        wide
          ..[i * 4] = s
          ..[i * 4 + 2] = at[i * 4 + 2] + half - s * _side / 2
          ..[i * 4 + 3] = at[i * 4 + 3] + half - s * _side / 2;
      }
      c.drawRawAtlas(_glow!, wide, src, colors, ui.BlendMode.modulate, null,
          ui.Paint()
            ..blendMode = ui.BlendMode.plus
            ..color = ui.Color.fromRGBO(0, 0, 0, 0.6 * night.clamp(0.0, 1.0))
            ..filterQuality = ui.FilterQuality.low);
    }
    _at.clear();
    _colors.clear();
  }

  void dispose() {
    _bulb?.dispose();
    _glow?.dispose();
    _bulb = _glow = null;
  }
}

/// A short string sagging between two posts: six lights by a path or a lamp.
void hangString(ui.Canvas c, Lights lights, ui.Offset from, ui.Offset to, int seed, double time, {required bool calm}) {
  final post = ui.Paint()
    ..color = const ui.Color(0xFF9C7A5A)
    ..strokeWidth = 1.4;
  const tall = ui.Offset(0, 17);
  c.drawLine(from, from - tall, post);
  c.drawLine(to, to - tall, post);
  final a = from - tall, b = to - tall, mid = ui.Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + 9);
  c.drawPath(
      ui.Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy),
      ui.Paint()
        ..color = const ui.Color(0x996F7F6A)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 0.8);
  for (var i = 0; i < 6; i++) {
    final t = (i + 0.5) / 6, u = 1 - t;
    final at = ui.Offset(u * u * a.dx + 2 * u * t * mid.dx + t * t * b.dx, u * u * a.dy + 2 * u * t * mid.dy + t * t * b.dy);
    lights.add(at + const ui.Offset(0, 1.6), 2.1, seed + i, time, calm: calm);
  }
}
