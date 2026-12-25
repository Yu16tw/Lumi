// W1：提醒的底層修正與資料層（docs/plan_ios_style_notes_reminders.md）。

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/agenda.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/home_widget.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/reminder_extras.dart';
import 'package:lumi/core/scheduler.dart';
import 'package:lumi/core/store.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestEnv env;
  late AppStore store;
  late FakeBackend backend;
  late Clock clock;

  setUp(() async {
    env = await TestEnv.create();
    backend = FakeBackend();
    clock = Clock(DateTime(2026, 12, 1, 7)); // a Tuesday
    store = makeStore(await env.open(kDbVersion), await testPrefs(), backend, clock);
    await store.load();
  });
  tearDown(() async {
    await store.db.close();
    await env.dispose();
  });

  Future<Reminder> add(String title,
      {List<int> times = const [600],
      Repeat repeat = Repeat.once,
      DateTime? start,
      int weekdays = 0,
      int monthDay = 1,
      int interval = 2,
      MedInfo? med}) async {
    final d = store.draft(categoryKey: med == null ? 'custom' : 'med');
    final id = await store.saveReminder(d.copyWith(
        title: title,
        times: times,
        repeat: repeat,
        startDate: start,
        weekdays: weekdays,
        monthDay: monthDay,
        intervalDays: interval,
        med: med));
    return store.reminderById(id)!;
  }

  Future<int> stardust() async =>
      ((await store.db.query('progress', where: "key = 'stardust'")).firstOrNull?['value'] as int?) ?? 0;
  Future<int?> stock(Reminder r) async =>
      (await store.db.query('medications', where: 'reminder_id = ?', whereArgs: [r.id])).single['stock'] as int?;
  List<String> snoozeRings(Reminder r) => [
        for (final s in backend.forReminder(r.id!)..sort((a, b) => a.at.compareTo(b.at)))
          if (s.id % kSlots >= kSnoozeSlot - kMaxSnoozes + 1) occKey(s.at),
      ];
  Future<List<String>> todayTitles() async => [for (final o in await agendaToday(store)) o.reminder.title];
  Future<List<String>> tidy() async => [for (final o in await agendaTidy(store)) '${o.reminder.title} ${occKey(o.at)}'];

  test('a five day old item put off until tonight still rings, also after a full sync', () async {
    final r = await add('繳費');
    clock.now = DateTime(2026, 12, 6, 12);
    await store.act(r, DateTime(2026, 12, 1, 10), OccStatus.snoozed, until: DateTime(2026, 12, 6, 20));
    expect(snoozeRings(r), ['2026-12-06T20:00']);
    backend.scheduled.clear();
    await store.syncNotifications();
    expect(snoozeRings(r), ['2026-12-06T20:00']);
  });

  test('two snoozes both ring; no more than five, the soonest ones', () async {
    final r = await add('喝水', repeat: Repeat.daily, times: [480, 540, 600, 660, 720, 780]);
    clock.now = DateTime(2026, 12, 1, 14);
    await store.act(r, DateTime(2026, 12, 1, 8), OccStatus.snoozed, until: DateTime(2026, 12, 1, 20));
    await store.act(r, DateTime(2026, 12, 1, 9), OccStatus.snoozed);
    expect(snoozeRings(r), ['2026-12-01T14:10', '2026-12-01T20:00']);
    for (var i = 2; i < 6; i++) {
      await store.act(r, DateTime(2026, 12, 1, 8 + i), OccStatus.snoozed, until: DateTime(2026, 12, 1, 14, 20 + i));
    }
    expect(snoozeRings(r),
        ['2026-12-01T14:10', '2026-12-01T14:22', '2026-12-01T14:23', '2026-12-01T14:24', '2026-12-01T14:25']);
  });

  group('undoAct', () {
    test('done, undone, done again gives the stardust once', () async {
      final r = await add('伸展');
      final at = DateTime(2026, 12, 1, 10);
      final receipt = await store.act(r, at, OccStatus.done);
      expect(await stardust(), kStardustPerDone);
      expect(await store.undoAct(receipt), isTrue);
      expect(await stardust(), 0);
      expect(store.bonds[r.companion], 0);
      expect(await store.db.query('reminder_logs'), isEmpty);
      expect(snoozeRings(r), isEmpty);
      expect(backend.forReminder(r.id!), hasLength(1), reason: 'rings again');
      await store.act(r, at, OccStatus.done);
      expect(await stardust(), kStardustPerDone);
      expect(store.bonds[r.companion], 1);
    });

    test('a snoozed item goes back to snoozed, with its time', () async {
      final r = await add('伸展');
      final at = DateTime(2026, 12, 1, 10);
      await store.act(r, at, OccStatus.snoozed, until: DateTime(2026, 12, 1, 18));
      final before = (await store.db.query('reminder_logs')).single;
      clock.now = DateTime(2026, 12, 1, 11);
      expect(await store.undoAct(await store.act(r, at, OccStatus.done)), isTrue);
      expect((await store.db.query('reminder_logs')).single, before);
      expect(snoozeRings(r), ['2026-12-01T18:00']);
    });

    test('one left, two a dose: the stock comes back as one', () async {
      final r = await add('維他命', med: const MedInfo(name: 'C', dosage: '2', unit: '顆', stock: 1));
      final receipt = await store.act(r, DateTime(2026, 12, 1, 10), OccStatus.done);
      expect(await stock(r), 0);
      expect(await store.undoAct(receipt), isTrue);
      expect(await stock(r), 1);
      expect(await store.db.query('med_intakes'), isEmpty);
    });

    test('taking back a skip over a done one restores the intake', () async {
      final r = await add('維他命', med: const MedInfo(name: 'C', dosage: '1', unit: '顆', stock: 5));
      final at = DateTime(2026, 12, 1, 10);
      await store.act(r, at, OccStatus.done);
      final intake = (await store.db.query('med_intakes')).single;
      clock.now = DateTime(2026, 12, 1, 11);
      expect(await store.undoAct(await store.act(store.reminderById(r.id!)!, at, OccStatus.skipped)), isTrue);
      expect((await store.db.query('med_intakes')).single, intake);
      expect(await stock(r), 4);
      expect(await stardust(), kStardustPerDone, reason: 'the skip gave nothing to take back');
    });

    test('does nothing when the record changed since', () async {
      final r = await add('伸展');
      final at = DateTime(2026, 12, 1, 10);
      final receipt = await store.act(r, at, OccStatus.done);
      clock.now = DateTime(2026, 12, 1, 8);
      await store.act(r, at, OccStatus.skipped);
      expect(await store.undoAct(receipt), isFalse);
      expect((await store.db.query('reminder_logs')).single['status'], 'skipped');
      expect(await stardust(), kStardustPerDone);
    });
  });

  test('doneLogs: only finished ones, newest first, in pages', () async {
    final r = await add('喝水', repeat: Repeat.daily, times: [480, 540, 600]);
    for (var i = 0; i < 3; i++) {
      clock.now = DateTime(2026, 12, 1, 12, i);
      await store.act(r, DateTime(2026, 12, 1, 8 + i), i == 1 ? OccStatus.skipped : OccStatus.done);
    }
    expect([for (final l in await store.doneLogs()) l.occurrence.hour], [10, 8]);
    expect([for (final l in await store.doneLogs(limit: 1, offset: 1)) l.occurrence.hour], [8]);
  });

  test('put off until tomorrow: not today, there tomorrow, and counted so', () async {
    final r = await add('買菜');
    await store.act(r, DateTime(2026, 12, 1, 10), OccStatus.snoozed, until: DateTime(2026, 12, 2, 9));
    expect(await todayTitles(), isEmpty);
    final days = ((await HomeWidget.payloadOf(store))['days']! as Map).cast<String, Map<String, String>>();
    expect(days['2026-12-01']!['title'], '今天沒有委託，好好休息');
    expect(days['2026-12-02']!['title'], '今天還有 1 份委託');
    expect(days['2026-12-02']!['button'], '完成 09:00');

    clock.now = DateTime(2026, 12, 2, 8);
    expect(await todayTitles(), ['買菜']);
    expect((await HomeWidget.complete(store, 'done:${r.id}|2026-12-01T10:00')).$1, WidgetDone.done);
    expect(await todayTitles(), isEmpty);
  });

  test('a paused reminder leaves nothing waiting in today', () async {
    final r = await add('買菜');
    await store.act(r, DateTime(2026, 12, 1, 10), OccStatus.snoozed, until: DateTime(2026, 12, 1, 18));
    expect(await todayTitles(), ['買菜']);
    await store.setEnabled(r, false);
    expect(await todayTitles(), isEmpty);
  });

  group('待整理', () {
    test('a single one stays until it is handled', () async {
      final r = await add('單次');
      expect(await tidy(), isEmpty, reason: 'today is not late');
      clock.now = DateTime(2027, 2, 1, 7);
      expect(await tidy(), ['單次 2026-12-01T10:00']);
      await store.act(r, DateTime(2026, 12, 1, 10), OccStatus.skipped);
      expect(await tidy(), isEmpty);
    });

    test('a single one put off comes back a day after that time', () async {
      final r = await add('單次');
      await store.act(r, DateTime(2026, 12, 1, 10), OccStatus.snoozed, until: DateTime(2026, 12, 3, 9));
      clock.now = DateTime(2026, 12, 3, 22);
      expect(await tidy(), isEmpty);
      clock.now = DateTime(2026, 12, 4, 7);
      expect(await tidy(), ['單次 2026-12-01T10:00']);
    });

    test('weekly, monthly, long intervals and one weekday keep the last one only', () async {
      await add('每週', repeat: Repeat.weekly);
      await add('每月', repeat: Repeat.monthly, monthDay: 2);
      await add('每十天', repeat: Repeat.interval, interval: 10);
      await add('週三', repeat: Repeat.weekdays, weekdays: 4);
      clock.now = DateTime(2027, 1, 7, 7);
      expect(await tidy(), [
        '週三 2027-01-06T10:00',
        '每週 2027-01-05T10:00',
        '每月 2027-01-02T10:00',
        '每十天 2026-12-31T10:00',
      ]);
      clock.now = DateTime(2027, 1, 12, 7); // 每週 is due again today, so its old one goes
      expect([for (final t in await tidy()) t.split(' ').first], ['每十天', '週三', '每月']);
    });

    test('a handled one does not bring back the one before', () async {
      final r = await add('每週', repeat: Repeat.weekly);
      clock.now = DateTime(2026, 12, 16, 7);
      await store.act(r, DateTime(2026, 12, 15, 10), OccStatus.done);
      expect(await tidy(), isEmpty);
    });

    test('daily, two weekdays and short intervals never do', () async {
      await add('每天', repeat: Repeat.daily);
      await add('兩天', repeat: Repeat.weekdays, weekdays: 1 | 4);
      await add('每三天', repeat: Repeat.interval, interval: 3);
      clock.now = DateTime(2026, 12, 20, 7);
      expect(await tidy(), isEmpty);
    });

    test('paused and deleted ones never do', () async {
      await store.setEnabled(await add('暫停'), false);
      await store.deleteReminder(await add('刪除'));
      clock.now = DateTime(2026, 12, 20, 7);
      expect(await tidy(), isEmpty);
    });
  });

  test('nextOpen skips answered times and finished rules', () async {
    final r = await add('每天', repeat: Repeat.daily);
    final now = DateTime(2026, 12, 1, 7);
    expect(nextOpen(r, now, {}), DateTime(2026, 12, 1, 10));
    expect(nextOpen(r, now, {'2026-12-01T10:00'}), DateTime(2026, 12, 2, 10));
    expect(nextOpen(r.copyWith(repeat: Repeat.once), DateTime(2026, 12, 2), {}), isNull);
    expect(nextOpen(r.copyWith(enabled: false), now, {}), isNull);
  });

  group('旗標與小步驟', () {
    test('steps are lines of the notes; the rest stays as written', () {
      const notes = '☐ 買蛋\n  要記得帶袋子\n☐ 買蛋\n\n☐沒有空格';
      final s = ReminderExtras.splitNotes(notes);
      expect(s.steps, ['買蛋', '買蛋']);
      expect(s.rest, '  要記得帶袋子\n\n☐沒有空格');
      expect(ReminderExtras.joinNotes(s.steps, s.rest), '☐ 買蛋\n☐ 買蛋\n  要記得帶袋子\n\n☐沒有空格');
      expect(ReminderExtras.stepKeys(s.steps), ['買蛋', '買蛋#2']);
    });

    test('each time has its own ticks; old ones are cleared on load', () async {
      final extras = ReminderExtras(store.prefs);
      final day1 = DateTime(2026, 12, 1, 10), day2 = DateTime(2026, 12, 2, 10);
      await extras.setStep('u', day1, '買蛋', true);
      expect(extras.doneSteps('u', day1), {'買蛋'});
      expect(extras.doneSteps('u', day2), isEmpty);
      clock.now = DateTime(2027, 1, 30);
      await store.load();
      expect(extras.doneSteps('u', day1), {'買蛋'});
      clock.now = DateTime(2027, 1, 31);
      await store.load();
      expect(extras.doneSteps('u', day1), isEmpty);
    });

    test('travel with a backup; an older backup clears them', () async {
      final extras = ReminderExtras(store.prefs);
      final at = DateTime(2026, 12, 1, 10);
      await extras.setFlag('u', true);
      await extras.setStep('u', at, '買蛋', true);
      final full = await exportData(store.db, store.prefs);
      await extras.setFlag('u', false);
      await extras.setFlag('other', true);
      await importData(store.db, store.prefs, full);
      expect(extras.flagged, {'u'});
      expect(extras.doneSteps('u', at), {'買蛋'});

      final old = {...full, 'prefs': <String, Object>{}};
      await importData(store.db, store.prefs, old);
      expect(extras.flagged, isEmpty);
      expect(extras.doneSteps('u', at), isEmpty);
    });

    test('unreadable values count as none', () async {
      for (final bad in ['', 'x', '[1]', '{"u": 3}', '{"u|2026-12-01T10:00": "x"}']) {
        await store.prefs.sp.setString(Prefs.reminderExtrasKey, bad);
        await store.prefs.sp.setString(Prefs.reminderStepsKey, bad);
        final extras = ReminderExtras(store.prefs);
        expect(extras.flagged, isEmpty, reason: bad);
        expect(extras.doneSteps('u', DateTime(2026, 12, 1, 10)), isEmpty, reason: bad);
        await store.load();
        await extras.setFlag('u', true);
        expect(extras.flagged, {'u'}, reason: bad);
      }
      await store.prefs.sp.setInt(Prefs.reminderExtrasKey, 3);
      expect(ReminderExtras(store.prefs).flagged, isEmpty);
    });
  });
}
