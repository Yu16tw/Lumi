import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter/painting.dart';

/// Words drawn on the island are laid out once and painted many times. Cleared
/// when a font arrives late (the web), so that nothing stays as empty boxes.
class TextCache {
  TextCache({this.most = 64});
  final int most;
  Listenable? _fonts;
  bool _asked = false;

  void _listen() {
    if (_asked) return;
    _asked = true;
    try {
      _fonts = PaintingBinding.instance.systemFonts..addListener(clear);
    } catch (_) {
      // a test that paints without an app: no fonts arrive there
    }
  }

  final Map<Object, TextPainter> _laid = {};
  int get length => _laid.length;

  /// How often something had to be laid out.
  int layouts = 0;

  TextPainter of(Object key, TextPainter Function() lay) {
    _listen();
    var tp = _laid.remove(key);
    if (tp == null) {
      tp = lay();
      layouts++;
      if (_laid.length >= most) _laid.remove(_laid.keys.first)!.dispose();
    }
    return _laid[key] = tp; // the most recently used is last
  }

  void clear() {
    for (final t in _laid.values) {
      t.dispose();
    }
    _laid.clear();
  }

  void dispose() {
    _fonts?.removeListener(clear);
    _asked = false;
    clear();
  }
}
