// Renders every Starry Notice screen at phone size with real data, so layout
// overflows or runtime errors in the UI fail the build.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/editor.dart';
import 'package:lumi/screens/notice.dart';
import 'package:lumi/screens/records.dart';
import 'package:lumi/screens/settings.dart';

import 'support.dart';

void main() {
  testWidgets('Starry Notice: today, all, records, editor, settings', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    late TestEnv env;
    final clock = Clock(DateTime.now());
    await tester.runAsync(() async {
      env = await TestEnv.create();
      final store = makeStore(await env.open(kDbVersion), await testPrefs({'nickname': '小米'}), FakeBackend(), clock);
      await store.load();
      Services.store = store;
      Services.notif = AndroidNotifBackend();
      Services.backupDir = '${env.dir.path}/backups';
      final today = dateOnly(clock.now);
      Future<Reminder> add(String t, String cat, List<int> times, {MedInfo? med, Repeat rep = Repeat.daily}) async {
        final id = await store.saveReminder(store
            .draft(categoryKey: cat)
            .copyWith(title: t, times: times, med: med, repeat: rep, weekdays: 0x15, startDate: today));
        return store.reminderById(id)!;
      }

      final w = await add('喝一杯溫開水', 'water', [540, 720, 900, 1080]);
      await add('吃維他命', 'med', [510, 1230], med: const MedInfo(name: '維他命D', dosage: '1', unit: '顆', instructions: '飯後'));
      await add('伸展運動', 'exercise', [1140], rep: Repeat.weekdays);
      await store.act(w, atMinute(today, 540), OccStatus.done);
      await store.act(store.reminderById(w.id!)!, atMinute(today, 720), OccStatus.snoozed);
    });

    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await tester.pumpWidget(const MaterialApp(home: StarryNoticeScreen()));
    await settle();
    expect(find.text('星光委託所'), findsOneWidget);
    expect(find.text('喝一杯溫開水'), findsWidgets);

    await tester.tap(find.text('全部委託'));
    await settle();
    expect(find.text('吃維他命'), findsOneWidget);

    await tester.tap(find.text('紀錄'));
    await settle();
    expect(find.byType(RecordsView), findsOneWidget);
    expect(find.text('歷史紀錄查詢', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('完成率', skipOffstage: false), findsWidgets);

    await tester.pumpWidget(const MaterialApp(home: ReminderEditor(categoryKey: 'med')));
    await settle();
    await tester.scrollUntilVisible(find.text('藥物資訊'), 300, scrollable: find.byType(Scrollable).first);
    await tester.scrollUntilVisible(find.textContaining('更多設定'), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.textContaining('更多設定'));
    await settle();
    await tester.scrollUntilVisible(find.text('陪伴角色'), 300, scrollable: find.byType(Scrollable).first);

    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await settle();
    expect(find.text('我的星光收藏'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Services.store.db.close();
      await env.dispose();
    });
  });
}
