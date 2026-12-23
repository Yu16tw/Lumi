import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/editor.dart';
import 'package:lumi/screens/notice.dart';

import 'support.dart';

/// A phone with its two permissions; [grants] is how the person answers Android.
class Phone extends FakeBackend implements AppNotifBackend {
  bool on = false, grants = true;
  @override
  bool exact = false;
  @override
  bool canRing = true;
  int asked = 0, askedExact = 0;

  @override
  Future<void> init(void Function(NotificationResponse) onResponse) async {}
  @override
  Future<void> refreshPermissions() async {}
  @override
  Future<bool> notificationsEnabled() async => on;
  @override
  Future<bool> requestNotifications() async {
    asked++;
    return on = grants;
  }

  @override
  Future<bool> requestExact() async {
    askedExact++;
    return exact = grants;
  }

  @override
  Future<NotificationResponse?> launchResponse() async => null;
}

void main() {
  late TestEnv env;
  late Phone phone;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      env = await TestEnv.create();
      phone = Phone();
      final clock = Clock(DateTime(2026, 12, 21, 7));
      final store = makeStore(await env.open(kDbVersion), await testPrefs({'med_notice_seen': true}), phone, clock);
      await store.load();
      Services.store = store;
      Services.notif = phone;
    });
    await tester.pumpWidget(const MaterialApp(home: StarryNoticeScreen()));
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Services.store.db.close();
      await env.dispose();
    });
  }

  /// Writes and saves a new reminder; returns with whatever it asks still open.
  Future<void> write(WidgetTester tester, String title, {String category = 'custom'}) async {
    Navigator.of(tester.element(find.byType(StarryNoticeScreen)))
        .push(MaterialPageRoute<void>(builder: (_) => ReminderEditor(categoryKey: category)));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, title);
    final save = find.text('寄出這封委託');
    await tester.tap(save);
    await settle(tester);
  }

  /// Drops the badge message in front of the one under test.
  Future<void> nextSnackBar(WidgetTester tester) async {
    ScaffoldMessenger.of(tester.element(find.byType(StarryNoticeScreen))).removeCurrentSnackBar();
    await settle(tester);
  }

  bool saved(String title) => Services.store.reminders.any((r) => r.title == title);

  testWidgets('first save asks, then exact alarms for medicine; the answer is used', (tester) async {
    await start(tester);
    await write(tester, '吃藥', category: 'med');
    expect(saved('吃藥'), isTrue, reason: 'saved before anything is asked');
    await tester.tap(find.text('開啟通知'));
    await settle(tester);
    await tester.tap(find.text('前往允許'));
    await settle(tester);
    expect((phone.asked, phone.askedExact), (1, 1));
    expect(find.byType(ReminderEditor), findsNothing);
    expect(find.byKey(const Key('notif-off')), findsNothing);
    expect(phone.scheduled, isNotEmpty);
    await stop(tester);
  });

  testWidgets('"not now" still saves, warns, and is not asked again', (tester) async {
    await start(tester);
    await write(tester, '喝水');
    await tester.tap(find.text('先不要'));
    await settle(tester);
    expect(saved('喝水'), isTrue);
    expect(phone.asked, 0);
    await nextSnackBar(tester);
    expect(find.textContaining('不過$_off'), findsOneWidget);
    expect(find.byKey(const Key('notif-off')), findsOneWidget);

    await nextSnackBar(tester);
    await write(tester, '伸展');
    expect(find.byType(AlertDialog), findsNothing);
    expect(saved('伸展'), isTrue);

    // the bar opens the permission later
    await tester.tap(find.byKey(const Key('notif-off')));
    await settle(tester);
    expect(phone.asked, 1);
    expect(find.byKey(const Key('notif-off')), findsNothing);
    await stop(tester);
  });

  testWidgets('refused by Android: saved, and the bar says where to turn it on', (tester) async {
    await start(tester);
    phone.grants = false;
    await write(tester, '繳費');
    await tester.tap(find.text('開啟通知'));
    await settle(tester);
    expect(saved('繳費'), isTrue);
    ScaffoldMessenger.of(tester.element(find.byType(StarryNoticeScreen))).clearSnackBars();
    await settle(tester);
    await tester.tap(find.byKey(const Key('notif-off')));
    await settle(tester);
    expect(find.textContaining('設定 → 應用程式'), findsOneWidget);
    expect(find.byKey(const Key('notif-off')), findsOneWidget);
    await stop(tester);
  });

  testWidgets('already allowed, or a web page: nothing is asked', (tester) async {
    await start(tester);
    phone
      ..on = true
      ..exact = true;
    await write(tester, '吃藥', category: 'med');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(ReminderEditor), findsNothing);

    await nextSnackBar(tester);
    phone
      ..on = false
      ..canRing = false;
    await write(tester, '喝水');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const Key('notif-off')), findsNothing);
    await stop(tester);
  });
}

const _off = '通知沒有開啟';
