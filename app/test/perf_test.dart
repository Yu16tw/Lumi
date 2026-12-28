import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/perf.dart';
import 'package:lumi/widgets/perf_hud.dart';

void main() {
  test('frame figures: rate, percentiles, missed frames, pauses left out', () {
    final s = FrameStats();
    var at = Duration.zero;
    for (var i = 0; i < 101; i++) {
      s.frame(at);
      at += Duration(milliseconds: i == 50 ? 100 : 20);
    }
    expect(s.frames, 100);
    expect(s.dropped, 1);
    expect(s.p50, 20);
    expect(s.p95, 20);
    expect(s.fps, closeTo(1000 * 100 / 2080, 0.01));
    s.frame(at + const Duration(minutes: 5)); // came back from the background
    expect(s.frames, 100);
    s.reset();
    expect(s.fps, 0);
    expect(s.line(), contains('掉幀 0/0'));
  });

  testWidgets('the meter is hidden until it is switched on', (t) async {
    addTearDown(() => Perf.on.value = false);
    await t.pumpWidget(const MaterialApp(home: PerfHud(child: Scaffold(body: Text('page')))));
    expect(find.byKey(const Key('perf-hud')), findsNothing);
    Perf.on.value = true;
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('perf-hud')), findsOneWidget);
    expect(find.textContaining('FPS'), findsOneWidget);
    Perf.on.value = false;
    await t.pump();
    expect(find.byKey(const Key('perf-hud')), findsNothing);
  });
}
