import 'dart:math' as math;

/// Data model of the Starry Notice (星光委託所) reminder system.
///
/// Dates are stored as `yyyy-MM-dd`, occurrences as `yyyy-MM-ddTHH:mm`, both
/// in the device's local wall-clock time, so a 08:30 reminder stays 08:30
/// after a time-zone change.

enum Repeat { once, daily, weekly, weekdays, monthly, interval }

const repeatLabels = <Repeat, String>{
  Repeat.once: '單次',
  Repeat.daily: '每天',
  Repeat.weekly: '每週',
  Repeat.weekdays: '指定星期',
  Repeat.monthly: '每月',
  Repeat.interval: '自訂間隔',
};

enum OccStatus { pending, done, snoozed, skipped, unconfirmed }

const statusLabels = <OccStatus, String>{
  OccStatus.pending: '待處理',
  OccStatus.done: '已完成',
  OccStatus.snoozed: '已延後',
  OccStatus.skipped: '已略過',
  OccStatus.unconfirmed: '未確認',
};

const weekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

/// Notification style keys -> label.
const notifyStyles = <String, String>{
  'sound_vibrate': '聲音＋震動',
  'sound': '只有聲音',
  'vibrate': '只有震動',
  'silent': '靜音通知',
};

/// Sound keys -> label. `default` is the phone's own notification sound.
const notifySounds = <String, String>{
  'chime': '星光鈴',
  'bell': '雲朵鐘',
  'default': '手機預設',
};

const snoozeChoices = [5, 10, 15, 30, 60];

// ---------------------------------------------------------------- helpers

