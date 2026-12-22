import 'dart:convert';

import 'models.dart';

/// One system notification LUMI wants to exist.
class NotifSpec {
  final int id;

  /// Local wall-clock time of the (first) alert.
  final DateTime at;

  /// 'none' (one-shot), 'time' (daily), 'dow' (weekly), 'dom' (monthly).
  final String match;
  final String title;
  final String body;
  final String channel;
  final String largeIcon;
  final String payload;

  /// Shows the 完成 / 稍後提醒 buttons (reminders only).
  final bool actions;

  const NotifSpec({
    required this.id,
    required this.at,
    required this.match,
    required this.title,
    required this.body,
    required this.channel,
    required this.largeIcon,
    required this.payload,
    this.actions = true,
  });

  @override
  String toString() => 'NotifSpec($id @ ${occKey(at)} $match)';
}

class PendingNotif {
  final int id;
  final String? payload;
  const PendingNotif(this.id, this.payload);
}

/// The system side (flutter_local_notifications on Android, a fake in tests).
abstract class NotifBackend {
  Future<List<PendingNotif>> pending();
  Future<void> schedule(NotifSpec spec);
  Future<void> cancel(int id);
}

/// Where a notification tap / action points to.
class NotifTarget {
  final int reminderId;
  final DateTime occurrence;
  const NotifTarget(this.reminderId, this.occurrence);
}

/// Notification ids are `reminderId * 1000 + slot`, so ids never collide
/// between reminders and every reminder owns a fixed id block:
///   0..199   repeating alarms (time index, x7 weekday for weekly)
///   200..998 one-shot alarms inside the scheduling horizon
///   999      the snoozed alert
const kSlots = 1000;
const kOneShotBase = 200;
const kSnoozeSlot = 999;

/// Ids from here on belong to the island notices, not to reminders.
const kReminderIdEnd = 2000000000;

typedef NotifText = ({String title, String body});

class ReminderScheduler {
  final NotifBackend backend;
  final int horizonDays;
  final int maxPerReminder;
  final int maxTotal;

  ReminderScheduler(this.backend, {this.horizonDays = 45, this.maxPerReminder = 60, this.maxTotal = 450});

  static String channelFor(Reminder r) {
    final vib = r.notifyStyle == 'sound_vibrate' || r.notifyStyle == 'vibrate';
    final sound = (r.notifyStyle == 'sound_vibrate' || r.notifyStyle == 'sound') ? r.sound : 'none';
    return 'lumi_${sound}_${vib ? 'v' : 'q'}';
  }

  /// Daily / weekly / monthly rules without an end date repeat natively in
  /// AlarmManager, so they keep firing even if the app is never opened again.
  /// Everything else (once, every-N-days, end dates, day 29-31) is laid out
  /// as one-shot alarms over [horizonDays] and topped up on every sync.
  static bool repeatsNatively(Reminder r) =>
      r.endDate == null &&
      (r.repeat == Repeat.daily ||
          r.repeat == Repeat.weekly ||
          r.repeat == Repeat.weekdays ||
          (r.repeat == Repeat.monthly && r.monthDay <= 28));

