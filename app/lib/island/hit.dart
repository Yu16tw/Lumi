import 'dart:typed_data';

/// Which parts of a picture are really there, on a small grid. A building is
/// tapped where it is seen, not in a box around it.
class SpriteMask {
  static const side = 64;
  final Uint8List _solid;
  SpriteMask._(this._solid);

  /// [rgba] holds [w] x [h] pixels, four bytes each. Faint shadows and halos
  /// (alpha below [threshold]) do not count.
  factory SpriteMask.fromRgba(Uint8List rgba, int w, int h, {int threshold = 96}) {
    final solid = Uint8List(side * side);
    for (var y = 0; y < h; y++) {
      final row = y * side ~/ h * side;
      for (var x = 0; x < w; x++) {
        if (rgba[(y * w + x) * 4 + 3] >= threshold) solid[row + x * side ~/ w] = 1;
      }
    }
    return SpriteMask._(solid);
  }

  /// [u] and [v] run from 0 to 1 across the picture; outside of it is empty.
  bool at(double u, double v) {
    if (u < 0 || v < 0 || u >= 1 || v >= 1) return false;
    return _solid[(v * side).floor() * side + (u * side).floor()] == 1;
  }
}
