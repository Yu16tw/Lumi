import 'package:flutter/foundation.dart';

/// Numbers about smoothness, so that "it feels fine" can be replaced by figures.
class FrameStats {
  /// A gap longer than this is a frame that was visibly missed (two beats at 60 Hz).
  static const dropMs = 33.4;
  static const window = 600;

  final List<double> _gaps = [];
  final List<double> _work = [];
  Duration? _last;
  int dropped = 0, frames = 0;

  void frame(Duration at) {
    final last = _last;
    _last = at;
    if (last == null) return;
    final ms = (at - last).inMicroseconds / 1000;
    // a pause in the background is not a slow frame
    if (ms <= 0 || ms > 2000) return;
    frames++;
    if (ms > dropMs) dropped++;
    _add(_gaps, ms);
  }

  /// Time the app itself needed for a frame (build and raster).
  void work(double ms) => _add(_work, ms);

  static void _add(List<double> l, double v) {
    l.add(v);
    if (l.length > window) l.removeAt(0);
  }

  static double _at(List<double> l, double q) {
    if (l.isEmpty) return 0;
    final s = [...l]..sort();
    return s[((s.length - 1) * q).round()];
  }

  double get fps {
    if (_gaps.isEmpty) return 0;
    return 1000 * _gaps.length / _gaps.reduce((a, b) => a + b);
  }

  double get p50 => _at(_gaps, 0.50);
  double get p95 => _at(_gaps, 0.95);
  double get workP50 => _at(_work, 0.50);
  double get workP95 => _at(_work, 0.95);

  void reset() {
    _gaps.clear();
    _work.clear();
    _last = null;
    dropped = frames = 0;
  }

  String line() => 'FPS ${fps.toStringAsFixed(1)}｜間隔 p50 ${p50.toStringAsFixed(1)} p95 ${p95.toStringAsFixed(1)} ms'
      '｜掉幀 $dropped/$frames｜運算 p50 ${workP50.toStringAsFixed(1)} p95 ${workP95.toStringAsFixed(1)} ms';
}

/// Switch of the on-screen meter. It is off unless somebody asks for it
/// (settings, or `?perf=1` in the address of the web version).
class Perf {
  static final on = ValueNotifier<bool>(kIsWeb && Uri.base.queryParameters['perf'] == '1');

  /// What the screen on top wants to add, e.g. the picture memory of the island.
  static String Function()? extra;
}