  List<NotifSpec> specsFor(Reminder r, List<LogEntry> logs, DateTime now, NotifText text) {
    if (!r.active || r.id == null || r.times.isEmpty) return const [];
    final base = r.id! * kSlots;
    final answered = {
      for (final l in logs)
        if (l.status == OccStatus.done || l.status == OccStatus.skipped || l.status == OccStatus.snoozed)
          occKey(l.occurrence),
    };
    final t = text;
    final channel = channelFor(r);
    final icon = 'lumi_${r.companion}';
    NotifSpec spec(int slot, DateTime at, String match, Map<String, Object> extra) => NotifSpec(
          id: base + slot,
          at: at,
          match: match,
          title: t.title,
          body: t.body,
          channel: channel,
          largeIcon: icon,
          payload: jsonEncode({'r': r.id, ...extra}),
        );

    final out = <NotifSpec>[];
    if (repeatsNatively(r)) {
      // First alert = next occurrence not already answered; the alarm then
      // repeats on its own.
      DateTime? first(int minute, bool Function(DateTime) dayOk) {
        final today = dateOnly(now);
        for (var i = 0; i < 400; i++) {
          final day = DateTime(today.year, today.month, today.day + i);
          if (!r.occursOn(day) || !dayOk(day)) continue;
          final at = atMinute(day, minute);
          if (!at.isAfter(now) || answered.contains(occKey(at))) continue;
          return at;
        }
        return null;
      }

      for (var ti = 0; ti < r.times.length && ti < 24; ti++) {
        final m = r.times[ti];
        if (r.repeat == Repeat.daily) {
          final at = first(m, (_) => true);
          if (at != null) out.add(spec(ti, at, 'time', {'m': m}));
        } else if (r.repeat == Repeat.monthly) {
          final at = first(m, (_) => true);
          if (at != null) out.add(spec(ti, at, 'dom', {'m': m}));
        } else {
          final days = r.repeat == Repeat.weekly ? {r.startDate.weekday} : {for (var w = 1; w <= 7; w++) if (r.weekdays & (1 << (w - 1)) != 0) w};
          for (final w in days) {
            final at = first(m, (d) => d.weekday == w);
            if (at != null) out.add(spec(ti * 7 + (w - 1), at, 'dow', {'m': m}));
          }
        }
      }
    } else {
      final today = dateOnly(now);
      var k = 0;
      for (var i = 0; i <= horizonDays && k < maxPerReminder; i++) {
        final day = DateTime(today.year, today.month, today.day + i);
        for (final at in r.occurrencesOn(day)) {
          if (!at.isAfter(now) || answered.contains(occKey(at))) continue;
          if (k >= maxPerReminder) break;
          out.add(spec(kOneShotBase + k, at, 'none', {'o': occKey(at)}));
          k++;
        }
      }
    }

    // Snooze: the latest snoozed occurrence still waiting.
    LogEntry? snz;
    for (final l in logs) {
      if (l.status != OccStatus.snoozed || l.snoozeUntil == null) continue;
      if (l.snoozeUntil! <= now.millisecondsSinceEpoch) continue;
      if (snz == null || l.snoozeUntil! > snz.snoozeUntil!) snz = l;
    }
    if (snz != null) {
      out.add(spec(kSnoozeSlot, DateTime.fromMillisecondsSinceEpoch(snz.snoozeUntil!), 'none',
          {'o': occKey(snz.occurrence), 's': 1}));
    }
    return out;
  }

  /// Makes the system schedule match the database. Idempotent: ids are
  /// deterministic, scheduling an existing id replaces it, and any pending id
  /// that is no longer wanted is cancelled, so nothing is ever duplicated.
  /// With [only] set, touches just that reminder's id block.
  Future<int> sync(
    List<Reminder> reminders,
    Map<int, List<LogEntry>> logs,
    DateTime now,
    NotifText Function(Reminder) text, {
    int? only,
  }) async {
    var desired = <NotifSpec>[];
    for (final r in reminders) {
      if (only != null && r.id != only) continue;
      desired.addAll(specsFor(r, logs[r.id] ?? const [], now, text(r)));
    }
    if (desired.length > maxTotal) {
      // Android caps alarms per app: keep repeating ones, then the soonest.
      desired.sort((a, b) {
        final ra = a.match == 'none' ? 1 : 0, rb = b.match == 'none' ? 1 : 0;
        return ra != rb ? ra - rb : a.at.compareTo(b.at);
      });
      desired = desired.sublist(0, maxTotal);
    }
    final want = {for (final d in desired) d.id};
    for (final p in await backend.pending()) {
      if (p.id >= kReminderIdEnd) continue;
      if (only != null && p.id ~/ kSlots != only) continue;
      if (!want.contains(p.id)) await backend.cancel(p.id);
    }
    for (final d in desired) {
      await backend.schedule(d);
    }
    return desired.length;
  }

  /// Turns a notification payload back into "which reminder, which time".
  static NotifTarget? parse(String? payload, DateTime now) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final m = jsonDecode(payload) as Map<String, dynamic>;
      final rid = m['r'] as int;
      if (m['o'] is String) return NotifTarget(rid, parseOcc(m['o'] as String));
      final minute = m['m'] as int;
      var at = atMinute(now, minute);
      // A repeating alert opened after midnight belongs to yesterday.
      if (at.isAfter(now.add(const Duration(minutes: 2)))) at = at.subtract(const Duration(days: 1));
      return NotifTarget(rid, at);
    } catch (_) {
      return null;
    }
  }
}
