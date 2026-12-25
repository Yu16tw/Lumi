// The picture-book cards: round corners everywhere, no cut ones left, the
// inner line only in the two books, and large letters still fit.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/data.dart';
import 'package:lumi/widgets/notice_ui.dart';
import 'package:lumi/widgets/study.dart';
import 'package:lumi/widgets/ui.dart';

double radiusOf(StudyBorder b, Size s) => b.radiusIn(Offset.zero & s);

void main() {
  const big = Size(320, 200);

  test('corners: cards 16, small plates 12, dialogs about 19, buttons 14', () {
    expect(radiusOf(const StudyBorder(), big), 16);
    expect(radiusOf(const StudyBorder(cut: Wood.chip), big), 12);
    expect(radiusOf(const StudyBorder(cut: 12), big), 19);
    expect(radiusOf(const StudyBorder(cut: Wood.button), big), 14);
    expect(radiusOf(const StudyBorder(), const Size(100, 20)), 10, reason: 'never more than half a side');
  });

  test('the corner is really round, and the line is light wood', () {
    final path = const StudyBorder().getOuterPath(Offset.zero & big);
    // inside a cut corner of 9, outside a round one of 16
    expect(path.contains(const Offset(5.5, 4.5)), isTrue);
    expect(path.contains(const Offset(3, 3)), isFalse);
    expect(const StudyBorder().side.color, Wood.line);
    expect(const StudyBorder().inner, isFalse);
    final card = studyPaper();
    expect(card.color, Lumi.cream);
    expect((card.shape as StudyBorder).inner, isFalse);
  });

  test('every Material button is rounded by 14', () {
    final theme = studyTheme();
    final shapes = [
      theme.filledButtonTheme.style!.shape!.resolve({}),
      theme.elevatedButtonTheme.style!.shape!.resolve({}),
      theme.outlinedButtonTheme.style!.shape!.resolve({}),
      theme.textButtonTheme.style!.shape!.resolve({}),
      theme.iconButtonTheme.style!.shape!.resolve({}),
      theme.floatingActionButtonTheme.shape,
    ];
    for (final s in shapes) {
      expect((s! as RoundedRectangleBorder).borderRadius, BorderRadius.circular(14));
    }
  });

  test('no cut corners are left anywhere', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      expect(f.readAsStringSync(), isNot(contains('BeveledRectangleBorder')), reason: f.path);
    }
  });

  testWidgets('a book leaf keeps the inner line, other cards do not', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Column(children: [
      SoftCard(key: Key('plain'), child: Text('卡片')),
      SoftCard(key: Key('leaf'), book: true, child: Text('書頁')),
    ])));
    bool inner(String key) {
      final box = tester.widget<Container>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(Container)));
      return ((box.decoration! as ShapeDecoration).shape as StudyBorder).inner;
    }

    expect(inner('plain'), isFalse);
    expect(inner('leaf'), isTrue);
  });

  for (final scale in const [1.0, 1.15, 1.3, 1.95]) {
    testWidgets('shared cards and buttons fit a narrow phone at x$scale', (tester) async {
      tester.view.physicalSize = const Size(360, 640) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: studyTheme(),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Scaffold(
          body: ListView(padding: const EdgeInsets.all(Wood.margin), children: [
            const SoftCard(child: Text('今天也慢慢來就好，做完一件是一件。')),
            NoteCard(tint: Lumi.pink, onTap: () {}, child: const Text('喝一杯溫開水，順便站起來走一走伸展一下')),
            const Wrap(children: [StatusChip(OccStatus.done), Chip2('雲朵村落', color: Lumi.deepLavender)]),
            PillTabs(labels: const ['今日', '全部委託', '紀錄'], index: 0, onChanged: (_) {}),
            BookmarkTabs(labels: const ['第一章', '第二章', '第三章', '第四章', '第五章', '第六章'], selected: 1, onTap: (_) {}),
            SoftChoice(label: '藥物提醒', selected: true, onTap: () {}),
            PuffyButton(label: '星光委託所', icon: Icons.mail_rounded, onTap: () {}),
            FilledButton(onPressed: () {}, child: const Text('知道了，今天就先這樣')),
            const SpeechBubble('歡迎回來，雲朵都在等你。'),
            const HintBubble(text: '點一下建築，看看它在做什麼。'),
          ]),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });
  }
}
