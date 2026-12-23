import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/yearbook.dart';
import 'package:lumi/data.dart';
import 'package:lumi/screens/yearbook.dart';
import 'package:lumi/widgets/study.dart';

import 'support.dart';

void main() {
  testWidgets('counts this month and last month, at 360x760 and 130 %', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    late TestEnv env;
    final clock = Clock(DateTime(2027, 1, 10, 12));
    final ids = {for (final c in creatures) c.id};
    await tester.runAsync(() async {
      env = await TestEnv.create();
      final store = makeStore(await env.open(kDbVersion), await testPrefs(), FakeBackend(), clock);
      await store.load();
      Services.store = store;
      final db = store.db;
      final id = await store.saveReminder(store.draft(categoryKey: 'water').copyWith(title: '喝水', times: [540]));
      Future<void> log(String occ, String status) =>
          db.insert('reminder_logs', {'reminder_id': id, 'occurrence': occ, 'status': status, 'acted_at': 0});
      await log('2027-01-02T09:00', 'done');
      await log('2027-01-03T09:00', 'done');
      await log('2027-01-04T09:00', 'skipped');
      await log('2026-12-31T09:00', 'done'); // last month, across the year
      await db.insert('academy_orders', {
        'kind': 'normal', 'customer': 'lumia', 'wants_json': '{"cloud_candy":3}', 'starlight': 1, 'xp': 1, //
        'created_at': 0, 'delivered_at': DateTime(2027, 1, 5).millisecondsSinceEpoch,
      });

      final now = await MonthPage.read(db, DateTime(2027, 1), friendIds: ids);
      expect((now.done, now.friend, now.friendDone, now.orders, now.pieces), (2, 'chichiro', 2, 1, 3));
      final last = await MonthPage.read(db, DateTime(2026, 12), friendIds: ids);
      expect((last.done, last.orders), (1, 0));
      expect(dateOnly(last.month), DateTime(2026, 12));
    });

    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await tester.pumpWidget(MaterialApp(theme: studyTheme(), home: const YearbookScreen()));
    await settle();
    expect(find.text('2027 年 1 月'), findsOneWidget);
    expect(find.byKey(const Key('yearbook-friend')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('倉庫裡的工坊作品'), 200, scrollable: find.byType(Scrollable).first);
    await tester.scrollUntilVisible(find.byKey(const Key('yearbook-last')), -200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('yearbook-last')));
    await settle();
    expect(find.text('2026 年 12 月'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Services.store.db.close();
      await env.dispose();
    });
  });
}
