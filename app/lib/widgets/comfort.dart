import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/services.dart';
import '../core/store.dart';

/// Applies the comfort settings to the whole app, on every page at once:
/// fewer moving things, and a soft but stronger contrast.
class Comfort extends StatefulWidget {
  final Widget child;
  final AppStore? store;
  const Comfort({super.key, required this.child, this.store});

  /// From evening to early morning the whole app is a little dimmer and warmer,
  /// if the player leaves that switched on.
  static bool isNight(DateTime now) => now.hour >= 19 || now.hour < 6;

  /// Takes more blue than red, and little enough that text keeps its contrast.
  static const nightMatrix = <double>[
    0.90, 0, 0, 0, 0, //
    0, 0.86, 0, 0, 0,
    0, 0, 0.79, 0, 0,
    0, 0, 0, 1, 0,
  ];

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

  /// The phone's font size times LUMI's own, never above [kMaxText] and never
  /// below what the phone asks for.
  static const kMaxText = 2.0;
  static TextScaler scaled(TextScaler phone, int percent) {
    if (percent == 100) return phone;
    final own = phone.scale(14) / 14;
    return TextScaler.linear(math.max(own, math.min(own * percent / 100, kMaxText)));
  }

  @override
  State<Comfort> createState() => _ComfortState();
}

// The hour is looked at again when the app comes back and when anything changes,
// so there is no timer running.
class _ComfortState extends State<Comfort> with WidgetsBindingObserver {
  static const _none = ColorFilter.mode(Color(0x00000000), BlendMode.dst);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store ?? (Services.ready ? Services.store : null);
    if (s == null) return widget.child;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final mq = MediaQuery.of(context), p = s.prefs;
        final still = mq.disableAnimations || p.reducedMotion;
        // the filters always stay in the tree, so switching never loses a page
        return MediaQuery(
          data: mq.copyWith(textScaler: Comfort.scaled(mq.textScaler, p.textSize), disableAnimations: still, highContrast: mq.highContrast || p.highContrast),
          child: ColorFiltered(
            colorFilter: p.highContrast ? const ColorFilter.matrix(Comfort.matrix) : _none,
            child: ColorFiltered(
              colorFilter: p.nightSoft && Comfort.isNight(s.clock()) ? const ColorFilter.matrix(Comfort.nightMatrix) : _none,
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}
