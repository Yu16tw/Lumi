import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/reminder_extras.dart';
import 'package:lumi/core/scheduler.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/store.dart';
import 'package:lumi/screens/notice.dart';
import 'package:lumi/widgets/study.dart';

import 'support.dart';

/// 2026-12-21 是星期一。
final now = DateTime(2026, 12, 21, 10);

void main() {
  late TestEnv env;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  AppStore store() => Services.store;
  Reminder named(String t) => store().reminders.firstWhere((r) => r.title == t);

  Future<List<Map<String, Object?>>> logs(WidgetTester tester) async =>
      (await tester.runAsync(() => store().db.query('reminder_logs', orderBy: 'id')))!;

  /// 甲：今天 14:00；舊事：三天前沒處理；老事：三週前；每天喝水；藥：昨天的單次。
  Future<void> start(WidgetTester tester, {NotifTarget Function()? focus, String? action, Size size = const Size(1080, 2400)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      env = await TestEnv.create();
      final db = await env.open(kDbVersion);
      final prefs = await testPrefs({'med_notice_seen': true});
      // 寫在三十天前，過期的那幾封才會進待整理
      final past = makeStore(db, prefs, FakeBackend(), Clock(now.subtract(const Duration(days: 30))));
      await past.load();
      Future<void> add(String title, {Repeat repeat = Repeat.once, required DateTime day, int at = 14 * 60, MedInfo? med}) =>
          past.saveReminder(past.draft(categoryKey: med == null ? 'custom' : 'med')
              .copyWith(title: title, repeat: repeat, startDate: day, times: [at], med: med));
      await add('甲', day: DateTime(2026, 12, 21));
      await add('舊事', day: DateTime(2026, 12, 18));
      await add('老事', day: DateTime(2026, 12, 1));
      await add('喝水', repeat: Repeat.daily, day: DateTime(2026, 12, 1), at: 20 * 60);
      await add('吃藥', day: DateTime(2026, 12, 20), med: const MedInfo(name: '維他命', dosage: '1', unit: '顆', stock: 5));
      final s = makeStore(db, prefs, FakeBackend(), Clock(now));
      await s.load();
      Services.store = s;
      Services.notif = AndroidNotifBackend();
    });
    await tester.pumpWidget(MaterialApp(
        theme: studyTheme(), home: StarryNoticeScreen(focus: focus?.call(), action: action)));
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    await tester.runAsync(() async {
      await store().db.close();
      await env.dispose();
    });
  }

  Future<void> open(WidgetTester tester, String list) async {
    await tester.ensureVisible(find.byKey(Key('list-$list')));
    await tester.tap(find.byKey(Key('list-$list')));
    await settle(tester);
  }

  Finder title(String t) => find.textContaining(t, findRichText: true);
  Finder row(String t) => find.textContaining(RegExp('(  |^)$t\$'), findRichText: true);

  testWidgets('six lists show what belongs in them', (tester) async {
    await start(tester);
    expect(row('甲'), findsOneWidget);
    expect(row('喝水'), findsOneWidget);
    expect(row('舊事'), findsNothing);
    expect(find.byKey(const Key('tidy-dot')), findsOneWidget);
    expect(find.text('今天 2'), findsOneWidget);

    await open(tester, 'tidy');
    expect(row('舊事'), findsOneWidget);
    expect(row('老事'), findsNothing, reason: 'older than 14 days is folded');
    await tester.tap(find.byKey(const Key('tidy-older')));
    await settle(tester);
    expect(row('老事'), findsOneWidget);

    await open(tester, 'scheduled');
    expect(row('甲'), findsOneWidget);
    expect(row('喝水'), findsOneWidget, reason: 'only the next one');
    expect(row('舊事'), findsNothing);

    await open(tester, 'all');
    for (final t in ['甲', '舊事', '老事', '喝水', '吃藥']) {
      expect(row(t), findsOneWidget, reason: t);
    }

    await open(tester, 'flagged');
    expect(row('甲'), findsNothing);

    await open(tester, 'done');
    expect(find.text('完成的委託會收在這裡'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await stop(tester);
  });

  testWidgets('swipe to complete and undo, taking the stardust back', (tester) async {
    await start(tester);
    await tester.drag(row('甲'), const Offset(-280, 0));
    await settle(tester);
    expect(store().stardust, kStardustPerDone);
    expect(find.text('完成了「甲」'), findsOneWidget);
    await tester.tap(find.text('復原'));
    await settle(tester);
    expect(store().stardust, 0);
    expect(await logs(tester), isEmpty);
    await stop(tester);
  });

  testWidgets('the circle completes, and tapping it again puts it back', (tester) async {
    await start(tester);
    await tester.tap(find.bySemanticsLabel('完成「甲」'));
    await settle(tester);
    expect(store().stardust, kStardustPerDone);
    await tester.tap(find.bySemanticsLabel('把「甲」放回待辦'));
    await settle(tester);
    expect(store().stardust, 0);
    await open(tester, 'done');
    expect(row('甲'), findsNothing);
    await stop(tester);
  });

  testWidgets('swipe right shows 延後 and 標記; a single one moves its own time', (tester) async {
    await start(tester);
    await tester.drag(row('甲'), const Offset(130, 0));
    await settle(tester);
    await tester.tap(find.text('標記'));
    await settle(tester);
    expect(ReminderExtras(store().prefs).isFlagged(named('甲').uid), isTrue);
    await open(tester, 'flagged');
    expect(row('甲'), findsOneWidget);

    await open(tester, 'today');
    await tester.drag(row('甲'), const Offset(300, 0));
    await settle(tester);
    await tester.tap(find.textContaining('明天早上'));
    await settle(tester);
    expect(ymd(named('甲').startDate), '2026-12-22');
    expect(named('甲').times, [9 * 60]);
    expect(row('甲'), findsNothing);
    await tester.tap(find.text('復原'));
    await settle(tester);
    expect(ymd(named('甲').startDate), '2026-12-21');
    expect(named('甲').times, [14 * 60]);
    await stop(tester);
  });

  testWidgets('a repeating one is put off once; choices past the next time are hidden', (tester) async {
    await start(tester);
    await tester.longPress(row('喝水'));
    await settle(tester);
    await tester.tap(find.text('延後'));
    await settle(tester);
    expect(find.textContaining('今天晚上'), findsOneWidget);
    await tester.tap(find.text('1 小時後'));
    await settle(tester);
    expect((await logs(tester)).single['status'], 'snoozed');
    expect(named('喝水').times, [20 * 60], reason: 'the rule stays');
    await tester.tap(find.text('復原'));
    await settle(tester);
    expect(await logs(tester), isEmpty);
    await stop(tester);
  });

  testWidgets('medicine: no 換個時間, and only minutes to put off', (tester) async {
    await start(tester);
    await open(tester, 'tidy');
    expect(find.text('其實吃過了'), findsOneWidget);
    expect(find.text('換個時間'), findsOneWidget, reason: '舊事 only');
    await tester.longPress(row('吃藥'));
    await settle(tester);
    await tester.tap(find.text('延後'));
    await settle(tester);
    expect(find.text('60 分鐘後'), findsOneWidget);
    expect(find.textContaining('今天晚上'), findsNothing);
    expect(find.textContaining('明天早上'), findsNothing);
    expect(find.text('選時間'), findsNothing);
    await stop(tester);
  });

  testWidgets('tidy: put one down, or all the older ones, and take them back', (tester) async {
    await start(tester);
    await open(tester, 'tidy');
    await tester.tap(find.text('這次先放下').last);
    await settle(tester);
    expect(find.text('好，這封先收起來。'), findsOneWidget);
    expect(await logs(tester), hasLength(1));
    await tester.tap(find.text('復原'));
    await settle(tester);
    expect(await logs(tester), isEmpty);

    await tester.ensureVisible(find.byKey(const Key('tidy-all-down')));
    await tester.tap(find.byKey(const Key('tidy-all-down')));
    await settle(tester);
    expect((await logs(tester)).single['status'], 'skipped');
    expect(store().stardust, 0);
    await tester.tap(find.text('復原'));
    await settle(tester);
    expect(await logs(tester), isEmpty);
    await stop(tester);
  });

  testWidgets('done list: swipe left puts it back', (tester) async {
    await start(tester);
    await tester.tap(find.bySemanticsLabel('完成「甲」'));
    await settle(tester);
    await open(tester, 'done');
    await tester.drag(row('甲'), const Offset(-280, 0));
    await settle(tester);
    expect(row('甲'), findsNothing);
    expect(store().stardust, 0);
    await stop(tester);
  });

  for (final (button, status) in [('完成了', 'done'), ('10 分鐘後', 'snoozed')]) {
    testWidgets('from a notification: $button', (tester) async {
      await start(tester, focus: () => NotifTarget(named('甲').id!, DateTime(2026, 12, 21, 14)), action: null);
      expect(find.textContaining('送來一封星光信'), findsOneWidget);
      await tester.tap(find.text(button));
      await settle(tester);
      expect((await logs(tester)).single['status'], status);
      expect(title('甲'), findsWidgets);
      await stop(tester);
    });
  }

  testWidgets('every list fits 360x640 with large letters', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, size: const Size(1080, 1920));
    await tester.runAsync(() => ReminderExtras(store().prefs).setFlag(named('甲').uid, true));
    for (final list in ['today', 'tidy', 'scheduled', 'all', 'flagged', 'done']) {
      await open(tester, list);
      expect(tester.takeException(), isNull, reason: list);
    }
    await stop(tester);
  });
}
