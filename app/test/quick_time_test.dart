// W2: the quick time chips and the rules behind them.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/quick_time.dart';
import 'package:lumi/widgets/quick_time_chips.dart';
import 'package:lumi/widgets/study.dart';

void main() {
  DateTime at(int h, int m, [int day = 25]) => DateTime(2026, 12, day, h, m);
  DateTime? of(QuickTime k, DateTime now) => resolveQuickTime(k, now);

  test('every kind at the edges of the day', () {
    // now, an hour on, tonight, the coming morning
    final table = [
      (at(0, 30), at(1, 30), at(20, 0), at(9, 0)),
      (at(10, 0), at(11, 0), at(20, 0), at(9, 0, 26)),
      (at(19, 29), at(20, 30), at(20, 0), at(9, 0, 26)),
      (at(19, 30), at(20, 30), at(21, 30), at(9, 0, 26)),
      (at(21, 30), at(22, 30), null, at(9, 0, 26)),
      (at(21, 31), at(22, 35), null, at(9, 0, 26)),
      (at(23, 30), at(0, 30, 26), null, at(9, 0, 26)),
    ];
    for (final (now, hour, tonight, morning) in table) {
      expect(of(QuickTime.inOneHour, now), hour, reason: '$now');
      expect(of(QuickTime.tonight, now), tonight, reason: '$now');
      expect(of(QuickTime.tomorrowMorning, now), morning, reason: '$now');
      expect(of(QuickTime.pick, now), isNull);
    }
  });

  test('an hour on rounds up to five minutes, seconds included', () {
    expect(of(QuickTime.inOneHour, DateTime(2026, 12, 25, 10, 0, 1)), at(11, 5));
    expect(of(QuickTime.inOneHour, at(10, 56)), at(12, 0));
  });

  test('before five the morning is today', () {
    expect(of(QuickTime.tomorrowMorning, at(4, 59)), at(9, 0));
    expect(quickTimeLabel(QuickTime.tomorrowMorning, at(4, 59)), '今天早上 09:00');
    expect(of(QuickTime.tomorrowMorning, at(5, 0)), at(9, 0, 26));
    expect(quickTimeLabel(QuickTime.tomorrowMorning, at(5, 0)), '明天早上 09:00');
  });

  test('month, year and leap day roll over', () {
    final eve = DateTime(2026, 12, 31, 23, 30);
    expect(of(QuickTime.inOneHour, eve), DateTime(2027, 1, 1, 0, 30));
    expect(of(QuickTime.tomorrowMorning, eve), DateTime(2027, 1, 1, 9));
    expect(quickTimeLabel(QuickTime.inOneHour, eve), '1 小時後 明天 00:30');
    expect(of(QuickTime.tomorrowMorning, DateTime(2027, 4, 30, 12)), DateTime(2027, 5, 1, 9));
    expect(of(QuickTime.tomorrowMorning, DateTime(2028, 2, 28, 12)), DateTime(2028, 2, 29, 9));
  });

  test('labels say the real time', () {
    expect(quickTimeLabel(QuickTime.inOneHour, at(10, 0)), '1 小時後 11:00');
    expect(quickTimeLabel(QuickTime.tonight, at(19, 30)), '今天晚上 21:30');
    expect(quickTimeLabel(QuickTime.pick, at(10, 0)), '選時間');
    expect(quickTimeLabel(QuickTime.pick, at(10, 0), picked: at(14, 0)), '今天 14:00');
    expect(quickTimeLabel(QuickTime.pick, at(10, 0), picked: at(14, 0, 28)), '12/28 14:00');
    expect(quickTimeLabel(QuickTime.pick, at(10, 0), picked: DateTime(2027, 1, 3, 8, 5)), '2027/1/3 08:05');
  });

  test('a pick is asked again when saving', () {
    final first = QuickPick.initial(at(10, 0));
    expect(first, QuickPick(QuickTime.inOneHour, at(11, 0)));
    expect(first.timeAt(at(10, 20)), at(11, 20));
    expect(QuickPick(QuickTime.tonight, at(21, 30)).timeAt(at(22, 0)), isNull);
    expect(QuickPick(QuickTime.pick, at(14, 0, 28)).timeAt(at(22, 0)), at(14, 0, 28));
  });

  Future<List<QuickPick>> show(WidgetTester tester, DateTime now, {double scale = 1, DateTime? chosen}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final picks = <QuickPick>[];
    QuickPick? selected = QuickPick.initial(now);
    await tester.pumpWidget(MaterialApp(
      theme: studyTheme(),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 640), textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => QuickTimeChips(
              now: now,
              selected: selected,
              chooseTime: (_, _) async => chosen,
              onSelected: (p) => set(() {
                picks.add(p);
                selected = p;
              }),
            ),
          ),
        ),
      ),
    ));
    return picks;
  }

  testWidgets('chips: tapping chooses, late at night tonight is gone', (tester) async {
    final picks = await show(tester, at(10, 0), chosen: at(14, 0, 28));
    await tester.tap(find.text('今天晚上 20:00'));
    await tester.tap(find.text('選時間'));
    await tester.pump();
    expect(picks, [QuickPick(QuickTime.tonight, at(20, 0)), QuickPick(QuickTime.pick, at(14, 0, 28))]);
    expect(find.text('12/28 14:00'), findsOneWidget);

    await show(tester, at(21, 31));
    expect(find.textContaining('今天晚上'), findsNothing);
    expect(find.text('選時間'), findsOneWidget);
  });

  testWidgets('chips: cancelling the picker changes nothing', (tester) async {
    final picks = await show(tester, at(10, 0));
    await tester.tap(find.text('選時間'));
    await tester.pump();
    expect(picks, isEmpty);
  });

  testWidgets('chips: large letters wrap on a narrow phone', (tester) async {
    for (final scale in [1.3, 2.0]) {
      await show(tester, DateTime(2026, 12, 31, 23, 30), scale: scale);
      expect(tester.takeException(), isNull);
      for (final e in find.byType(InkWell).evaluate()) {
        final box = tester.getRect(find.byWidget(e.widget));
        expect(box.right, lessThanOrEqualTo(360));
        expect(box.height, greaterThanOrEqualTo(44));
      }
    }
  });
}
