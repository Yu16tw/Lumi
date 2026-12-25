/// The handful of times a reminder can be given with one tap. Pure rules, so the
/// quick add bar, the snooze menu and the note line all mean the same thing.
library;

enum QuickTime { inOneHour, tonight, tomorrowMorning, pick }

/// The time [kind] stands for at [now]. Null when it is not on offer: [tonight]
/// after 21:30, and [pick], which the person chooses.
DateTime? resolveQuickTime(QuickTime kind, DateTime now) {
  switch (kind) {
    case QuickTime.inOneHour:
      final t = now.add(const Duration(hours: 1));
      final past = t.second > 0 || t.millisecond > 0 || t.microsecond > 0 ? 1 : 0;
      // up to the next 5 minutes; the constructor carries 60 into the hour
      return DateTime(t.year, t.month, t.day, t.hour, ((t.minute + past) / 5).ceil() * 5);
    case QuickTime.tonight:
      final minute = now.hour * 60 + now.minute;
      if (minute < 19 * 60 + 30) return DateTime(now.year, now.month, now.day, 20);
      if (minute < 21 * 60 + 30) return DateTime(now.year, now.month, now.day, 21, 30);
      return null;
    case QuickTime.tomorrowMorning:
      // before five it is still last night, so the coming morning is today's
      return DateTime(now.year, now.month, now.hour < 5 ? now.day : now.day + 1, 9);
    case QuickTime.pick:
      return null;
  }
}

/// What the chip for [kind] is called at [now].
String quickTimeTitle(QuickTime kind, DateTime now) => switch (kind) {
      QuickTime.inOneHour => '1 小時後',
      QuickTime.tonight => '今天晚上',
      QuickTime.tomorrowMorning => now.hour < 5 ? '今天早上' : '明天早上',
      QuickTime.pick => '選時間',
    };

/// Whole days from the date of [from] to the date of [to].
int _daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// [at] as words next to [now]: '14:00', '明天 00:30', '12/28 14:00'. Today is
/// left out unless [sayToday] asks for it.
String quickTimeWhen(DateTime at, DateTime now, {bool sayToday = false}) {
  String two(int v) => v.toString().padLeft(2, '0');
  final clock = '${two(at.hour)}:${two(at.minute)}';
  final day = switch (_daysBetween(now, at)) {
    0 => sayToday ? '今天' : '',
    1 => '明天',
    _ => at.year == now.year ? '${at.month}/${at.day}' : '${at.year}/${at.month}/${at.day}',
  };
  return day.isEmpty ? clock : '$day $clock';
}

/// The whole text of a chip. It always says the real time.
String quickTimeLabel(QuickTime kind, DateTime now, {DateTime? picked}) {
  if (kind == QuickTime.pick) return picked == null ? quickTimeTitle(kind, now) : quickTimeWhen(picked, now, sayToday: true);
  final at = resolveQuickTime(kind, now);
  final title = quickTimeTitle(kind, now);
  if (at == null) return title;
  // '明天早上' has already said which day
  final said = kind == QuickTime.tomorrowMorning;
  return '$title ${quickTimeWhen(at, said ? at : now)}';
}

/// The chips on offer at [now], in the order they are shown.
List<QuickTime> quickTimesAt(DateTime now) =>
    [for (final k in QuickTime.values) if (k == QuickTime.pick || resolveQuickTime(k, now) != null) k];

/// A chip that has been chosen.
class QuickPick {
  const QuickPick(this.kind, this.at);

  /// What is chosen before anyone touches a chip: an hour from now.
  factory QuickPick.initial(DateTime now) => QuickPick(QuickTime.inOneHour, resolveQuickTime(QuickTime.inOneHour, now)!);

  final QuickTime kind;

  /// The time shown when it was chosen.
  final DateTime at;

  /// The time to save at [now]. Ask again when saving, because a page can stay
  /// open for a while. Null when the chip is no longer on offer.
  DateTime? timeAt(DateTime now) => kind == QuickTime.pick ? at : resolveQuickTime(kind, now);

  @override
  bool operator ==(Object other) => other is QuickPick && other.kind == kind && other.at == at;
  @override
  int get hashCode => Object.hash(kind, at);
}
