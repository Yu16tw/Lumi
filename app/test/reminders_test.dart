import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/scheduler.dart';
import 'package:lumi/core/store.dart';

import 'support.dart';

void main() {
  group('recurrence rules', () {
    Reminder r(Repeat rep, {int weekdays = 0, int monthDay = 1, int interval = 2, DateTime? end}) => Reminder(
          id: 1,
          title: 't',
          categoryId: 1,
          repeat: rep,
          weekdays: weekdays,
          monthDay: monthDay,
          intervalDays: interval,
          startDate: DateTime(2026, 12, 1), // a Tuesday
          endDate: end,
          times: const [540],
        );

    test('once / daily / weekly / weekdays', () {
      expect(r(Repeat.once).occursOn(DateTime(2026, 12, 1)), isTrue);
      expect(r(Repeat.once).occursOn(DateTime(2026, 12, 2)), isFalse);
      expect(r(Repeat.daily).occursOn(DateTime(2026, 11, 30)), isFalse, reason: 'before start');
      expect(r(Repeat.daily).occursOn(DateTime(2027, 6, 1)), isTrue);
      expect(r(Repeat.weekly).occursOn(DateTime(2026, 12, 8)), isTrue);
      expect(r(Repeat.weekly).occursOn(DateTime(2026, 12, 9)), isFalse);
      final mwf = r(Repeat.weekdays, weekdays: 1 | 4 | 16);
      expect([for (var d = 7; d <= 13; d++) mwf.occursOn(DateTime(2026, 12, d))],
          [true, false, true, false, true, false, false]);
    });

    test('monthly clamps to the last day, interval and end date', () {
      final m31 = r(Repeat.monthly, monthDay: 31);
      expect(m31.occursOn(DateTime(2027, 2, 28)), isTrue);
      expect(m31.occursOn(DateTime(2027, 1, 31)), isTrue);
      expect(m31.occursOn(DateTime(2027, 1, 30)), isFalse);
      final every3 = r(Repeat.interval, interval: 3, end: DateTime(2026, 12, 10));
      expect([for (var d = 1; d <= 13; d++) if (every3.occursOn(DateTime(2026, 12, d))) d], [1, 4, 7, 10]);
    });

    test('multiple times a day', () {
      final x = Reminder(
          title: 'water', categoryId: 1, startDate: DateTime(2026, 12, 1), times: const [1080, 540, 720, 900, 540]);
      expect(x.times, [540, 720, 900, 1080]);
      expect(x.occurrencesOn(DateTime(2026, 12, 3)).map(occKey).toList(),
          ['2026-12-03T09:00', '2026-12-03T12:00', '2026-12-03T15:00', '2026-12-03T18:00']);
      expect(x.scheduleText, '每天 09:00、12:00、15:00、18:00');
    });
  });

  group('store + notification sync', () {
    late TestEnv env;
    late AppStore store;
    late FakeBackend backend;
    late Clock clock;

    setUp(() async {
      env = await TestEnv.create();
      backend = FakeBackend();
      clock = Clock(DateTime(2026, 12, 21, 7, 0)); // Monday
      store = makeStore(await env.open(kDbVersion), await testPrefs(), backend, clock);
      await store.load();
    });
    tearDown(() async {
      await store.db.close();
      await env.dispose();
    });

    Future<Reminder> add(String title, String cat, List<int> times,
        {Repeat repeat = Repeat.daily, int weekdays = 0, int monthDay = 1, DateTime? end, MedInfo? med}) async {
      final d = store.draft(categoryKey: cat);
      final id = await store.saveReminder(d.copyWith(
          title: title, times: times, repeat: repeat, weekdays: weekdays, monthDay: monthDay, endDate: end, med: med));
      return store.reminderById(id)!;
    }

    test('create -> alarms exist; edit -> replaced; pause / delete -> gone', () async {
      final w = await add('喝水', 'water', [540, 720, 900, 1080]);
      expect(backend.forReminder(w.id!).length, 4);
      expect(backend.forReminder(w.id!).every((s) => s.match == 'time'), isTrue);
      expect(backend.forReminder(w.id!).first.largeIcon, 'lumi_chichiro');

      await store.saveReminder(w.copyWith(times: [600]));
      final after = backend.forReminder(w.id!);
      expect(after.length, 1);
      expect(occKey(after.single.at), '2026-12-21T10:00');

      await store.setEnabled(store.reminderById(w.id!)!, false);
      expect(backend.forReminder(w.id!), isEmpty);
      await store.setEnabled(store.reminderById(w.id!)!, true);
      expect(backend.forReminder(w.id!).length, 1);

      await store.deleteReminder(store.reminderById(w.id!)!);
      expect(backend.forReminder(w.id!), isEmpty);
      await store.syncNotifications();
      expect(backend.forReminder(w.id!), isEmpty, reason: 'deleted reminders never come back');
    });

    test('weekly, monthly and one-shot layouts', () async {
      final run = await add('運動', 'exercise', [1140], repeat: Repeat.weekdays, weekdays: 1 | 4 | 16);
      final specs = backend.forReminder(run.id!);
      expect(specs.length, 3);
      expect(specs.every((s) => s.match == 'dow'), isTrue);
      expect(specs.map((s) => s.at.weekday).toSet(), {1, 3, 5});

      final bill = await add('繳費', 'important', [720], repeat: Repeat.monthly, monthDay: 5);
      expect(backend.forReminder(bill.id!).single.match, 'dom');
      expect(occKey(backend.forReminder(bill.id!).single.at), '2027-01-05T12:00');

      final end = await add('療程', 'care', [1260], end: DateTime(2026, 12, 24));
      final shots = backend.forReminder(end.id!);
      expect(shots.every((s) => s.match == 'none'), isTrue);
      expect(shots.map((s) => occKey(s.at)).toList(),
          ['2026-12-21T21:00', '2026-12-22T21:00', '2026-12-23T21:00', '2026-12-24T21:00']);
    });

    test('done / snooze / skip / undo and gentle progress', () async {
      final med = await add('吃藥', 'med', [510, 1230], med: const MedInfo(name: '維他命D', dosage: '1', unit: '顆', stock: 3));
      final at = DateTime(2026, 12, 21, 8, 30);

      clock.now = DateTime(2026, 12, 21, 8, 31);
      await store.act(med, at, OccStatus.snoozed);
      final snooze = backend.scheduled[med.id! * kSlots + kSnoozeSlot]!;
      expect(snooze.at, DateTime(2026, 12, 21, 8, 41));
      expect(ReminderScheduler.parse(snooze.payload, clock.now)!.occurrence, at);

      await store.act(store.reminderById(med.id!)!, at, OccStatus.done);
      expect(backend.scheduled.containsKey(med.id! * kSlots + kSnoozeSlot), isFalse);
      expect(store.stardust, kStardustPerDone);
      expect(store.bonds['nimo'], 1);
      expect(store.reminderById(med.id!)!.med!.stock, 2);
      expect((await store.medIntakes()).single['name'], '維他命D');
      expect(store.unlocked.keys, containsAll(['first_letter', 'first_done']));

      // completing again (double tap) does not double count
      await store.act(store.reminderById(med.id!)!, at, OccStatus.done);
      expect(store.stardust, kStardustPerDone);

      await store.undo(store.reminderById(med.id!)!, at);
      expect(store.reminderById(med.id!)!.med!.stock, 3);
      expect(await store.medIntakes(), isEmpty);
      expect(store.stardust, kStardustPerDone, reason: 'stardust is never taken away');

      // an early "done" for 20:30 moves the daily alarm to tomorrow
      await store.act(store.reminderById(med.id!)!, DateTime(2026, 12, 21, 20, 30), OccStatus.done);
      // tonight is done: the next evening alarm the system will ring is tomorrow's
      final evenings = backend.forReminder(med.id!).where((s) => s.at.hour == 20).map((s) => occKey(s.at)).toList()..sort();
      expect(evenings.first, '2026-12-22T20:30');
    });

    test('statuses: today stays pending, past days become unconfirmed, never auto-done', () async {
      clock.now = DateTime(2026, 12, 19, 7, 0);
      final w = await add('喝水', 'water', [540, 900]);
      await store.act(w, DateTime(2026, 12, 19, 9, 0), OccStatus.done);
      await store.act(store.reminderById(w.id!)!, DateTime(2026, 12, 20, 9, 0), OccStatus.skipped);
      clock.now = DateTime(2026, 12, 21, 10, 0);

      final today = await store.today();
      expect(today.map((o) => o.status(clock.now)).toList(), [OccStatus.pending, OccStatus.pending]);
      final occ = await store.occurrences(DateTime(2026, 12, 19), DateTime(2026, 12, 21));
      expect(occ.map((o) => o.status(clock.now)).toList(),
          [OccStatus.done, OccStatus.unconfirmed, OccStatus.skipped, OccStatus.unconfirmed]);

      final week = await store.stats(DateTime(2026, 12, 15), DateTime(2026, 12, 22));
      expect(week.done, 1);
      expect(week.due, 5); // 4 past + today's 09:00 (already due)
      expect(week.rate, closeTo(0.2, 1e-9));
    });

    test('custom categories', () async {
      final c = await store.addCategory('澆花', 'leaf', 0xFFD5EBD9);
      expect(c.builtin, isFalse);
      final d = store.draft(categoryKey: c.key);
      final id = await store.saveReminder(d.copyWith(title: '澆花'));
      expect(store.unlocked.containsKey('custom_cat'), isTrue);
      await store.deleteCategory(c);
      expect(store.categoryOf(store.reminderById(id)!.categoryId).key, 'custom');
    });

    test('backup export -> import into a fresh install restores everything', () async {
      final med = await add('吃藥', 'med', [510], med: const MedInfo(name: '魚油', dosage: '2', unit: '顆', stock: 20));
      await store.act(med, DateTime(2026, 12, 21, 8, 30), OccStatus.done);
      await store.addCategory('繳費', 'pay', 0xFFFBE3A6);
      await store.prefs.setNickname('小米');
      final json = await exportData(store.db, store.prefs);

      final env2 = await TestEnv.create();
      final backend2 = FakeBackend();
      final other = makeStore(await env2.open(kDbVersion), await testPrefs(), backend2, clock);
      await importData(other.db, other.prefs, json);
      await other.load();
      await other.syncNotifications();
      for (final t in backupTables) {
        expect(await other.db.query(t), await store.db.query(t), reason: t);
      }
      expect(other.prefs.nickname, '小米');
      expect(other.stardust, store.stardust);
      expect(backend2.scheduled.keys.toSet(), backend.scheduled.keys.toSet());
      await other.db.close();
      await env2.dispose();
    });

    test('backups from a newer version are refused instead of half-imported', () async {
      final json = await exportData(store.db, store.prefs);
      json['db_schema'] = kDbVersion + 1;
      expect(() => importData(store.db, store.prefs, json), throwsA(isA<BackupError>()));
    });
  });
}
