import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' hide Category;
import 'package:sqflite/sqflite.dart';

import '../data.dart';
import 'db.dart';
import 'models.dart';
import 'notif_copy.dart';
import 'notes.dart';
import 'prefs.dart';
import 'reminder_extras.dart';
import 'scheduler.dart';

class Achievement {
  final String key, name, desc, icon;
  const Achievement(this.key, this.name, this.desc, this.icon);
}

/// Gentle milestones only: no streaks, nothing that can be lost.
const achievementList = <Achievement>[
  Achievement('first_letter', '第一封委託', '在星光委託所寫下第一個提醒', 'letter'),
  Achievement('first_done', '第一顆星光', '完成第一個提醒', 'star'),
  Achievement('done_10', '十顆星光', '累積完成 10 次提醒', 'sparkle'),
  Achievement('done_50', '星光收藏家', '累積完成 50 次提醒', 'jar'),
  Achievement('done_100', '星河守護者', '累積完成 100 次提醒', 'moon'),
  Achievement('water_8', '小水滴', '累積完成 8 次喝水提醒', 'water'),
  Achievement('custom_cat', '自己的分類', '建立一個自訂分類', 'heart'),
  Achievement('friends_all', '十位好朋友', '和十位夥伴都一起完成過提醒', 'pets'),
];

const kStardustPerDone = 10;

/// [AppStore.act] 改動了什麼，立即復原時照著放回去。
class ActReceipt {
  final int reminderId;
  final String occurrence, status, companion;
  final int actedAt;

  /// 原本的紀錄列；沒有表示這次才新增。
  final Map<String, Object?>? previous;

  /// 這次給了星光與好感。
  final bool rewarded;

  /// 這次寫入或移除的用藥紀錄，以及藥物庫存前後的值。
  final bool addedIntake;
  final Map<String, Object?>? removedIntake;
  final int? stockBefore, stockAfter;

  const ActReceipt({
    required this.reminderId,
    required this.occurrence,
    required this.status,
    required this.companion,
    required this.actedAt,
    required this.previous,
    required this.rewarded,
    required this.addedIntake,
    required this.removedIntake,
    required this.stockBefore,
    required this.stockAfter,
  });
}

class DayStats {
  final DateTime day;
  int done = 0, skipped = 0, snoozed = 0, unconfirmed = 0, pending = 0;
  DayStats(this.day);
  int get due => done + skipped + snoozed + unconfirmed;
}

class PeriodStats {
  final List<DayStats> days;
  PeriodStats(this.days);
  int get done => days.fold(0, (a, d) => a + d.done);
  int get due => days.fold(0, (a, d) => a + d.due);
  double? get rate => due == 0 ? null : done / due;
}

/// Single source of truth for the UI. Every write goes to SQLite first and
/// then re-syncs that reminder's system notifications.
class AppStore extends ChangeNotifier {
  AppStore({required this.db, required this.prefs, required this.scheduler, DateTime Function()? clock})
      : clock = clock ?? DateTime.now;

  final Database db;
  final Prefs prefs;
  final ReminderScheduler scheduler;
  final DateTime Function() clock;

  /// 星光手札 (v1.3.0): same database, same transactions, same backups.
  late final NotesRepo notes = NotesRepo(db, clock: clock);

  List<Category> categories = [];

  /// Including soft-deleted ones (kept so history stays complete).
  List<Reminder> allReminders = [];
  Map<String, int> bonds = {};
  Map<String, int> unlocked = {};
  int stardust = 0;

  /// Set when an action unlocks something; the UI shows it once and clears it.
  Achievement? justUnlocked;
  int scheduledCount = 0;

  List<Reminder> get reminders => allReminders.where((r) => !r.deleted).toList();