String two(int v) => v.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
DateTime parseYmd(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String occKey(DateTime d) => '${ymd(d)}T${two(d.hour)}:${two(d.minute)}';
DateTime parseOcc(String s) {
  final d = parseYmd(s.substring(0, 10));
  return DateTime(d.year, d.month, d.day, int.parse(s.substring(11, 13)), int.parse(s.substring(14, 16)));
}

String hm(int minute) => '${two(minute ~/ 60)}:${two(minute % 60)}';
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime atMinute(DateTime day, int minute) => DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Whole days between two dates, immune to DST shifts.
int dayDiff(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

String newUid() {
  final r = math.Random.secure();
  return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

// ---------------------------------------------------------------- entities

class Category {
  final int id;
  final String key;
  final String name;
  final String icon;
  final int color;
  final bool builtin;
  final int sort;

  const Category({
    required this.id,
    required this.key,
    required this.name,
    required this.icon,
    required this.color,
    this.builtin = false,
    this.sort = 0,
  });

  bool get isMed => key == 'med';

  factory Category.fromRow(Map<String, Object?> r) => Category(
        id: r['id'] as int,
        key: r['key'] as String,
        name: r['name'] as String,
        icon: r['icon'] as String,
        color: r['color'] as int,
        builtin: (r['builtin'] as int) == 1,
        sort: r['sort'] as int,
      );
}

/// Medication details kept in their own table, never folded into free text.
class MedInfo {
  final String name;
  final String dosage;
  final String unit;
  final String instructions;
  final int? stock;

  const MedInfo({required this.name, this.dosage = '', this.unit = '', this.instructions = '', this.stock});

  String get doseText => [dosage, unit].where((s) => s.trim().isNotEmpty).join(' ');

  String get summary =>
      [name, doseText, instructions].where((s) => s.trim().isNotEmpty).join('・');

  Map<String, Object?> toRow(int reminderId) => {
        'reminder_id': reminderId,
        'name': name,
        'dosage': dosage,
        'unit': unit,
        'instructions': instructions,
        'stock': stock,
      };

  factory MedInfo.fromRow(Map<String, Object?> r) => MedInfo(
        name: r['name'] as String,
        dosage: (r['dosage'] as String?) ?? '',
        unit: (r['unit'] as String?) ?? '',
        instructions: (r['instructions'] as String?) ?? '',
        stock: r['stock'] as int?,
      );

  MedInfo copyWith({int? stock}) =>
      MedInfo(name: name, dosage: dosage, unit: unit, instructions: instructions, stock: stock ?? this.stock);
}

class Reminder {
  final int? id;
  final String uid;
  final String title;
  final String description;
  final int categoryId;
  final String icon;
  final Repeat repeat;
  final int intervalDays;

  /// Bit 0 = Monday ... bit 6 = Sunday.
  final int weekdays;
  final int monthDay;
  final DateTime startDate;
  final DateTime? endDate;

  /// Minutes after midnight, sorted, unique.
  final List<int> times;
  final bool enabled;
  final String notes;
  final String notifyStyle;
  final String sound;
  final int snoozeMinutes;
  final String companion;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final MedInfo? med;

  Reminder({
    this.id,
    String? uid,
    required this.title,
    this.description = '',
    required this.categoryId,
    this.icon = 'star',
    this.repeat = Repeat.daily,
    this.intervalDays = 2,
    this.weekdays = 0,
    this.monthDay = 1,
    required this.startDate,
    this.endDate,
    required List<int> times,
    this.enabled = true,
    this.notes = '',
    this.notifyStyle = 'sound_vibrate',
    this.sound = 'chime',
    this.snoozeMinutes = 10,
    this.companion = 'doris',
    this.createdAt = 0,
    this.updatedAt = 0,
    this.deletedAt,
    this.med,
  })  : uid = uid ?? newUid(),
        times = (times.toSet().toList()..sort());

  bool get deleted => deletedAt != null;
  bool get active => enabled && !deleted;

  Reminder copyWith({
    String? title,
    String? description,
    int? categoryId,
    String? icon,
    Repeat? repeat,
    int? intervalDays,
    int? weekdays,
    int? monthDay,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    List<int>? times,
    bool? enabled,
    String? notes,
    String? notifyStyle,
    String? sound,
    int? snoozeMinutes,
    String? companion,
    MedInfo? med,
    bool clearMed = false,
  }) =>
      Reminder(
        id: id,
        uid: uid,
        title: title ?? this.title,
        description: description ?? this.description,
        categoryId: categoryId ?? this.categoryId,
        icon: icon ?? this.icon,
        repeat: repeat ?? this.repeat,
        intervalDays: intervalDays ?? this.intervalDays,
        weekdays: weekdays ?? this.weekdays,
        monthDay: monthDay ?? this.monthDay,
        startDate: startDate ?? this.startDate,
        endDate: clearEndDate ? null : (endDate ?? this.endDate),
        times: times ?? this.times,
        enabled: enabled ?? this.enabled,
        notes: notes ?? this.notes,
        notifyStyle: notifyStyle ?? this.notifyStyle,
        sound: sound ?? this.sound,
        snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
        companion: companion ?? this.companion,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
        med: clearMed ? null : (med ?? this.med),
      );

  Map<String, Object?> toRow() => {
        'id': id,
        'uid': uid,
        'title': title,
        'description': description,
        'category_id': categoryId,
        'icon': icon,
        'repeat': repeat.name,
        'interval_days': intervalDays,
        'weekdays': weekdays,
        'month_day': monthDay,
        'start_date': ymd(startDate),
        'end_date': endDate == null ? null : ymd(endDate!),
        'enabled': enabled ? 1 : 0,
        'notes': notes,
        'notify_style': notifyStyle,
        'sound': sound,
        'snooze_minutes': snoozeMinutes,
        'companion': companion,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };

  factory Reminder.fromRow(Map<String, Object?> r, List<int> times, MedInfo? med) => Reminder(
        id: r['id'] as int,
        uid: r['uid'] as String,
        title: r['title'] as String,
        description: (r['description'] as String?) ?? '',
        categoryId: r['category_id'] as int,
        icon: r['icon'] as String,
        repeat: Repeat.values.firstWhere((e) => e.name == r['repeat'], orElse: () => Repeat.daily),
        intervalDays: r['interval_days'] as int,
        weekdays: r['weekdays'] as int,
        monthDay: r['month_day'] as int,
        startDate: parseYmd(r['start_date'] as String),
        endDate: r['end_date'] == null ? null : parseYmd(r['end_date'] as String),
        times: times,
        enabled: (r['enabled'] as int) == 1,
        notes: (r['notes'] as String?) ?? '',
        notifyStyle: r['notify_style'] as String,
        sound: r['sound'] as String,
        snoozeMinutes: r['snooze_minutes'] as int,
        companion: r['companion'] as String,
        createdAt: r['created_at'] as int,
        updatedAt: r['updated_at'] as int,
        deletedAt: r['deleted_at'] as int?,
        med: med,
      );

  /// Human readable schedule, e.g. "每週一、三、五 19:00".
  String get scheduleText {
    final t = times.map(hm).join('、');
    final rule = switch (repeat) {
      Repeat.once => '${startDate.month}/${startDate.day}',
      Repeat.daily => '每天',
      Repeat.weekly => '每週${weekdayNames[startDate.weekday - 1]}',
      Repeat.weekdays => '每週${[for (var i = 0; i < 7; i++) if (weekdays & (1 << i) != 0) weekdayNames[i]].join('、')}',
      Repeat.monthly => '每月 $monthDay 日',
      Repeat.interval => '每 $intervalDays 天',
    };
    return '$rule $t';
  }

  /// Does this reminder happen on [day]? (ignores enabled / deleted)
  bool occursOn(DateTime day) {
    final d = dateOnly(day);
    if (d.isBefore(dateOnly(startDate))) return false;
    if (endDate != null && d.isAfter(dateOnly(endDate!))) return false;
    switch (repeat) {
      case Repeat.once:
        return sameDay(d, startDate);
      case Repeat.daily:
        return true;
      case Repeat.weekly:
        return d.weekday == startDate.weekday;
      case Repeat.weekdays:
        return weekdays & (1 << (d.weekday - 1)) != 0;
      case Repeat.monthly:
        final last = DateTime(d.year, d.month + 1, 0).day;
        return d.day == math.min(monthDay, last);
      case Repeat.interval:
        return dayDiff(startDate, d) % math.max(1, intervalDays) == 0;
    }
  }

  /// Every occurrence on [day], sorted.
  List<DateTime> occurrencesOn(DateTime day) =>
      occursOn(day) ? [for (final m in times) atMinute(day, m)] : const [];
}

class LogEntry {
  final int id;
  final int reminderId;
  final DateTime occurrence;
  final OccStatus status;
  final int actedAt;
  final int? snoozeUntil;

  const LogEntry({
    required this.id,
    required this.reminderId,
    required this.occurrence,
    required this.status,
    required this.actedAt,
    this.snoozeUntil,
  });

  factory LogEntry.fromRow(Map<String, Object?> r) => LogEntry(
        id: r['id'] as int,
        reminderId: r['reminder_id'] as int,
        occurrence: parseOcc(r['occurrence'] as String),
        status: OccStatus.values.firstWhere((e) => e.name == r['status'], orElse: () => OccStatus.done),
        actedAt: r['acted_at'] as int,
        snoozeUntil: r['snooze_until'] as int?,
      );
}

/// One concrete time a reminder is due, with whatever the user did about it.
class Occurrence {
  final Reminder reminder;
  final DateTime at;
  final LogEntry? log;
  const Occurrence(this.reminder, this.at, this.log);

  /// Today's unanswered items stay "pending"; only past days become
  /// "unconfirmed". Nothing is ever assumed done.
  OccStatus status(DateTime now) {
    if (log != null) return log!.status;
    if (at.isAfter(now) || sameDay(at, now)) return OccStatus.pending;
    return OccStatus.unconfirmed;
  }
}
