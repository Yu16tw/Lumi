import 'package:flutter/material.dart';

import '../core/services.dart';
import '../core/store.dart';

/// Applies the comfort settings to the whole app, on every page at once:
/// fewer moving things, and a soft but stronger contrast.
class Comfort extends StatelessWidget {
  final Widget child;
  final AppStore? store;
  const Comfort({super.key, required this.child, this.store});

  /// How much darker everything below white gets.
  static const strength = 1.45;

  /// White stays white, everything else moves away from it: pale text becomes
  /// easy to read while the pastel mood stays.
  static const matrix = <double>[
    strength, 0, 0, 0, 255 * (1 - strength), //
    0, strength, 0, 0, 255 * (1 - strength),
    0, 0, strength, 0, 255 * (1 - strength),
    0, 0, 0, 1, 0,
  ];

  static Color seen(Color c) {
    double f(double v) => (1 - (1 - v) * strength).clamp(0.0, 1.0);
    return Color.from(alpha: c.a, red: f(c.r), green: f(c.g), blue: f(c.b));
  }

  @override
  Widget build(BuildContext context) {
    final s = store ?? (Services.ready ? Services.store : null);
    if (s == null) return child;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final mq = MediaQuery.of(context), p = s.prefs;
        final still = mq.disableAnimations || p.reducedMotion;
        // the filter always stays in the tree, so switching it never loses a page
        return MediaQuery(
          data: mq.copyWith(disableAnimations: still, highContrast: mq.highContrast || p.highContrast),
          child: ColorFiltered(
            colorFilter: p.highContrast ? const ColorFilter.matrix(matrix) : const ColorFilter.mode(Color(0x00000000), BlendMode.dst),
            child: child,
          ),
        );
      },
    );
  }
}
