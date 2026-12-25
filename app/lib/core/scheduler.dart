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

  NotifSpec withBody(String body) => NotifSpec(
      id: id,
      at: at,
      match: match,
      title: title,
      body: body,
      channel: channel,
      largeIcon: largeIcon,
      payload: payload,
      actions: actions);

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

  /// Takes away everything, also what is already showing. After an import the
  /// old alerts would point at other reminders.
  Future<void> cancelAll();
}

/// Where a notification tap / action points to.
class NotifTarget {
  final int reminderId;
  final DateTime occurrence;

  /// The reminder's own identity; numbers repeat from device to device.
  /// Null for alerts made before 1.4.0.
  final String? uid;
  const NotifTarget(this.reminderId, this.occurrence, {this.uid});
}

/// Notification ids are `reminderId * 1000 + slot`, so ids never collide
/// between reminders and every reminder owns a fixed id block:
///   0..23    daily / monthly repeating alarms (time index)
///   0..167   weekly repeating alarms (time index x7 + weekday)
///   30..197  a daily reminder split into weekdays while one day is left out
///   200..994 one-shot alarms inside the scheduling horizon
///   995..999 snoozed alerts, the soonest on 999
const kSlots = 1000;
const kOneShotBase = 200;
const kSplitBase = 30;
const kSnoozeSlot = 999;
const kMaxSnoozes = 5;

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

  /// When the system will really ring a repeating alarm that is set now. The
  /// plugin ignores the date it is given and takes the next time from now that
  /// matches: the time of day ('time'), also the weekday ('dow') or the day of
  /// the month ('dom') of [at].
  static DateTime systemFirst(String match, DateTime at, DateTime now) {
    for (var i = 0;; i++) {
      final c = DateTime(now.year, now.month, now.day + i, at.hour, at.minute);
      if (c.isBefore(now)) continue;
      if (match == 'dow' && c.weekday != at.weekday) continue;
      if (match == 'dom' && c.day != at.day) continue;
      return c;
    }
  }

  /// One-shot alarms that stand in for a repeating one while its next time has
  /// to be left out: this many weeks / months ahead.
  static const kStandInWeeks = 8, kStandInMonths = 6;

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
          payload: jsonEncode({'r': r.id, 'u': r.uid, ...extra}),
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

      // A repeating alarm can only be used when the system would start it on
      // the very time wanted. If that time is already answered (done early) or
      // the start date is still ahead, the system would ring anyway, so that
      // part is laid out as single alarms until the next sync after it passed.
      final standIns = <DateTime>{};
      bool repeating(int slot, int minute, String match, bool Function(DateTime) dayOk) {
        final at = first(minute, dayOk);
        if (at == null) return true;
        if (systemFirst(match, at, now) != at) return false;
        out.add(spec(slot, at, match, {'m': minute}));
        return true;
      }

      void standIn(int minute, int count, DateTime Function(DateTime, int) step, bool Function(DateTime) dayOk) {
        final from = first(minute, dayOk);
        if (from == null) return;
        for (var i = 0; i < count; i++) {
          final at = atMinute(step(from, i), minute);
          if (r.occursOn(at) && !answered.contains(occKey(at))) standIns.add(at);
        }
      }

      DateTime weeks(DateTime d, int i) => DateTime(d.year, d.month, d.day + 7 * i);
      // day 1..28 only, so adding months never spills over
      DateTime months(DateTime d, int i) => DateTime(d.year, d.month + i, d.day);

      for (var ti = 0; ti < r.times.length && ti < 24; ti++) {
        final m = r.times[ti];
        bool any(DateTime _) => true;
        if (r.repeat == Repeat.daily) {
          if (repeating(ti, m, 'time', any)) continue;
          // the other six weekdays can still repeat by themselves
          for (var w = 1; w <= 7; w++) {
            bool on(DateTime d) => d.weekday == w;
            if (!repeating(kSplitBase + ti * 7 + (w - 1), m, 'dow', on)) standIn(m, kStandInWeeks, weeks, on);
          }
        } else if (r.repeat == Repeat.monthly) {
          if (!repeating(ti, m, 'dom', any)) standIn(m, kStandInMonths, months, any);
        } else {
          final days = r.repeat == Repeat.weekly ? {r.startDate.weekday} : {for (var w = 1; w <= 7; w++) if (r.weekdays & (1 << (w - 1)) != 0) w};
          for (final w in days) {
            bool on(DateTime d) => d.weekday == w;
            if (!repeating(ti * 7 + (w - 1), m, 'dow', on)) standIn(m, kStandInWeeks, weeks, on);
          }
        }
      }
      for (final (k, at) in (standIns.toList()..sort()).take(maxPerReminder).indexed) {
        out.add(spec(kOneShotBase + k, at, 'none', {'o': occKey(at)}));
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

    // Snoozes: every one still waiting, the soonest [kMaxSnoozes].
    final snoozed = [
      for (final l in logs)
        if (l.status == OccStatus.snoozed && l.snoozeUntil != null && l.snoozeUntil! > now.millisecondsSinceEpoch) l,
    ]..sort((a, b) => a.snoozeUntil!.compareTo(b.snoozeUntil!));
    for (final (k, l) in snoozed.take(kMaxSnoozes).indexed) {
      out.add(spec(kSnoozeSlot - k, DateTime.fromMillisecondsSinceEpoch(l.snoozeUntil!), 'none',
          {'o': occKey(l.occurrence), 's': 1}));
    }
    return out;
  }

  /// Makes the system schedule match the database. Idempotent: ids are
  /// deterministic, scheduling an existing id replaces it, and any pending id
  /// that is no longer wanted is cancelled, so nothing is ever duplicated.
  /// With [only] set, touches just that reminder's id block. [body] may give
  /// each alert that is really scheduled its own text; null keeps the one of
  /// [text].
  Future<int> sync(
    List<Reminder> reminders,
    Map<int, List<LogEntry>> logs,
    DateTime now,
    NotifText Function(Reminder) text, {
    int? only,
    String? Function(Reminder, DateTime at)? body,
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
    if (body != null) {
      // soonest first, so lines are handed out in the order they will be read
      desired.sort((a, b) => a.at.compareTo(b.at));
      final owners = {for (final r in reminders) r.id: r};
      desired = [
        for (final d in desired)
          switch (body(owners[d.id ~/ kSlots]!, d.at)) {
            final b? => d.withBody(b),
            null => d,
          }
      ];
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
      final uid = m['u'] as String?;
      if (m['o'] is String) return NotifTarget(rid, parseOcc(m['o'] as String), uid: uid);
      final minute = m['m'] as int;
      var at = atMinute(now, minute);
      // A repeating alert opened after midnight belongs to yesterday.
      if (at.isAfter(now.add(const Duration(minutes: 2)))) at = at.subtract(const Duration(days: 1));
      return NotifTarget(rid, at, uid: uid);
    } catch (_) {
      return null;
    }
  }
}
