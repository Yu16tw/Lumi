import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'backup.dart';

/// A backup as something you can copy and paste, and the checks both ways of
/// carrying it go through. Works the same on Android and in the browser.
const kCodeHead = 'LUMI1.';

/// Larger than any honest backup; stops a wrong paste from filling memory.
const kMaxBackupChars = 8 * 1000 * 1000;

/// A short code must not unpack into something that fills the memory.
const kMaxUnpackedBytes = 24 * 1000 * 1000;

/// The same words for the same data on every platform: keys in order, and
/// whole numbers without ".0" (the browser writes them that way).
String _canonical(Object? v) => switch (v) {
      final Map m => '{${(m.keys.cast<String>().toList()..sort()).map((k) => '${jsonEncode(k)}:${_canonical(m[k])}').join(',')}}',
      final List l => '[${l.map(_canonical).join(',')}]',
      final num n => n.isFinite && n == n.truncateToDouble() ? n.toStringAsFixed(0) : '$n',
      _ => jsonEncode(v),
    };

String checksumOf(Map<dynamic, dynamic> data) =>
    'sha256:${sha256.convert(utf8.encode(_canonical({'db_schema': data['db_schema'], 'prefs': data['prefs'], 'tables': data['tables']})))}';

/// The short form of [json]: compressed, in letters that survive a chat app.
String encodeCode(String json) {
  final data = jsonEncode(jsonDecode(json));
  return '$kCodeHead${base64Url.encode(GZipEncoder().encodeBytes(utf8.encode(data)))}';
}

/// Reads a backup file's text or a pasted code. Nothing is stored; anything
/// doubtful is refused with words that never repeat the content.
Map<String, dynamic> readBackup(String text) {
  var t = text.trim();
  if (t.startsWith('\uFEFF')) t = t.substring(1);
  if (t.length > kMaxBackupChars) throw BackupError('這段內容太大了，不像是 LUMI 的備份');
  Object? data;
  try {
    if (!t.startsWith('{')) {
      final code = t.replaceAll(RegExp(r'\s'), '');
      if (code.startsWith('LUMIHEART1.')) throw BackupError('這是愛心回饋碼，不是備份。請到空島的「更多」→「來訪紀念簿」貼上');
      if (code.startsWith('LUMITOUR1.')) throw BackupError('這是朋友的空島分享碼，不是備份。請到空島的「更多」→「拜訪朋友的島」貼上');
      if (!code.startsWith(kCodeHead)) throw BackupError('這不是 LUMI 的備份碼或備份檔');
      final packed = base64Url.decode(base64Url.normalize(code.substring(kCodeHead.length)));
      t = utf8.decode(const GZipDecoder().decodeBytes(packed, verify: true, maxOutputSize: kMaxUnpackedBytes));
    }
    data = jsonDecode(t);
  } on BackupError {
    rethrow;
  } catch (_) {
    throw BackupError('備份內容不完整或損壞了，請重新複製整段（或改用備份檔）');
  }
  if (data is! Map<String, dynamic> || data['format'] != 'lumi-backup' || data['tables'] is! Map) throw BackupError('這不是 LUMI 的備份檔');
  final version = data['format_version'] is num ? (data['format_version'] as num).toInt() : 1;
  if (version > 2) throw BackupError('這份備份來自較新版本的 LUMI，請先更新 App 再匯入');
  final sum = data['checksum'];
  // backups made before 1.4.0 carry none
  if (sum == null && version >= 2) throw BackupError('備份缺少檢查碼，可能不完整，沒有匯入任何東西');
  if (sum != null && sum != checksumOf(data)) throw BackupError('備份內容和產生時不一樣（檢查碼不符），沒有匯入任何東西');
  return data;
}

/// What is inside, in numbers, to compare before anything is replaced.
class BackupSummary {
  final DateTime? createdAt;
  final String appVersion, nickname;
  final int reminders, records, notes, buildings, starlight, friends, letters;
  const BackupSummary({this.createdAt, this.appVersion = '', this.nickname = '', this.reminders = 0, this.records = 0, this.notes = 0, this.buildings = 0, this.starlight = 0, this.friends = 0, this.letters = 0});

  factory BackupSummary.of(Map<String, dynamic> data) {
    final tables = data['tables'] is Map ? data['tables'] as Map : const {};
    List<Map> rows(String t) => tables[t] is List ? (tables[t] as List).whereType<Map>().toList() : const [];
    int value(String table, String key, String column) {
      for (final r in rows(table)) {
        if (r['key'] == key) return (r[column] as num?)?.toInt() ?? 0;
      }
      return 0;
    }

    final prefs = data['prefs'] is Map ? data['prefs'] as Map : const {};
    return BackupSummary(
      createdAt: DateTime.tryParse('${data['exported_at']}'),
      appVersion: '${data['app_version'] ?? ''}',
      nickname: '${prefs['nickname'] ?? ''}',
      reminders: rows('reminders').where((r) => r['deleted_at'] == null).length,
      records: rows('reminder_logs').length,
      notes: rows('notes').length,
      buildings: rows('island_placements').length,
      starlight: value('progress', 'stardust', 'value'),
      friends: rows('creature_bonds').where((r) => ((r['affinity'] as num?) ?? 0) > 0).length,
      letters: rows('letters').length,
    );
  }

  List<(String, int)> get counts => [('提醒', reminders), ('紀錄', records), ('手札', notes), ('島上建築', buildings), ('星光', starlight), ('有好感的夥伴', friends), ('信件與紙條', letters)];
}
