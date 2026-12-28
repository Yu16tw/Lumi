import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/perf.dart';

/// A small meter over the app. Tap: start counting again. Long press: copy the
/// figures, to send them along with a test report.
class PerfHud extends StatefulWidget {
  final Widget child;
  const PerfHud({super.key, required this.child});

  @override
  State<PerfHud> createState() => _PerfHudState();
}

class _PerfHudState extends State<PerfHud> {
  static final stats = FrameStats();
  static bool _hooked = false;
  Timer? _tick;
  String _text = '量測中…';
  int _beats = 0;

  @override
  void initState() {
    super.initState();
    Perf.on.addListener(_switch);
    _switch();
  }

  @override
  void dispose() {
    Perf.on.removeListener(_switch);
    _tick?.cancel();
    super.dispose();
  }

  void _switch() {
    _tick?.cancel();
    _tick = null;
    if (Perf.on.value) {
      if (!_hooked) {
        _hooked = true; // frame callbacks can not be taken back, so only once
        SchedulerBinding.instance.addPersistentFrameCallback((at) {
          if (Perf.on.value) stats.frame(at);
        });
        SchedulerBinding.instance.addTimingsCallback((List<FrameTiming> all) {
          if (!Perf.on.value) return;
          for (final t in all) {
            stats.work((t.buildDuration.inMicroseconds + t.rasterDuration.inMicroseconds) / 1000);
          }
        });
      }
      stats.reset();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _show());
    }
    if (mounted) setState(() {});
  }

  void _show() {
    final size = MediaQuery.of(context).size, dpr = MediaQuery.devicePixelRatioOf(context);
    final extra = Perf.extra?.call() ?? '';
    final text = '${stats.line()}\n${size.width.round()}×${size.height.round()} @${dpr.toStringAsFixed(2)}${extra.isEmpty ? '' : '｜$extra'}';
    if (++_beats % 5 == 0) debugPrint('perf: ${text.replaceAll('\n', '｜')}');
    setState(() => _text = text);
  }

  @override
  Widget build(BuildContext context) => Stack(textDirection: TextDirection.ltr, children: [
        widget.child,
        if (Perf.on.value)
          Positioned(
            left: 6,
            bottom: MediaQuery.paddingOf(context).bottom + 96,
            child: GestureDetector(
              key: const Key('perf-hud'),
              onTap: () {
                stats.reset();
                setState(() => _text = '重新量測…');
              },
              onLongPress: () => Clipboard.setData(ClipboardData(text: _text)),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 280),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(color: const Color(0xCC2A1D14), borderRadius: BorderRadius.circular(8)),
                child: Text(_text,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 10.5, color: Color(0xFFFFF4E8), height: 1.35, decoration: TextDecoration.none)),
              ),
            ),
          ),
      ]);
}
