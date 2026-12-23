import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/scheduler.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/store.dart';

import 'support.dart';

/// Done early must not ring again the same day. The fake starts repeating
/// alarms the way the real plugin does: from now, whatever date it was given.
void main() {
  late TestEnv env;
  late AppStore store;
  late FakeBackend backend;
  late Clock clock;

  setUp(() async {
    env = await TestEnv.create();
    backend = FakeBackend();
    clock = Clock(DateTime(2026, 12, 21, 7, 0)); // a Monday
    store = makeStore(await env.open(kDbVersion), await testPrefs(), backend, clock);
    await store.load();
  });
  tearDown(() async {
    await store.db.close();
    await env.dispose();
  });

  Future<Reminder> add(List<int> times,
      {Repeat repeat = Repeat.daily, int weekdays = 0, int monthDay = 1, DateTime? start, MedInfo? med}) async {
    final d = store.draft(categoryKey: med == null ? 'water' : 'med');
    final id = await store.saveReminder(d.copyWith(
        title: 't', times: times, repeat: repeat, weekdays: weekdays, monthDay: monthDay, startDate: start, med: med));
    return store.reminderById(id)!;
  }

  /// Every time the system would ring between now and [days] later, if the app
  /// is never opened again.
  List<String> rings(Reminder r, {int days = 15}) {
    final out = <String>[];
    final now = clock.now, end = now.add(Duration(days: days));
    for (final s in backend.forReminder(r.id!)) {
      var at = s.at;
      while (at.isBefore(end)) {
        if (at.isAfter(now)) out.add(occKey(at));
        if (s.match == 'none') break;
        at = ReminderScheduler.systemFirst(s.match, s.at, at.add(const Duration(minutes: 1)));
      }
    }
    return out..sort();
  }

  Future<void> done(Reminder r, DateTime at) => store.act(store.reminderById(r.id!)!, at, OccStatus.done);

  test('the system starts a repeating alarm from now, not from the date given', () {
    final now = DateTime(2026, 12, 21, 8);
    expect(ReminderScheduler.systemFirst('time', DateTime(2026, 12, 22, 14), now), DateTime(2026, 12, 21, 14));
    expect(ReminderScheduler.systemFirst('dow', DateTime(2026, 12, 28, 14), now), DateTime(2026, 12, 21, 14));
    expect(ReminderScheduler.systemFirst('dom', DateTime(2027, 1, 21, 14), now), DateTime(2026, 12, 21, 14));
  });

  test('a daily medicine done early is silent today and rings every day after', () async {
    final r = await add([840], med: const MedInfo(name: '藥', stock: 10));
    await done(r, DateTime(2026, 12, 21, 14));
    final got = rings(r);
    expect(got, isNot(contains('2026-12-21T14:00')));
    expect(got, [for (var i = 1; i <= 14; i++) occKey(DateTime(2026, 12, 21 + i, 14))]);
    expect(got.length, got.toSet().length, reason: 'never twice');
  });

  test('the next morning it goes back to one repeating alarm', () async {
    final r = await add([840]);
    await done(r, DateTime(2026, 12, 21, 14));
    clock.now = DateTime(2026, 12, 22, 7);
    await store.syncNotifications();
    expect(backend.forReminder(r.id!).map((s) => '${s.id % kSlots} ${s.match} ${occKey(s.at)}'), ['0 time 2026-12-22T14:00']);
  });

  test('only the finished time of the day is left out', () async {
    final r = await add([540, 1230]);
    await done(r, DateTime(2026, 12, 21, 20, 30));
    final got = rings(r, days: 2);
    expect(got, ['2026-12-21T09:00', '2026-12-22T09:00', '2026-12-22T20:30']);
  });

  test('done, then undone, rings again today', () async {
    final r = await add([840]);
    await done(r, DateTime(2026, 12, 21, 14));
    await store.undo(store.reminderById(r.id!)!, DateTime(2026, 12, 21, 14));
    expect(rings(r, days: 1), ['2026-12-21T14:00']);
  });

  test('weekly, weekdays and monthly done early skip just that one', () async {
    final weekly = await add([840], repeat: Repeat.weekly, start: DateTime(2026, 12, 21));
    final mwf = await add([840], repeat: Repeat.weekdays, weekdays: 1 | 4 | 16);
    final monthly = await add([840], repeat: Repeat.monthly, monthDay: 21);
    for (final r in [weekly, mwf, monthly]) {
      await done(r, DateTime(2026, 12, 21, 14));
    }
    expect(rings(weekly), ['2026-12-28T14:00', '2027-01-04T14:00']);
    expect(rings(mwf, days: 8), ['2026-12-23T14:00', '2026-12-25T14:00', '2026-12-28T14:00']);
    expect(rings(monthly, days: 40), ['2027-01-21T14:00']);
  });

  test('a start date ahead does not ring before it', () async {
    final r = await add([840], start: DateTime(2026, 12, 24));
    expect(rings(r, days: 5), ['2026-12-24T14:00', '2026-12-25T14:00']);
  });

  test('an alert that belongs to another reminder does nothing', () async {
    Services.store = store;
    final r = await add([840]);
    final at = DateTime(2026, 12, 21, 14);
    expect(await handleTap((target: NotifTarget(r.id!, at, uid: 'someone-else'), action: 'done')), isNull);
    expect(await handleTap((target: NotifTarget(r.id!, DateTime(2026, 12, 21, 3), uid: r.uid), action: 'done')), 'open');
    expect(await store.db.query('reminder_logs'), isEmpty);
    expect(await handleTap((target: ReminderScheduler.parse(backend.forReminder(r.id!).first.payload, at)!, action: 'done')), 'done');
  });
}
