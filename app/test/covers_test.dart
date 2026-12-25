// The cover cards: at most three, gentle words, swiped by hand only.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cozy/covers.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/widgets/cover_card.dart';
import 'package:lumi/widgets/study.dart';

void main() {
  test('season, market and room; the festival only when it is wanted', () {
    for (var d = 0; d < 366; d++) {
      final covers = coversFor(DateTime(2027, 1, 1 + d));
      expect([for (final c in covers) c.kind], CoverKind.values);
      expect({for (final c in covers) c.friend}, hasLength(3));
      for (final c in covers) {
        expect(friendSpecs, contains(c.friend));
      }
    }
    final winter = DateTime(2026, 12, 25);
    expect(coversFor(winter).first.title, '冬日雪燈節');
    expect(coversFor(winter).first.line, '雪落得很慢。雪燈節每年都會回來。');
    expect(coversFor(winter, festivals: false).first.title, '冬天');
    expect(coversFor(DateTime(2027, 5, 20)).first.title, '春天');
  });

  Future<void> show(WidgetTester tester, Widget cards, {double text = 1}) async {
    tester.view.physicalSize = const Size(360, 640) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: studyTheme(),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text), disableAnimations: true), child: child!),
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: Column(children: [cards]))),
    ));
  }

  testWidgets('large text fits, nothing turns by itself, a swipe and a tap work', (tester) async {
    var market = 0;
    await show(tester, CoverCards(now: DateTime(2026, 12, 25), onMarket: () => market++, onRoom: () {}), text: 1.3);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(minutes: 1));
    expect(find.byKey(const Key('cover-season')).hitTestable(), findsOneWidget);

    for (final name in ['market', 'room']) {
      await tester.drag(find.byKey(const Key('cover-cards')), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // the line is shown in full
      final line = coversFor(DateTime(2026, 12, 25)).firstWhere((c) => c.kind.name == name).line;
      final text = tester.renderObject<RenderParagraph>(find.text(line));
      expect(text.didExceedMaxLines, isFalse);
      if (name == 'market') {
        await tester.tap(find.byKey(const Key('cover-market')));
        expect(market, 1);
      }
    }
  });

  testWidgets('cards nobody can open are left out', (tester) async {
    await show(tester, CoverCards(now: DateTime(2027, 5, 20)));
    expect(find.byKey(const Key('cover-season')), findsOneWidget);
    await tester.drag(find.byKey(const Key('cover-cards')), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cover-market')), findsNothing);
    expect(find.byKey(const Key('cover-room')), findsNothing);
  });
}
