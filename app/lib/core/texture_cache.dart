import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart';

/// Decoded-image LRU for the island.
///
/// * Budget: 256 MB of decoded pixels by default (never above 384 MB).
/// * An image that has not been on screen for [idleEvict] (5 s) is disposed.
/// * Over budget, the least recently *seen* images go first; images seen in
///   the current frame are only dropped if the hard cap is exceeded.
/// * A frame that fails to load is remembered as missing, so the game draws
///   its soft silhouette instead of retrying every frame (and never crashes).
///
/// Generic over the image type so the policy is unit-testable without a GPU.
class TextureCache<T extends Object> {
  TextureCache({
    required this.load,
    required this.sizeOf,
    required this.release,
    this.budgetBytes = defaultBudget,
    this.maxBytes = hardCap,
    this.idleEvict = const Duration(seconds: 5),
    this.maxInFlight = 4,
    DateTime Function()? clock,
  })  : assert(budgetBytes <= maxBytes),
        clock = clock ?? DateTime.now;

  static const defaultBudget = 256 * 1024 * 1024;
  static const hardCap = 384 * 1024 * 1024;

  final Future<T?> Function(String key) load;
  final int Function(T image) sizeOf;
  final void Function(T image) release;
  final int budgetBytes;
  final int maxBytes;
  final Duration idleEvict;
  final int maxInFlight;
  final DateTime Function() clock;

  final LinkedHashMap<String, _Entry<T>> _map = LinkedHashMap();
  final Set<String> _missing = {};
  final Set<String> _inFlight = {};
  final Queue<String> _queue = Queue();
  int _bytes = 0;

  /// Bytes of pictures held elsewhere (the ground's textures), which count
  /// against the same budget.
  int reserved = 0;

  /// Bytes lent to a page that covers the island; see [lend].
  int _lent = 0;
  int _frame = 0;
  bool _disposed = false;

  int get bytes => _bytes;
  int get length => _map.length;
  int get missingCount => _missing.length;
  bool contains(String key) => _map.containsKey(key);
  bool isMissing(String key) => _missing.contains(key);
  Iterable<String> get keys => _map.keys;

  /// Call once per rendered frame before the [get] calls of that frame.
  void beginFrame() => _frame++;

  /// The image if decoded (and marks it seen); otherwise queues a load and
  /// returns null so the caller can draw a fallback.
  T? get(String key, {bool request = true}) {
    final e = _map.remove(key);
    if (e != null) {
      e.lastSeen = clock();
      e.frame = _frame;
      _map[key] = e; // most recently used goes to the end
      return e.image;
    }
    if (request) this.request(key);
    return null;
  }

  /// Queues a decode without touching LRU order (prefetch of the next frame).
  void request(String key) {
    if (_disposed || _map.containsKey(key) || _missing.contains(key) || _inFlight.contains(key)) return;
    if (_queue.contains(key)) return;
    _queue.add(key);
    _pump();
  }

  void _pump() {
    while (!_disposed && _inFlight.length < maxInFlight && _queue.isNotEmpty) {
      final key = _queue.removeFirst();
      _inFlight.add(key);
      load(key).then((img) {
        _inFlight.remove(key);
        if (_disposed) {
          if (img != null) release(img);
          return;
        }
        if (img == null) {
          _missing.add(key);
        } else {
          _insert(key, img);
        }
        _pump();
      }, onError: (Object _) {
        _inFlight.remove(key);
        _missing.add(key);
        _pump();
      });
    }
  }

  void _insert(String key, T img) {
    final old = _map.remove(key);
    if (old != null) {
      _bytes -= old.bytes;
      release(old.image);
    }
    final e = _Entry(img, sizeOf(img), clock(), _frame);
    _map[key] = e;
    _bytes += e.bytes;
    _trim();
  }

  /// After a pause of the game: time spent away does not count as idle.
  void wake() {
    final now = clock();
    for (final e in _map.values) {
      e.lastSeen = now;
    }
  }

