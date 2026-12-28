// Moving house between Android and the browser: codes, checks, all or nothing.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/backup_code.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/store.dart';
import 'package:lumi/widgets/backup_dialogs.dart';
import 'package:sqflite/sqflite.dart';

import 'support.dart';

void main() {
  late TestEnv env, env2;
  late AppStore a, b;
  late FakeBackend notifyA, notifyB;
  final clock = Clock(DateTime(2026, 12, 22, 9));

  setUp(() async {
    env = await TestEnv.create();
    env2 = await TestEnv.create();
    notifyA = FakeBackend();
    notifyB = FakeBackend();
    a = makeStore(await env.open(kDbVersion), await testPrefs(), notifyA, clock);
    b = makeStore(await env2.open(kDbVersion), await testPrefs(), notifyB, clock);
    await a.load();
    await b.load();
    await a.saveReminder(a.draft(categoryKey: 'water').copyWith(title: '喝水', times: [600, 900], startDate: dateOnly(clock.now)));
    await b.saveReminder(b.draft(categoryKey: 'water').copyWith(title: '舊手機的事', times: [700], startDate: dateOnly(clock.now)));
    await a.syncNotifications();
    await b.syncNotifications();
  });
  tearDown(() async {
    await a.db.close();
    await b.db.close();
    await env.dispose();
    await env2.dispose();
  });

  Future<Map<String, List<Map<String, Object?>>>> everything(Database db) async => {
        for (final t in backupTables) t: await db.query(t),
      };

  Future<void> carry(AppStore from, AppStore to, String text) async {
    await importData(to.db, to.prefs, readBackup(text));
    await to.load();
    await to.syncNotifications();
  }

  test('there and back again: the same data and the same notifications', () async {
    final file = encodeBackup(await exportData(a.db, a.prefs));
    final code = encodeCode(file);
    expect(code, startsWith(kCodeHead));
    expect(code.length, lessThan(file.length ~/ 3));
    // pasted with the line breaks a chat app adds
    final wrapped = code.replaceAllMapped(RegExp('.{60}'), (m) => '${m[0]}\n ');
    await carry(a, b, wrapped);
    expect(await everything(b.db), await everything(a.db));
    expect(notifyB.scheduled.keys.toSet(), notifyA.scheduled.keys.toSet(), reason: 'nothing of the old list still rings, nothing twice');
    expect(notifyB.scheduled, isNotEmpty);
    await carry(b, a, encodeCode(encodeBackup(await exportData(b.db, b.prefs))));
    expect(await everything(a.db), await everything(b.db));
  });

  test('the check does not depend on how a platform writes numbers', () {
    Map<String, Object?> d(num n) => {'db_schema': 9, 'prefs': {}, 'tables': {'t': [{'x': n, 'y': 0.5}]}};
    expect(checksumOf(d(3)), checksumOf(d(3.0)));
    expect(checksumOf(d(3)), isNot(checksumOf(d(4))));
  });

  test('old backups without a check still come in', () async {
    final data = await exportData(a.db, a.prefs)
      ..remove('checksum')
      ..['format_version'] = 1;
    await carry(a, b, jsonEncode(data));
    expect(await everything(b.db), await everything(a.db));
  });

  test('damaged, edited or foreign text is refused and nothing changes', () async {
    final file = encodeBackup(await exportData(a.db, a.prefs));
    final code = encodeCode(file);
    final edited = file.replaceFirst('喝水', '喝茶');
    final before = await everything(b.db);
    for (final bad in ['', 'hello', '{"a":1}', code.substring(0, code.length - 40), 'LUMI1.!!!!', edited, encodeCode(edited), file.substring(0, 200)]) {
      try {
        readBackup(bad);
        fail('accepted: ${bad.length > 40 ? bad.substring(0, 40) : bad}');
      } on BackupError catch (e) {
        expect(e.message, isNot(contains('喝')), reason: 'the message never repeats the content');
      }
    }
    expect(await everything(b.db), before);
  });

  test('a failure half way rolls everything back', () async {
    final data = readBackup(encodeBackup(await exportData(a.db, a.prefs)))..remove('checksum');
    final before = await everything(b.db);
    final rows = [...(data['tables']['reminder_times'] as List).cast<Map<String, dynamic>>()];
    data['tables']['reminder_times'] = [...rows, rows.first]; // the same key twice
    await expectLater(importData(b.db, b.prefs, data), throwsA(anything));
    expect(await everything(b.db), before);
    data['tables']['reminder_times'] = null;
    await expectLater(importData(b.db, b.prefs, data), throwsA(isA<BackupError>()));
    expect(await everything(b.db), before);
  });

  test('the summary counts what would arrive', () async {
    final s = BackupSummary.of(await exportData(a.db, a.prefs));
    expect(s.reminders, 1);
    expect(s.createdAt, isNotNull);
    expect(s.counts.map((c) => c.$1), contains('島上建築'));
  });

  testWidgets('dialogs fit a small phone; cancelling answers no', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      if (c.method == 'Clipboard.getData') return {'text': 'LUMI1.abc'};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    Object? answer = 'unset';
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));
    Future<void> open(Widget w) async {
      showDialog<Object>(context: context, builder: (_) => w).then((v) => answer = v);
      await tester.pumpAndSettle();
    }

    await open(const BackupPreviewDialog(theirs: BackupSummary(reminders: 3, nickname: '小米小米小米小米小米'), mine: BackupSummary()));
    await tester.tap(find.byKey(const Key('backup-cancel')));
    await tester.pumpAndSettle();
    expect(answer, false);

    await open(BackupCodeDialog(code: 'LUMI1.${'x' * 20000}'));
    expect(find.textContaining('不要公開分享'), findsOneWidget);
    expect(find.textContaining('截斷'), findsOneWidget);
    await tester.tap(find.byKey(const Key('backup-do-copy')));
    await tester.pumpAndSettle();
    expect(copied, startsWith(kCodeHead));
    await tester.tap(find.text('關閉'));
    await tester.pumpAndSettle();

    await open(const BackupPasteDialog());
    await tester.tap(find.byKey(const Key('backup-from-clipboard')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('backup-check')));
    await tester.pumpAndSettle();
    expect(answer, 'LUMI1.abc');
    expect(tester.takeException(), isNull);
  });
}
