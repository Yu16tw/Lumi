// 1.5.0 comfort: vibrations, status shapes and the soft camera.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cues.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/island/camera_glide.dart';
import 'package:lumi/widgets/status_mark.dart';

import 'management_screens.dart';

void main() {
  testWidgets('haptics: off means never, each moment has its feel, not too fast', (tester) async {
    final felt = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'HapticFeedback.vibrate') felt.add('${c.arguments}'.split('.').last);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    var now = DateTime(2026, 12, 23, 9);
    hapticClock = () => now;
    addTearDown(() => hapticClock = DateTime.now);
    final w = World();
    await w.open(tester);
    void later() => now = now.add(const Duration(seconds: 1));
    for (final c in [Cue.place, Cue.harvest, Cue.noticeDone, Cue.medTaken, Cue.noticeSkip, Cue.noticeSnooze, Cue.invalid]) {
      later();
      cue(c);
    }
    expect(felt, ['lightImpact', 'lightImpact', 'mediumImpact', 'mediumImpact'], reason: 'skipping, putting off and mistakes stay still');
    felt.clear();
    later();
    touch();
    now = now.add(const Duration(milliseconds: 40));
    touch();
    now = now.add(const Duration(milliseconds: 60));
    touch();
    expect(felt, ['selectionClick', 'selectionClick']);
    felt.clear();
    await tester.runAsync(() => Services.store.prefs.setHaptics(false));
    for (final c in Cue.values) {
      later();
      cue(c);
    }
    later();
    touch(Feel.medium);
    expect(felt, isEmpty);
    await w.close(tester);
  });

  test('haptics: only cues.dart talks to the motor', () {
    final callers = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.readAsStringSync().contains('HapticFeedback.')) f.path.replaceAll('\\', '/'),
    ];
    expect(callers, ['lib/core/cues.dart']);
  });

  testWidgets('status marks differ in shape once every colour is the same', (tester) async {
    final shapes = <OccStatus, List<bool>>{};
    for (final s in OccStatus.values) {
      final rec = ui.PictureRecorder();
      StatusMarkPainter(s, Colors.black).paint(Canvas(rec), const Size.square(32));
      final px = (await tester.runAsync(() async => (await (await rec.endRecording().toImage(32, 32)).toByteData())!))!;
      // only where ink is: the white tick inside "done" counts as a hole
      shapes[s] = [for (var i = 0; i < 32 * 32; i++) px.getUint8(i * 4 + 3) > 127 && px.getUint8(i * 4) < 127];
    }
    for (final a in OccStatus.values) {
      for (final b in OccStatus.values) {
        if (a.index >= b.index) continue;
        var apart = 0;
        for (var i = 0; i < 32 * 32; i++) {
          if (shapes[a]![i] != shapes[b]![i]) apart++;
        }
        expect(apart, greaterThan(100), reason: '$a / $b');
      }
    }
  });

  testWidgets('status marks and the medicine capsule speak', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
        home: Column(children: [StatusMark(OccStatus.done, color: Colors.black), MedMark()])));
    expect(find.bySemanticsLabel(statusLabels[OccStatus.done]!), findsOneWidget);
    expect(find.bySemanticsLabel('用藥'), findsOneWidget);
    expect(find.text('藥'), findsOneWidget);
    handle.dispose();
  });

  test('camera glide: exact ends, soft start and stop, longer for a longer way', () {
    final g = CameraGlide(from: Offset.zero, to: const Offset(1000, 500), fromZoom: 1, toZoom: 2);
    expect(g.at(0), (Offset.zero, 1.0));
    expect(g.at(g.seconds), (const Offset(1000, 500), 2.0));
    expect(g.at(99), (const Offset(1000, 500), 2.0));
    final step = g.seconds / 20;
    double way(int i) => g.at(i * step).$1.dx;
    expect(way(1) - way(0), lessThan((way(11) - way(10)) / 5));
    expect(way(20) - way(19), lessThan((way(11) - way(10)) / 5));
    for (var i = 1; i <= 20; i++) {
      expect(way(i), inInclusiveRange(way(i - 1), 1000));
    }
    expect(CameraGlide.secondsFor(0), 0.45);
    expect(CameraGlide.secondsFor(99999), 0.9);
  });
}