  /// Leaves [bytes] of the budget to the page that covers the island; 0 takes
  /// them back. Behind that page nothing counts as being on screen.
  void lend(int bytes) {
    if (_lent == bytes) return;
    _lent = bytes;
    beginFrame();
    _trim();
  }

  /// Housekeeping: idle eviction and budget trimming. Cheap; call every tick.
  void sweep() {
    final now = clock();
    final stale = [
      for (final e in _map.entries)
        if (now.difference(e.value.lastSeen) > idleEvict) e.key,
    ];
    for (final k in stale) {
      _evict(k);
    }
    _trim();
  }

  void _trim() {
    if (_bytes + reserved + _lent <= budgetBytes) return;
    // 1) least recently seen images that are not on screen this frame
    for (final k in _map.keys.toList()) {
      if (_bytes + reserved + _lent <= budgetBytes) return;
      if (_map[k]!.frame != _frame) _evict(k);
    }
    // 2) hard cap: even on-screen images go (the game falls back to silhouettes)
    for (final k in _map.keys.toList()) {
      if (_bytes + reserved + _lent <= maxBytes) return;
      _evict(k);
    }
  }

  void _evict(String key) {
    final e = _map.remove(key);
    if (e == null) return;
    _bytes -= e.bytes;
    release(e.image);
  }

  /// Forget failures (e.g. after new assets were installed).
  void clearMissing() => _missing.clear();

  void clear() {
    for (final e in _map.values) {
      release(e.image);
    }
    _map.clear();
    _queue.clear();
    _bytes = 0;
  }

  void dispose() {
    _disposed = true;
    clear();
  }
}

class _Entry<T> {
  _Entry(this.image, this.bytes, this.lastSeen, this.frame);
  final T image;
  final int bytes;
  DateTime lastSeen;
  int frame;
}

/// Keys carry the decode scale: `path@1` full size, `path@2` half size, so a
/// zoomed-out island uses a quarter of the memory per frame.
String textureKey(String asset, int downscale) => '$asset@$downscale';

Future<ui.Image> _whole(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// [image] at 1 / [down] of its size, smoothly; the large one is released.
/// For the web: that engine does not know the size of a picture before it is
/// decoded (asking throws), and shrinks without smoothing.
ui.Image shrunk(ui.Image image, int down) {
  if (down <= 1) return image;
  final w = (image.width / down).round(), h = (image.height / down).round();
  final r = ui.PictureRecorder();
  ui.Canvas(r).drawImageRect(image, ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..filterQuality = ui.FilterQuality.medium);
  final p = r.endRecording(), small = p.toImageSync(w, h);
  p.dispose();
  image.dispose();
  return small;
}

/// Asset loader for [TextureCache]: decodes with a target size when asked for
/// a reduced copy. Returns null for a missing asset instead of throwing.
Future<ui.Image?> loadAssetImage(String key, {AssetBundle? bundle}) async {
  final at = key.lastIndexOf('@');
  final asset = at < 0 ? key : key.substring(0, at);
  final down = at < 0 ? 1 : int.tryParse(key.substring(at + 1)) ?? 1;
  try {
    final data = await (bundle ?? rootBundle).load(asset);
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (kIsWeb) return shrunk(await _whole(bytes), down);
    final buf = await ui.ImmutableBuffer.fromUint8List(bytes);
    final desc = await ui.ImageDescriptor.encoded(buf);
    final codec = await desc.instantiateCodec(
        targetWidth: down > 1 ? (desc.width / down).round() : null,
        targetHeight: down > 1 ? (desc.height / down).round() : null);
    final frame = await codec.getNextFrame();
    codec.dispose();
    desc.dispose();
    buf.dispose();
    return frame.image;
  } catch (e) {
    debugPrint('picture $key: $e');
    return null;
  }
}

TextureCache<ui.Image> imageTextureCache({int budgetBytes = TextureCache.defaultBudget}) => TextureCache<ui.Image>(
      load: loadAssetImage,
      sizeOf: (i) => i.width * i.height * 4,
      release: (i) => i.dispose(),
      budgetBytes: budgetBytes,
    );
