// The ten pairs with scenes of their own, the mood stickers and the keepsake
// card, and both games on a small phone with large text.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/duets.dart';
import 'package:lumi/core/moods.dart';
import 'package:lumi/core/notes.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/theatre.dart';
import 'package:lumi/screens/minigame_greenhouse.dart';
import 'package:lumi/screens/minigame_stargaze.dart';
import 'package:lumi/screens/note_keepsake.dart';
import 'package:lumi/screens/notes.dart';
import 'package:lumi/widgets/comfort.dart';
import 'package:lumi/widgets/study.dart';

import 'management_screens.dart';
import 'support.dart';

/// Makes [Random] always take the duet branch, then count upwards.
class _First implements Random {
  _First(this.scene);
  final int scene;
  @override
  double nextDouble() => 0;
  @override
  int nextInt(int max) => scene % max;
  @override
  bool nextBool() => false;
}

Finder k(String key) => find.byKey(Key(key));

void main() {
  test('ten pairs, every friend in two, short and guilt-free lines', () {
    expect(duets, hasLength(10));
    expect({for (final d in duets) ({d.first, d.second}.toList()..sort()).join('+')}, hasLength(10));
    final seen = <String, int>{};
    final lines = <String>{};
    for (final d in duets) {
      seen.update(d.first, (v) => v + 1, ifAbsent: () => 1);
      seen.update(d.second, (v) => v + 1, ifAbsent: () => 1);
      for (final s in d.scenes) {
        expect(s, hasLength(3));
        for (final l in s) {
          expect(l.length, lessThanOrEqualTo(30), reason: l);
          expect(lines.add(l), isTrue, reason: 'said twice: $l');
          expect(RegExp('還沒|快點|應該|怎麼又|連續|落後|失敗').hasMatch(l), isFalse, reason: l);
        }
      }
    }
    expect(seen.keys.toSet(), noteFriends.toSet());
    expect(seen.values, everyElement(2));
  });

  test('the same friend keeps its own lines whoever walked up', () {
    for (final d in duets) {
      final a = skitFor(d.first, d.second, _First(0)), b = skitFor(d.second, d.first, _First(0));
      expect([for (final l in a) l.line], d.scenes[0]);
      expect([for (final l in b) l.line], d.scenes[0]);
      expect([for (final l in a) l.who], [0, 1, 0]);
      expect([for (final l in b) l.who], [1, 0, 1]);
    }
    expect(skitFor('lumia', 'puffy', Random(1)), hasLength(3), reason: 'other pairs as before');
  });

  test('a sticker: put on, changed, taken off, carried by a backup', () async {
    final prefs = await testPrefs();
    final day = DateTime(2026, 12, 23, 9);
    expect(prefs.moodOn(day), isNull);
    await prefs.setMood(day, 'calm');
    expect(prefs.moodOn(day.add(const Duration(hours: 10)))?.id, 'calm');
    expect(prefs.moodOn(day.add(const Duration(days: 1))), isNull);
    expect(prefs.exportAll()['mood_stickers'], isA<String>());
    await prefs.setMood(day, null);
    expect(prefs.moodOn(day), isNull);
    await prefs.sp.setString('mood_stickers', 'not json');
    expect(prefs.moodOn(day), isNull);
    expect({for (final m in moods) m.friend}, noteFriends.toSet());
  });

  Widget page(Widget home) => MaterialApp(theme: studyTheme(), builder: (_, child) => Comfort(child: child!), home: home);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  for (final calm in [false, true]) {
    testWidgets('stickers, card and games on 360x760 at 130% (calm: $calm)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final w = World();
      await w.open(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(() async {
        await Services.store.prefs.setTextSize(130);
        await Services.store.prefs.setReducedMotion(calm);
      });

      await tester.pumpWidget(page(const NotesScreen()));
      await settle(tester);
      await tester.tap(k('mood-toggle'));
      await settle(tester);
      await tester.ensureVisible(k('mood-grumpy'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(k('mood-grumpy'));
      await settle(tester);
      expect(Services.store.prefs.moodOn(w.clock.now)?.id, 'grumpy');
      expect(find.text('今天：悶悶的'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final note = Note(title: '很長的標題' * 6, content: '很長的內容' * 60, moodCreatureId: 'noah', createdAt: w.clock.now.millisecondsSinceEpoch);
      await tester.pumpWidget(page(NoteKeepsake(key: UniqueKey(), note: note)));
      await settle(tester);
      expect(k('keepsake-card'), findsOneWidget);
      expect(find.text('悶悶的'), findsOneWidget);
      await tester.tapAt(const Offset(4, 400));
      await settle(tester);
      expect(tester.takeException(), isNull);

      for (final game in <Widget>[GreenhouseScreen(life: w.life, seconds: 2), StargazeScreen(life: w.life, seconds: 2)]) {
        await tester.pumpWidget(page(KeyedSubtree(key: UniqueKey(), child: game)));
        await settle(tester);
        await tester.tap(k('minigame-start'));
        for (var i = 0; i < 60 && k('minigame-reward').evaluate().isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(k('minigame-reward'), findsOneWidget);
        expect(k('minigame-shower'), calm ? findsNothing : findsOneWidget);
        await settle(tester);
        expect(tester.takeException(), isNull);
      }
      await w.close(tester);
    });
  }
}
