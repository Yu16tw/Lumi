import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/data.dart';
import 'package:lumi/widgets/welcome_back.dart';

void main() {
  test('greets only after more than 48 hours', () {
    final now = DateTime(2026, 12, 23, 12);
    int at(Duration d) => now.subtract(d).millisecondsSinceEpoch;
    expect(shouldWelcomeBack(null, now), isFalse);
    expect(shouldWelcomeBack(at(const Duration(hours: 48)), now), isFalse);
    expect(shouldWelcomeBack(at(const Duration(hours: 48, minutes: 1)), now), isTrue);
    expect(shouldWelcomeBack(at(const Duration(days: -3)), now), isFalse, reason: 'clock set back');
  });

  test('every friend has lines and none of them blames or counts', () {
    expect(kWelcomeLines.keys.toSet(), {for (final c in creatures) c.id});
    final bad = RegExp('又|還沒|怎麼|快點|應該|天沒|好久|忘|連續|落後|終於');
    for (final l in kWelcomeLines.values.expand((v) => v)) {
      expect(bad.hasMatch(l), isFalse, reason: l);
    }
    expect(kWelcomeLines[pickWelcome(Random(1)).friend], isNotNull);
  });

  testWidgets('fits 360x760 at 130 % text and answers both buttons', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var island = 0, closed = 0;
    for (final e in kWelcomeLines.entries) {
      final line = e.value.reduce((a, b) => a.length > b.length ? a : b);
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 760), textScaler: TextScaler.linear(1.3)),
          child: Scaffold(body: WelcomeBackCard(friend: e.key, line: line, onIsland: () => island++, onClose: () => closed++)),
        ),
      ));
      expect(tester.takeException(), isNull, reason: e.key);
    }
    await tester.tap(find.byKey(const Key('welcome-island')));
    await tester.tap(find.byKey(const Key('welcome-stay')));
    expect((island, closed), (1, 1));
  });
}