  Category categoryOf(int id) =>
      categories.firstWhere((c) => c.id == id, orElse: () => categories.firstWhere((c) => c.key == 'custom'));
  Category categoryByKey(String key) => categories.firstWhere((c) => c.key == key);
  Reminder? reminderById(int id) {
    for (final r in allReminders) {
      if (r.id == id) return r;
    }
    return null;
  }

  Future<void> load() async {
    categories = (await db.query('categories', orderBy: 'sort, id')).map(Category.fromRow).toList();
    final times = <int, List<int>>{};
    for (final t in await db.query('reminder_times')) {
      times.putIfAbsent(t['reminder_id'] as int, () => []).add(t['minute'] as int);
    }
    final meds = {
      for (final m in await db.query('medications')) m['reminder_id'] as int: MedInfo.fromRow(m),
    };
    allReminders = [
      for (final r in await db.query('reminders', orderBy: 'id'))
        Reminder.fromRow(r, times[r['id']] ?? const [], meds[r['id']]),
    ];
    bonds = {for (final b in await db.query('creature_bonds')) b['creature'] as String: b['affinity'] as int};
    unlocked = {for (final a in await db.query('achievements')) a['key'] as String: a['unlocked_at'] as int};
    stardust = Sqflite.firstIntValue(await db.rawQuery("SELECT value FROM progress WHERE key = 'stardust'")) ?? 0;
    // not awaited: the cache is updated at once, and screens must not wait for the disk
    unawaited(ReminderExtras(prefs).prune(clock()));
    notifyListeners();
  }

  // ------------------------------------------------------------ notifications

  /// Rotating notification lines; without them the fixed sentences below are used.
  NotifCopy? notifCopy;

  NotifText notifText(Reminder r) {
    final c = creatures.firstWhere((c) => c.id == r.companion, orElse: () => creatures.first);
    final body = r.description.trim().isNotEmpty
        ? r.description.trim()
        : r.med != null
            ? '${r.med!.summary}\n${c.zh}陪你一起，慢慢來就好。'
            : '${c.zh}帶著星光信來囉，有空的時候再處理就好。';
    return (title: r.title, body: body);
  }

  /// One alert's own text. What the user wrote themselves is never replaced.
  String? _notifBody(Reminder r, DateTime at) {
    if (r.description.trim().isNotEmpty) return null;
    final line = notifCopy?.lineFor(uid: r.uid, category: categoryOf(r.categoryId).key, companion: r.companion, at: at);
    if (line == null) return null;
    return r.med != null ? '${r.med!.summary}\n$line' : line;
  }

  Future<Map<int, List<LogEntry>>> _recentLogs({int? only}) async {
    final now = clock();
    final from = occKey(now.subtract(const Duration(days: 2)));
    // an old occurrence that was put off until later still has to ring
    const recent = '(occurrence >= ? OR snooze_until > ?)';
    final rows = await db.query('reminder_logs',
        where: only == null ? recent : '$recent AND reminder_id = ?',
        whereArgs: [from, now.millisecondsSinceEpoch, ?only]);
    final out = <int, List<LogEntry>>{};
    for (final r in rows) {
      final l = LogEntry.fromRow(r);
      out.putIfAbsent(l.reminderId, () => []).add(l);
    }
    return out;
  }

  /// Full re-sync: at app start, after an update, a restore, a time-zone
  /// change or a permission change.
  Future<int> syncNotifications() async {
    scheduledCount = await scheduler.sync(reminders, await _recentLogs(), clock(), notifText, body: _notifBody);
    await notifCopy?.save(clock());
    return scheduledCount;
  }

  Future<void> _syncOne(int id) async {
    await scheduler.sync(allReminders.where((r) => r.id == id).toList(), await _recentLogs(only: id), clock(),
        notifText,
        only: id,
        body: _notifBody);
    await notifCopy?.save(clock());
  }

  // ------------------------------------------------------------ reminders

