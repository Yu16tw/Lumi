import 'dart:convert';

import 'models.dart';
import 'prefs.dart';

/// 委託的附加資料：旗標與子任務勾選。
///
/// 存在 SharedPreferences（資料庫不動），一律用提醒的 `uid`：匯入備份或換手機後，
/// 數字 id 會指到別的提醒。格式讀不懂就當作沒有，頁面不可因此打不開。
class ReminderExtras {
  ReminderExtras(this.prefs);
  final Prefs prefs;

  static const stepMark = '☐ ';

  /// 子任務勾選保留的天數。
  static const keepDays = 60;

  static Map<String, dynamic> _map(String? raw) {
    if (raw == null) return {};
    try {
      final v = jsonDecode(raw);
      return v is Map<String, dynamic> ? v : {};
    } catch (_) {
      return {};
    }
  }

  // ---------------------------------------------------------------- 旗標

  Set<String> get flagged => {
        for (final e in _map(prefs.reminderExtras).entries)
          if (e.value case {'flag': true}) e.key,
      };

  bool isFlagged(String uid) => flagged.contains(uid);

  Future<void> setFlag(String uid, bool on) {
    final m = _map(prefs.reminderExtras);
    final old = m[uid];
    final entry = <String, dynamic>{if (old is Map<String, dynamic>) ...old};
    on ? entry['flag'] = true : entry.remove('flag');
    entry.isEmpty ? m.remove(uid) : m[uid] = entry;
    return prefs.setReminderExtras(jsonEncode(m));
  }

  // ---------------------------------------------------------------- 子任務

  /// `reminders.notes` 裡以 `☐ ` 開頭的行是子任務，其他行仍是備註。
  static ({List<String> steps, String rest}) splitNotes(String notes) {
    final steps = <String>[], rest = <String>[];
    for (final line in notes.split('\n')) {
      final step = line.startsWith(stepMark) ? line.substring(stepMark.length).trim() : '';
      step.isEmpty ? rest.add(line) : steps.add(step);
    }
    return (steps: steps, rest: rest.join('\n'));
  }

  /// [splitNotes] 的反向：步驟在前，備註一字不動接在後面。
  static String joinNotes(List<String> steps, String rest) => [
        for (final s in steps)
          if (s.trim().isNotEmpty) '$stepMark${s.trim()}',
        if (rest.isNotEmpty) rest,
      ].join('\n');

  /// 勾選用的鍵；同名的步驟以第幾個區分（`買蛋`、`買蛋#2`）。
  static List<String> stepKeys(List<String> steps) {
    final seen = <String, int>{};
    return [
      for (final s in steps)
        switch (seen[s] = (seen[s] ?? 0) + 1) {
          1 => s,
          final n => '$s#$n',
        },
    ];
  }

  static String _occ(String uid, DateTime occurrence) => '$uid|${occKey(occurrence)}';

  Set<String> doneSteps(String uid, DateTime occurrence) {
    final v = _map(prefs.reminderStepsDone)[_occ(uid, occurrence)];
    return v is List ? v.whereType<String>().toSet() : {};
  }

  Future<void> setStep(String uid, DateTime occurrence, String key, bool done) {
    final m = _map(prefs.reminderStepsDone);
    final set = doneSteps(uid, occurrence);
    done ? set.add(key) : set.remove(key);
    final k = _occ(uid, occurrence);
    set.isEmpty ? m.remove(k) : m[k] = set.toList();
    return prefs.setReminderStepsDone(jsonEncode(m));
  }

  /// 清掉 [keepDays] 天前那幾次的勾選（以及讀不懂的鍵）。
  Future<void> prune(DateTime now) async {
    final m = _map(prefs.reminderStepsDone);
    final from = occKey(DateTime(now.year, now.month, now.day - keepDays));
    final before = m.length;
    m.removeWhere((k, _) {
      final at = k.substring(k.lastIndexOf('|') + 1);
      return at.length != from.length || at.compareTo(from) < 0;
    });
    if (m.length != before) await prefs.setReminderStepsDone(jsonEncode(m));
  }
}
