import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/backup_code.dart';
import 'package:lumi/core/backup_crypto.dart';
import 'package:lumi/widgets/backup_dialogs.dart';

Matcher refused = throwsA(isA<BackupError>());

void main() {
  final plain = jsonEncode({
    'format': 'lumi-backup',
    'format_version': 2,
    'db_schema': 10,
    'prefs': {'nickname': '小米'},
    'tables': {'categories': [], 'reminders': [{'title': '吃藥 維他命D'}]},
    'checksum': checksumOf({
      'db_schema': 10,
      'prefs': {'nickname': '小米'},
      'tables': {'categories': [], 'reminders': [{'title': '吃藥 維他命D'}]},
    }),
  });

  test('PBKDF2-HMAC-SHA256 matches the published vector', () async {
    final k = await pbkdf2('password', utf8.encode('salt'), 4096);
    expect(k.map((b) => b.toRadixString(16).padLeft(2, '0')).join(), 'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a');
  });

  test('round trip hides the text; wrong password and tampering are refused', () async {
    final locked = await encryptBackup(plain, '星星月亮123', iterations: 1000);
    expect(isEncryptedBackup(locked), isTrue);
    expect(isEncryptedBackup(plain), isFalse);
    expect(locked, isNot(contains('維他命')));
    expect(await decryptBackup(locked, '星星月亮123'), plain);
    expect(readBackup(await decryptBackup(locked, '星星月亮123'))['tables'], isNotNull);
    await expectLater(decryptBackup(locked, '星星月亮124'), refused);
    await expectLater(decryptBackup(locked, ''), refused);

    final m = jsonDecode(locked) as Map<String, dynamic>;
    for (final part in ['salt', 'nonce', 'mac', 'data']) {
      final bytes = base64.decode(m[part] as String);
      bytes[0] ^= 1;
      await expectLater(decryptBackup(jsonEncode({...m, part: base64.encode(bytes)}), '星星月亮123'), refused, reason: part);
    }
    await expectLater(decryptBackup(jsonEncode({...m, 'iterations': 999}), '星星月亮123'), refused);
    await expectLater(decryptBackup(locked.substring(0, locked.length - 9), '星星月亮123'), refused);
    // two exports of the same data look nothing alike
    expect(await encryptBackup(plain, '星星月亮123', iterations: 1000), isNot(locked));
    // never opened by the plain reader
    expect(() => readBackup(locked), refused);
  });

  Future<void> pumpHost(WidgetTester tester, Widget dialog, void Function(String?) got) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => got(await showDialog<String>(context: context, builder: (_) => dialog)),
          child: const Text('開'),
        ),
      ),
    ));
    await tester.tap(find.text('開'));
    await tester.pumpAndSettle();
  }

  testWidgets('export: reminder shown, password optional and confirmed', (tester) async {
    String? got = 'none';
    await pumpHost(tester, const BackupExportDialog(), (v) => got = v);
    expect(find.byKey(const Key('backup-privacy')), findsOneWidget);
    await tester.tap(find.byKey(const Key('backup-lock')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('backup-pw')), '123456');
    await tester.enterText(find.byKey(const Key('backup-pw2')), '123457');
    await tester.tap(find.byKey(const Key('backup-do-export')));
    await tester.pumpAndSettle();
    expect(find.textContaining('不一樣'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('backup-pw2')), '123456');
    await tester.tap(find.byKey(const Key('backup-do-export')));
    await tester.pumpAndSettle();
    expect(got, '123456');
    expect(tester.takeException(), isNull);
  });

  testWidgets('unlock: a wrong password stays on the dialog, the right one opens', (tester) async {
    late String locked;
    await tester.runAsync(() async => locked = await encryptBackup(plain, 'abcdef', iterations: 1000));
    String? got;
    await pumpHost(tester, BackupUnlockDialog(text: locked), (v) => got = v);
    await tester.enterText(find.byKey(const Key('backup-unlock-pw')), 'wrong!');
    await tester.tap(find.byKey(const Key('backup-unlock')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('backup-unlock-error')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('backup-unlock-pw')), 'abcdef');
    await tester.tap(find.byKey(const Key('backup-unlock')));
    await tester.pumpAndSettle();
    expect(got, plain);
    expect(tester.takeException(), isNull);
  });
}