  Reminder draft({String categoryKey = 'custom'}) {
    final now = clock();
    final cat = categoryByKey(categoryKey);
    final nextHour = math.min(23 * 60, (now.hour + 1) * 60);
    return Reminder(
      title: '',
      categoryId: cat.id,
      icon: cat.icon,
      startDate: dateOnly(now),
      times: [nextHour],
      notifyStyle: prefs.defaultNotifyStyle,
      sound: prefs.defaultSound,
      snoozeMinutes: prefs.defaultSnooze,
      companion: categoryCompanion[cat.key] ?? prefs.defaultCompanion,
    );
  }

  Future<int> saveReminder(Reminder r) async {
    final now = clock().millisecondsSinceEpoch;
    late int id;
    await db.transaction((txn) async {
      final row = r.toRow()
        ..remove('id')
        ..['updated_at'] = now;
      if (r.id == null) {
        row['created_at'] = now;
        id = await txn.insert('reminders', row);
      } else {
        id = r.id!;
        row.remove('created_at');
        await txn.update('reminders', row, where: 'id = ?', whereArgs: [id]);
      }
      await txn.delete('reminder_times', where: 'reminder_id = ?', whereArgs: [id]);
      for (final m in r.times) {
        await txn.insert('reminder_times', {'reminder_id': id, 'minute': m});
      }
      if (r.med != null) {
        await txn.insert('medications', r.med!.toRow(id), conflictAlgorithm: ConflictAlgorithm.replace);
      } else {
        await txn.delete('medications', where: 'reminder_id = ?', whereArgs: [id]);
      }
    });
    await load();
    await _syncOne(id);
    await _evaluate();
    return id;
  }

  Future<void> setEnabled(Reminder r, bool on) async {
    await db.update('reminders', {'enabled': on ? 1 : 0, 'updated_at': clock().millisecondsSinceEpoch},
        where: 'id = ?', whereArgs: [r.id]);
    await load();
    await _syncOne(r.id!);
  }

  /// Soft delete: no more alerts, but its history stays.
  Future<void> deleteReminder(Reminder r) async {
    final now = clock().millisecondsSinceEpoch;
    await db.update('reminders', {'deleted_at': now, 'enabled': 0, 'updated_at': now},
        where: 'id = ?', whereArgs: [r.id]);
    await load();
    await _syncOne(r.id!);
  }

  Future<Category> addCategory(String name, String icon, int color) async {
    final id = await db.insert('categories', {
      'key': 'u_${newUid().substring(0, 10)}',
      'name': name.trim(),
      'icon': icon,
      'color': color,
      'builtin': 0,
      'sort': 100 + categories.length,
      'created_at': clock().millisecondsSinceEpoch,
    });
    await load();
    await _evaluate();
    return categories.firstWhere((c) => c.id == id);
  }

  Future<void> deleteCategory(Category c) async {
    if (c.builtin) return;
    final fallback = categoryByKey('custom');
    await db.transaction((txn) async {
      await txn.update('reminders', {'category_id': fallback.id}, where: 'category_id = ?', whereArgs: [c.id]);
      await txn.delete('categories', where: 'id = ?', whereArgs: [c.id]);
    });
    await load();
  }

  // ------------------------------------------------------------ occurrences

  Future<Map<String, LogEntry>> _logsBetween(DateTime from, DateTime to) async {
    final rows = await db.query('reminder_logs',
        where: 'occurrence >= ? AND occurrence < ?', whereArgs: [occKey(dateOnly(from)), occKey(dateOnly(to))]);
    return {for (final r in rows) '${r['reminder_id']}|${r['occurrence']}': LogEntry.fromRow(r)};
  }

