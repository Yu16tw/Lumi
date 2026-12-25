/// 委託所的六張清單：上方的籤條，以及每張清單要放什麼。
library;

import 'package:flutter/material.dart';

import '../core/agenda.dart';
import '../core/models.dart';
import '../core/reminder_extras.dart';
import '../core/store.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import 'study.dart';

enum SmartList { today, tidy, scheduled, all, flagged, done }

const smartListNames = <SmartList, String>{
  SmartList.today: '今天',
  SmartList.tidy: '待整理',
  SmartList.scheduled: '已排程',
  SmartList.all: '全部',
  SmartList.flagged: '已標記',
  SmartList.done: '已完成',
};

/// 一次讀幾筆完成紀錄。
const kDonePage = 50;

/// 這一次實際會在什麼時候：延後過的看延後時間。
DateTime whenOf(Occurrence o) {
  final until = o.log?.status == OccStatus.snoozed ? o.log!.snoozeUntil : null;
  return until == null ? o.at : DateTime.fromMillisecondsSinceEpoch(until);
}

/// 還沒做完也沒放下。
bool isOpen(Occurrence o) => o.log == null || o.log!.status == OccStatus.snoozed;

class SmartData {
  const SmartData({
    this.today = const [],
    this.tidy = const [],
    this.scheduled = const [],
    this.targets = const {},
    this.finished = const {},
    this.flagged = const {},
    this.done = const [],
    this.moreDone = false,
  });

  final List<Occurrence> today, tidy;

  /// 每個啟用中的提醒只有下一次，早的在前。
  final List<Occurrence> scheduled;

  /// 提醒 id → 「完成」會作用在哪一次（最近一次還沒處理的）。
  final Map<int, Occurrence> targets;

  /// 做完或放下了的單次委託。
  final Set<int> finished;

  /// 有旗標的提醒 uid。
  final Set<String> flagged;

  final List<LogEntry> done;
  final bool moreDone;

  static Future<SmartData> load(AppStore s, {int doneLimit = kDonePage}) async {
    final now = s.clock();
    final today = dateOnly(now);
    final endOfToday = DateTime(today.year, today.month, today.day, 23, 59, 59);
    final reminders = s.reminders;

    final logs = <int, Map<String, LogEntry>>{};
    void add(List<Map<String, Object?>> rows) {
      for (final l in rows.map(LogEntry.fromRow)) {
        logs.putIfAbsent(l.reminderId, () => {})[occKey(l.occurrence)] = l;
      }
    }

    add(await s.db.query('reminder_logs', where: 'occurrence >= ?', whereArgs: [occKey(today)]));
    add(await s.db.query('reminder_logs',
        where: "status = 'snoozed' AND snooze_until > ?", whereArgs: [now.millisecondsSinceEpoch]));
    // 單次委託的那一天可能早就過了
    for (final r in reminders.where((r) => r.repeat == Repeat.once && r.startDate.isBefore(today))) {
      add(await s.db.query('reminder_logs', where: 'reminder_id = ?', whereArgs: [r.id]));
    }

    final targets = <int, Occurrence>{};
    final scheduled = <Occurrence>[];
    final finished = <int>{};
    for (final r in reminders) {
      final mine = logs[r.id] ?? const <String, LogEntry>{};
      final closed = {
        for (final e in mine.entries)
          if (e.value.status != OccStatus.snoozed) e.key,
      };
      Occurrence occ(DateTime at) => Occurrence(r, at, mine[occKey(at)]);
      final once = r.repeat == Repeat.once;
      final onceTimes = once ? r.occurrencesOn(r.startDate) : const <DateTime>[];
      if (once && onceTimes.isNotEmpty && onceTimes.every((at) => closed.contains(occKey(at)))) finished.add(r.id!);
      if (!r.active) continue;

      final DateTime? target = once
          ? onceTimes.where((at) => !closed.contains(occKey(at))).firstOrNull
          : r.occurrencesOn(today).where((at) => !closed.contains(occKey(at))).firstOrNull ??
              nextOpen(r, endOfToday, closed);
      if (target != null) targets[r.id!] = occ(target);

      final coming = [
        if (once)
          for (final at in onceTimes)
            if (!closed.contains(occKey(at))) occ(at),
        if (!once) ...[
          if (nextOpen(r, now, mine.keys.toSet()) case final at?) occ(at),
          for (final l in mine.values)
            if (l.status == OccStatus.snoozed) Occurrence(r, l.occurrence, l),
        ],
      ].where((o) => whenOf(o).isAfter(now)).toList()
        ..sort((a, b) => whenOf(a).compareTo(whenOf(b)));
      if (coming.isNotEmpty) scheduled.add(coming.first);
    }
    scheduled.sort((a, b) => whenOf(a).compareTo(whenOf(b)));

    final done = await s.doneLogs(limit: doneLimit + 1);
    return SmartData(
      today: await agendaToday(s),
      tidy: await agendaTidy(s),
      scheduled: scheduled,
      targets: targets,
      finished: finished,
      flagged: ReminderExtras(s.prefs).flagged,
      done: done.take(doneLimit).toList(),
      moreDone: done.length > doneLimit,
    );
  }
}

/// 橫向捲動的籤條。「待整理」只在有東西時出現，只點一個小點、不數數量。
class SmartListBar extends StatelessWidget {
  const SmartListBar({super.key, required this.selected, required this.onSelected, this.todayOpen = 0, this.hasTidy = false});

  /// Null 表示目前看的不是任何一張清單（紀錄）。
  final SmartList? selected;
  final ValueChanged<SmartList> onSelected;
  final int todayOpen;
  final bool hasTidy;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(children: [
          for (final list in SmartList.values)
            if (list != SmartList.tidy || hasTidy || selected == SmartList.tidy)
              Padding(padding: const EdgeInsets.only(right: 8), child: _chip(list)),
        ]),
      );

  Widget _chip(SmartList list) {
    final on = list == selected;
    final count = list == SmartList.today && todayOpen > 0 ? ' $todayOpen' : '';
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        key: Key('list-${list.name}'),
        color: on ? Wood.walnut : Wood.paper,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(Wood.chip + Wood.round)),
          side: BorderSide(color: on ? Wood.walnutDeep : Wood.line),
        ),
        child: InkWell(
          enableFeedback: false,
          onTap: uiTap(() => onSelected(list), UiSound.tab),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${smartListNames[list]}$count',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: on ? Wood.paper : Lumi.ink)),
                if (list == SmartList.tidy && hasTidy) ...[
                  const SizedBox(width: 5),
                  Container(
                    key: const Key('tidy-dot'),
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Lumi.lavender),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
