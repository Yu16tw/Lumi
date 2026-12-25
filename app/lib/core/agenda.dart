import 'dart:math' as math;

import 'models.dart';
import 'store.dart';

/// 委託清單的規則集中在這裡，畫面不自己算。

/// 畫面上該顯示、排序用的時間：從前幾天延過來的用延後時間，其他用原定時間。
DateTime shownAt(Occurrence o) {
  final until = o.log?.status == OccStatus.snoozed ? o.log!.snoozeUntil : null;
  if (until == null) return o.at;
  final t = DateTime.fromMillisecondsSinceEpoch(until);
  return dateOnly(t).isAfter(dateOnly(o.at)) ? t : o.at;
}

/// [from] 起 [days] 天，每天一份清單：當天的項目扣掉延到之後某天的，
/// 加上更早延到那一天的。暫停或刪除的提醒只留已經處理過的紀錄。
Future<List<List<Occurrence>>> agendaDays(AppStore s, DateTime from, int days) async {
  final start = dateOnly(from);
  DateTime day(int i) => DateTime(start.year, start.month, start.day + i);
  final out = List.generate(days, (_) => <Occurrence>[]);
  int indexOf(DateTime d) => dayDiff(start, d);

  for (final o in await s.occurrences(start, day(days))) {
    if (o.log?.status == OccStatus.snoozed) {
      if (!o.reminder.active || dateOnly(shownAt(o)) != dateOnly(o.at)) continue;
    }
    final i = indexOf(o.at);
    if (i >= 0 && i < days) out[i].add(o);
  }

  final rows = await s.db.query('reminder_logs',
      where: "status = 'snoozed' AND snooze_until >= ? AND snooze_until < ?",
      whereArgs: [start.millisecondsSinceEpoch, day(days).millisecondsSinceEpoch]);
  for (final log in rows.map(LogEntry.fromRow)) {
    final r = s.reminderById(log.reminderId);
    if (r == null || !r.active) continue;
    final o = Occurrence(r, log.occurrence, log);
    final at = shownAt(o);
    // 同一天內的延後已經在上面那一輪了
    if (dateOnly(at) == dateOnly(o.at)) continue;
    final i = indexOf(at);
    if (i >= 0 && i < days) out[i].add(o);
  }

  for (final list in out) {
    list.sort((a, b) => shownAt(a).compareTo(shownAt(b)));
  }
  return out;
}

Future<List<Occurrence>> agendaToday(AppStore s) async => (await agendaDays(s, s.clock(), 1)).single;

/// 一週以上才輪到一次的規則：錯過時只留最近那一次。
bool _rare(Reminder r) => switch (r.repeat) {
      Repeat.weekly || Repeat.monthly => true,
      Repeat.interval => r.intervalDays >= 7,
      Repeat.weekdays => [for (var i = 0; i < 7; i++) r.weekdays & (1 << i)].where((b) => b != 0).length == 1,
      Repeat.once || Repeat.daily => false,
    };

/// 待整理：時間過了、還沒處理的。新的在前。
Future<List<Occurrence>> agendaTidy(AppStore s) async {
  final today = dateOnly(s.clock());
  final candidates = <(Reminder, DateTime)>[];
  for (final r in s.reminders) {
    if (!r.active || r.times.isEmpty) continue;
    final created = dateOnly(DateTime.fromMillisecondsSinceEpoch(r.createdAt));
    if (r.repeat == Repeat.once) {
      final d = dateOnly(r.startDate);
      if (d.isBefore(today) && !d.isBefore(created)) {
        candidates.addAll([for (final at in r.occurrencesOn(d)) (r, at)]);
      }
    } else if (_rare(r)) {
      // 最近一次（含今天）；今天就輪到了，舊的那次自然換掉。
      final span = math.max(62, r.intervalDays);
      for (var i = 0; i <= span; i++) {
        final d = DateTime(today.year, today.month, today.day - i);
        if (d.isBefore(created)) break;
        if (!r.occursOn(d)) continue;
        if (i > 0) candidates.add((r, r.occurrencesOn(d).last));
        break;
      }
    }
  }
  if (candidates.isEmpty) return [];

  final first = candidates.map((c) => c.$2).reduce((a, b) => a.isBefore(b) ? a : b);
  final logs = {
    for (final row in await s.db.query('reminder_logs', where: 'occurrence >= ?', whereArgs: [occKey(first)]))
      '${row['reminder_id']}|${row['occurrence']}': LogEntry.fromRow(row),
  };
  bool open(LogEntry? l) {
    if (l == null) return true;
    if (l.status != OccStatus.snoozed) return false;
    // 延後的時間也過了一天
    final until = l.snoozeUntil;
    return until == null || until < today.millisecondsSinceEpoch;
  }

  return [
    for (final (r, at) in candidates)
      if (open(logs['${r.id}|${occKey(at)}'])) Occurrence(r, at, logs['${r.id}|${occKey(at)}']),
  ]..sort((a, b) => b.at.compareTo(a.at));
}

/// 下一次還沒處理的時間（已排程、已標記用）。[answered] 是處理過的 `occKey`。
DateTime? nextOpen(Reminder r, DateTime now, Set<String> answered) {
  if (!r.active || r.times.isEmpty) return null;
  final today = dateOnly(now);
  final start = r.startDate.isAfter(today) ? dateOnly(r.startDate) : today;
  final span = math.max(400, r.intervalDays + answered.length);
  for (var i = 0; i <= span; i++) {
    for (final at in r.occurrencesOn(DateTime(start.year, start.month, start.day + i))) {
      if (at.isAfter(now) && !answered.contains(occKey(at))) return at;
    }
  }
  return null;
}
