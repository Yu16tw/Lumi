import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/backup_code.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/scheduler.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/store.dart';

import 'support.dart';

class _Silent extends SilentNotifBackend {
  int cleared = 0;
  @override
  Future<void> cancelAll() async => cleared++;
}

void main() {
  late TestEnv env;
  late AppStore store;
  final clock = Clock(DateTime(2026, 12, 21, 7));
  late _Silent notif;

  setUp(() async {
    env = await TestEnv.create();
    store = makeStore(await env.open(kDbVersion), await testPrefs({'nickname': '原本'}), FakeBackend(), clock);
    await store.load();
    await store.saveReminder(store.draft(categoryKey: 'water').copyWith(title: '原本的提醒', times: [840]));
    Services.store = store;
    Services.notif = notif = _Silent();
    Services.backupDir = '${env.dir.path}/backups';
    Services.undo = FileUndoStore(Services.backupDir);
  });
  tearDown(() async {
    Services.undo = null;
    await store.db.close();
    await env.dispose();
  });

  Future<Map<String, dynamic>> other() async {
    final data = await exportData(store.db, store.prefs);
    final m = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
    (m['tables']['reminders'] as List).single['title'] = '別台裝置的提醒';
    m['prefs'] = {'nickname': '別人'};
    return m..['checksum'] = checksumOf(m);
  }

  Future<String> title() async => (await store.db.query('reminders')).single['title'] as String;

  test('an import can be taken back, and the taking back too', () async {
    await importJson(jsonEncode(await other()));
    expect(await title(), '別台裝置的提醒');
    expect(notif.cleared, 1, reason: 'old alerts on screen are taken away');
    await importJson((await Services.undo!.read())!);
    expect(await title(), '原本的提醒');
    expect(store.prefs.nickname, '原本');
    await importJson((await Services.undo!.read())!);
    expect(await title(), '別台裝置的提醒');
  });

  test('a failed import keeps the data and the earlier copy', () async {
    await importJson(jsonEncode(await other()));
    final kept = await Services.undo!.read();
    final bad = await other();
    final times = bad['tables'] as Map;
    times['reminder_times'] = [...times['reminder_times'] as List, ...times['reminder_times'] as List];
    bad['checksum'] = checksumOf(bad);
    await expectLater(importJson(jsonEncode(bad)), throwsA(anything));
    expect(await title(), '別台裝置的提醒');
    expect(await Services.undo!.read(), kept);
  });

  test('nothing is imported when the copy can not be kept', () async {
    Services.undo = FileUndoStore('/proc/nowhere');
    await expectLater(importJson(jsonEncode(await other())), throwsA(isA<BackupError>()));
    expect(await title(), '原本的提醒');
  });

  test('daily copies are not pushed out by many imports', () async {
    await writeSnapshot(store.db, store.prefs, Services.backupDir, 'auto-2026-12-01');
    for (var i = 0; i < 9; i++) {
      await importJson(jsonEncode(await other()));
    }
    final names = listSnapshots(Services.backupDir).map((f) => f.uri.pathSegments.last).toList();
    expect(names, contains('auto-2026-12-01.json'));
    expect(names.where((n) => n.startsWith('before-import-')).length, 3);
  });

  test('unreadable island data and unknown sounds', () async {
    final bad = await other();
    (bad['tables']['island_state'] as List).single['unlocked_zones_json'] = '{oops';
    bad['checksum'] = checksumOf(bad);
    await expectLater(importJson(jsonEncode(bad)), throwsA(isA<BackupError>()));
    expect(await title(), '原本的提醒');

    final odd = await other();
    (odd['tables']['reminders'] as List).single['sound'] = 'trumpet';
    odd['prefs'] = {'onboarded': 'yes', 'particles': 'many', 'nickname': '新'};
    odd['checksum'] = checksumOf(odd);
    await importJson(jsonEncode(odd));
    expect((await store.db.query('reminders')).single['sound'], 'chime');
    expect(store.prefs.onboarded, isFalse);
    expect(store.prefs.particles, 100);
    expect(store.prefs.nickname, '新');
  });

  test('a code without its check, from a newer format, or too large when unpacked', () async {
    final data = await other();
    expect(() => readBackup(jsonEncode({...data}..remove('checksum'))), throwsA(isA<BackupError>()));
    expect(() => readBackup(jsonEncode({...data, 'format_version': 3})), throwsA(isA<BackupError>()));
    final bomb = encodeCode(jsonEncode({'format': 'lumi-backup', 'x': 'a' * (kMaxUnpackedBytes + 10)}));
    expect(bomb.length, lessThan(kMaxBackupChars));
    expect(() => readBackup(bomb), throwsA(isA<BackupError>()));
  });

  test('alerts of the old data can not be answered after an import', () async {
    final r = store.reminders.single;
    final payload = '{"r":${r.id},"u":"another-device","m":840}';
    expect(await handleTap((target: ReminderScheduler.parse(payload, DateTime(2026, 12, 21, 14))!, action: 'done')), isNull);
    expect(await store.db.query('reminder_logs'), isEmpty);
  });
}
