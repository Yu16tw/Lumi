import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/templates.dart';
import 'package:lumi/screens/editor.dart';
import 'package:lumi/screens/notice.dart';
import 'package:lumi/widgets/study.dart';

import 'support.dart';

Reminder rem(String title, List<int> times, {int? id, Repeat repeat = Repeat.daily, int weekdays = 0, bool enabled = true, DateTime? start}) =>
    Reminder(id: id, title: title, categoryId: 1, times: times, repeat: repeat, weekdays: weekdays, enabled: enabled, startDate: start ?? DateTime(2026, 12, 21));

void main() {
  final now = DateTime(2026, 12, 21, 7); // a Monday

  test('same minute: only enabled ones that share a day', () {
    final draft = rem('新的', [540, 600]);
    final hit = sameMinute(draft, [
      rem('甲', [540], id: 1),
      rem('暫停', [600], id: 2, enabled: false),
      rem('過期', [600], id: 3, repeat: Repeat.once, start: DateTime(2026, 12, 1)),
    ], now);
    expect(hit, {540: ['甲']});
    final mon = rem('一', [540], repeat: Repeat.weekdays, weekdays: 1);
    final tue = rem('二', [540], id: 4, repeat: Repeat.weekdays, weekdays: 2);
    expect(sameMinute(mon, [tue], now), isEmpty);
    // editing: a reminder never clashes with itself
    expect(sameMinute(rem('甲', [540], id: 1), [rem('甲', [540], id: 1)], now), isEmpty);
  });

  test('four templates, each with a built-in category', () {
    final keys = {for (final c in builtinCategories) c[0]};
    expect(reminderTemplates, hasLength(4));
    for (final t in reminderTemplates) {
      expect(keys, contains(t.category));
      expect(t.times, isNotEmpty);
    }
  });

  testWidgets('one tap fills the form and the clash is only a hint; 360x760 at 130 %', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    late TestEnv env;
    await tester.runAsync(() async {
      env = await TestEnv.create();
      final store = makeStore(await env.open(kDbVersion), await testPrefs({'med_notice_seen': true}), FakeBackend(), Clock(now));
      await store.load();
      Services.store = store;
      Services.notif = AndroidNotifBackend();
      for (final t in ['甲', '乙']) {
        await store.saveReminder(store.draft(categoryKey: 'custom').copyWith(title: t, times: [9 * 60 + 30]));
      }
    });
    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await tester.pumpWidget(MaterialApp(theme: studyTheme(), home: const StarryNoticeScreen()));
    await settle();
    expect(find.byKey(const Key('same-minute'), skipOffstage: false), findsOneWidget);

    await tester.pumpWidget(MaterialApp(theme: studyTheme(), home: const ReminderEditor()));
    await settle();
    await tester.tap(find.byKey(const Key('template-water')));
    await settle();
    expect(find.widgetWithText(TextField, '喝一杯水'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('overlap-hint')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('09:30 也有「甲」「乙」'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(Services.store.reminders, hasLength(2), reason: 'a template saves nothing by itself');
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Services.store.db.close();
      await env.dispose();
    });
  });
}
