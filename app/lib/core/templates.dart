import 'models.dart';

/// A ready-made letter: it only fills the form, nothing is saved until the
/// user sends it.
class ReminderTemplate {
  final String id, label, title, category, icon;
  final Repeat repeat;
  final int weekdays;

  /// Minutes after midnight.
  final List<int> times;
  const ReminderTemplate(this.id, this.label, this.title, this.category, this.icon, this.times,
      {this.repeat = Repeat.daily, this.weekdays = 0});
}

const reminderTemplates = [
  ReminderTemplate('med', '早晚吃藥', '吃藥', 'med', 'pill', [8 * 60, 20 * 60]),
  ReminderTemplate('water', '喝水 4 時段', '喝一杯水', 'water', 'water', [9 * 60 + 30, 11 * 60 + 30, 14 * 60 + 30, 16 * 60 + 30]),
  // bit 0 is Monday: Monday, Wednesday, Friday
  ReminderTemplate('exercise', '一三五運動', '動一動', 'exercise', 'run', [19 * 60], repeat: Repeat.weekdays, weekdays: 1 | 4 | 16),
  ReminderTemplate('stretch', '睡前伸展', '睡前伸展', 'sleep', 'moon', [22 * 60 + 30]),
];

/// Times of [draft] that another enabled reminder also uses on some shared day,
/// with that reminder's name. Looks a year and a bit ahead, so monthly and
/// long intervals are covered. It only informs; saving is never blocked.
Map<int, List<String>> sameMinute(Reminder draft, List<Reminder> others, DateTime now) {
  final out = <int, List<String>>{};
  if (!draft.enabled) return out;
  final today = dateOnly(now);
  final start = dateOnly(draft.startDate);
  final from = start.isAfter(today) ? start : today;
  for (final o in others) {
    if (!o.active || (draft.id != null && o.id == draft.id)) continue;
    final times = draft.times.where(o.times.contains).toList();
    if (times.isEmpty) continue;
    for (var i = 0; i < 400; i++) {
      final d = DateTime(from.year, from.month, from.day + i);
      if (draft.occursOn(d) && o.occursOn(d)) {
        for (final t in times) {
          out.putIfAbsent(t, () => []).add(o.title);
        }
        break;
      }
    }
  }
  return out;
}