  /// Occurrences on each day in [from, to) — computed from the rules, merged
  /// with what was logged. Logged items of paused / deleted reminders still
  /// show; their unanswered ones do not.
  Future<List<Occurrence>> occurrences(DateTime from, DateTime to) async {
    final logs = await _logsBetween(from, to);
    final out = <Occurrence>[];
    final seen = <String>{};
    for (var d = dateOnly(from); d.isBefore(to); d = DateTime(d.year, d.month, d.day + 1)) {
      for (final r in allReminders) {
        final created = dateOnly(DateTime.fromMillisecondsSinceEpoch(r.createdAt));
        if (d.isBefore(created)) continue;
        for (final at in r.occurrencesOn(d)) {
          final k = '${r.id}|${occKey(at)}';
          final log = logs[k];
          if (log == null && !r.active) continue;
          seen.add(k);
          out.add(Occurrence(r, at, log));
        }
      }
    }
    // Logged occurrences whose rule has since changed still count.
    for (final e in logs.entries) {
      if (seen.contains(e.key)) continue;
      final r = reminderById(e.value.reminderId);
      if (r != null) out.add(Occurrence(r, e.value.occurrence, e.value));
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  Future<List<Occurrence>> today() {
    final d = dateOnly(clock());
    return occurrences(d, DateTime(d.year, d.month, d.day + 1));
  }

  Future<PeriodStats> stats(DateTime from, DateTime to) async {
    final now = clock();
    final days = <String, DayStats>{};
    for (var d = dateOnly(from); d.isBefore(to); d = DateTime(d.year, d.month, d.day + 1)) {
      days[ymd(d)] = DayStats(d);
    }
    for (final o in await occurrences(from, to)) {
      final s = days[ymd(o.at)];
      if (s == null) continue;
      final st = o.status(now);
      final due = !o.at.isAfter(now);
      switch (st) {
        case OccStatus.done:
          s.done++;
        case OccStatus.skipped:
          s.skipped++;
        case OccStatus.snoozed:
          s.snoozed++;
        case OccStatus.unconfirmed:
          s.unconfirmed++;
        case OccStatus.pending:
          if (due) {
            s.unconfirmed++;
          } else {
            s.pending++;
          }
      }
    }
    return PeriodStats(days.values.toList());
  }

  // ------------------------------------------------------------ actions

  /// Finished items, newest first.
  Future<List<LogEntry>> doneLogs({int limit = 50, int offset = 0}) async => (await db.query('reminder_logs',
          where: "status = 'done'", orderBy: 'acted_at DESC, id DESC', limit: limit, offset: offset))
      .map(LogEntry.fromRow)
      .toList();

  /// Records what the user did with one occurrence. Completing earns
  /// stardust and friendship; skipping or snoozing never costs anything.
  /// [until] sets when a snoozed one rings again; without it the reminder's
  /// own minutes are used.
  Future<ActReceipt> act(Reminder r, DateTime occurrence, OccStatus status, {DateTime? until}) async {
    assert(status == OccStatus.done || status == OccStatus.skipped || status == OccStatus.snoozed);
    final now = clock();
    final key = occKey(occurrence);
    Future<int?> stockOf(Transaction txn) async =>
        Sqflite.firstIntValue(await txn.rawQuery('SELECT stock FROM medications WHERE reminder_id = ?', [r.id]));
    final receipt = await db.transaction((txn) async {
      final stockBefore = await stockOf(txn);
      var rewarded = false, addedIntake = false;
      Map<String, Object?>? removedIntake;
      final ex = await txn.query('reminder_logs', where: 'reminder_id = ? AND occurrence = ?', whereArgs: [r.id, key]);
      final prev = ex.isEmpty ? null : ex.first['status'] as String;
      final vals = <String, Object?>{
        'status': status.name,
        'acted_at': now.millisecondsSinceEpoch,
        'snooze_until': status == OccStatus.snoozed
            ? (until ?? now.add(Duration(minutes: r.snoozeMinutes))).millisecondsSinceEpoch
            : null,
      };
      final int logId;
      if (ex.isEmpty) {
        logId = await txn.insert('reminder_logs', {...vals, 'reminder_id': r.id, 'occurrence': key});
      } else {
        logId = ex.first['id'] as int;
        await txn.update('reminder_logs', vals, where: 'id = ?', whereArgs: [logId]);
      }
      if (status == OccStatus.done && prev != 'done') {
        rewarded = true;
        if (r.med != null) {
          addedIntake = true;
          await txn.insert(
              'med_intakes',
              {
                'log_id': logId,
                'name': r.med!.name,
                'dosage': r.med!.dosage,
                'unit': r.med!.unit,
                'taken_at': now.millisecondsSinceEpoch,
              },
              conflictAlgorithm: ConflictAlgorithm.replace);
          if ((r.med!.stock ?? 0) > 0) {
            await txn.rawUpdate('UPDATE medications SET stock = stock - ? WHERE reminder_id = ? AND stock > 0',
                [_doseUnits(r.med!), r.id]);
            await txn.rawUpdate('UPDATE medications SET stock = 0 WHERE reminder_id = ? AND stock < 0', [r.id]);
          }
        }
        // Insert-or-ignore then update: works on Android 7's SQLite 3.9, which
        // has no UPSERT (ON CONFLICT DO UPDATE needs SQLite 3.24).
        await txn.rawInsert('INSERT OR IGNORE INTO progress(key, value) VALUES(?, 0)', ['stardust']);
        await txn.rawUpdate('UPDATE progress SET value = value + ? WHERE key = ?', [kStardustPerDone, 'stardust']);
        await txn.rawInsert('INSERT OR IGNORE INTO creature_bonds(creature, affinity, updated_at) VALUES(?, 0, ?)',
            [r.companion, now.millisecondsSinceEpoch]);
        await txn.rawUpdate('UPDATE creature_bonds SET affinity = affinity + 1, updated_at = ? WHERE creature = ?',
            [now.millisecondsSinceEpoch, r.companion]);
      } else if (status != OccStatus.done && prev == 'done') {
        final old = await txn.query('med_intakes', where: 'log_id = ?', whereArgs: [logId]);
        removedIntake = old.isEmpty ? null : Map.of(old.first);
        await _undoIntake(txn, r, logId);
      }
      return ActReceipt(
        reminderId: r.id!,
        occurrence: key,
        status: status.name,
        companion: r.companion,
        actedAt: now.millisecondsSinceEpoch,
        previous: ex.isEmpty ? null : Map.of(ex.first),
        rewarded: rewarded,
        addedIntake: addedIntake,
        removedIntake: removedIntake,
        stockBefore: stockBefore,
        stockAfter: await stockOf(txn),
      );
    });
    await load();
    await _syncOne(r.id!);
    await _evaluate();
    return receipt;
  }

  /// Takes back exactly what one [act] did, also the stardust and friendship
  /// it gave. Does nothing and returns false if the record changed since.
  Future<bool> undoAct(ActReceipt receipt) async {
    final done = await db.transaction((txn) async {
      final ex = await txn.query('reminder_logs',
          where: 'reminder_id = ? AND occurrence = ?', whereArgs: [receipt.reminderId, receipt.occurrence]);
      if (ex.isEmpty || ex.first['acted_at'] != receipt.actedAt || ex.first['status'] != receipt.status) return false;
      final logId = ex.first['id'] as int;
      if (receipt.addedIntake) await txn.delete('med_intakes', where: 'log_id = ?', whereArgs: [logId]);
      if (receipt.removedIntake case final row?) {
        await txn.insert('med_intakes', row, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      // by the difference, so a change made in between is not overwritten
      if ((receipt.stockBefore, receipt.stockAfter) case (final before?, final after?) when before != after) {
        await txn.rawUpdate(
            'UPDATE medications SET stock = MAX(0, stock + ?) WHERE reminder_id = ? AND stock IS NOT NULL',
            [before - after, receipt.reminderId]);
      }
      if (receipt.previous case final row?) {
        await txn.update('reminder_logs', row, where: 'id = ?', whereArgs: [logId]);
      } else {
        await txn.delete('reminder_logs', where: 'id = ?', whereArgs: [logId]);
      }
      if (receipt.rewarded) {
        await txn.rawUpdate(
            'UPDATE progress SET value = MAX(0, value - ?) WHERE key = ?', [kStardustPerDone, 'stardust']);
        await txn.rawUpdate('UPDATE creature_bonds SET affinity = MAX(0, affinity - 1), updated_at = ? WHERE creature = ?',
            [clock().millisecondsSinceEpoch, receipt.companion]);
      }
      return true;
    });
    if (done) {
      await load();
      await _syncOne(receipt.reminderId);
    }
    return done;
  }

  /// Back to "pending" (an accidental tap). Earned stardust is kept.
  Future<void> undo(Reminder r, DateTime occurrence) async {
    await db.transaction((txn) async {
      final ex = await txn.query('reminder_logs',
          where: 'reminder_id = ? AND occurrence = ?', whereArgs: [r.id, occKey(occurrence)]);
      if (ex.isEmpty) return;
      final id = ex.first['id'] as int;
      if (ex.first['status'] == 'done') await _undoIntake(txn, r, id);
      await txn.delete('reminder_logs', where: 'id = ?', whereArgs: [id]);
    });
    await load();
    await _syncOne(r.id!);
  }

  Future<void> _undoIntake(Transaction txn, Reminder r, int logId) async {
    final n = await txn.delete('med_intakes', where: 'log_id = ?', whereArgs: [logId]);
    if (n > 0 && r.med?.stock != null) {
      await txn.rawUpdate('UPDATE medications SET stock = stock + ? WHERE reminder_id = ? AND stock IS NOT NULL',
          [_doseUnits(r.med!), r.id]);
    }
  }

  static int _doseUnits(MedInfo m) => math.max(1, double.tryParse(m.dosage.trim())?.ceil() ?? 1);

  Future<List<Map<String, Object?>>> medIntakes({int limit = 200}) => db.rawQuery(
      'SELECT i.*, l.reminder_id, l.occurrence FROM med_intakes i JOIN reminder_logs l ON l.id = i.log_id '
      'ORDER BY i.taken_at DESC LIMIT ?',
      [limit]);

  // ------------------------------------------------------------ achievements

  Future<void> _evaluate() async {
    Future<int> count(String sql) async => Sqflite.firstIntValue(await db.rawQuery(sql)) ?? 0;
    final done = await count("SELECT COUNT(*) FROM reminder_logs WHERE status = 'done'");
    final water = await count("SELECT COUNT(*) FROM reminder_logs l JOIN reminders r ON r.id = l.reminder_id "
        "JOIN categories c ON c.id = r.category_id WHERE l.status = 'done' AND c.key = 'water'");
    final checks = <String, bool>{
      'first_letter': allReminders.isNotEmpty,
      'first_done': done >= 1,
      'done_10': done >= 10,
      'done_50': done >= 50,
      'done_100': done >= 100,
      'water_8': water >= 8,
      'custom_cat': categories.any((c) => !c.builtin),
      'friends_all': creatures.every((c) => (bonds[c.id] ?? 0) > 0),
    };
    final now = clock().millisecondsSinceEpoch;
    Achievement? fresh;
    for (final a in achievementList) {
      if (checks[a.key] != true || unlocked.containsKey(a.key)) continue;
      await db.insert('achievements', {'key': a.key, 'unlocked_at': now}, conflictAlgorithm: ConflictAlgorithm.ignore);
      unlocked[a.key] = now;
      fresh = a;
    }
    if (fresh != null) {
      justUnlocked = fresh;
      notifyListeners();
    }
  }

  Future<int> get schemaVersion => db.getVersion();

  /// Lets outside code (time-zone change, resume) ask the UI to rebuild.
  void touch() => notifyListeners();
}
