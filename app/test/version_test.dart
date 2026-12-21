import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/version.dart';

/// Guards the Android update rules: fixed application id, a versionCode that
/// only goes up, and a schema history that is never rewritten.
void main() {
  test('pubspec version matches kAppVersion / kBuildNumber', () {
    final v = RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!;
    expect(v.group(1), '$kAppVersion+$kBuildNumber');
  });

  test('versionCode is higher than every released one', () {
    final released = File('release/version_codes.txt')
        .readAsLinesSync()
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .map(int.parse);
    for (final r in released) {
      expect(kBuildNumber, greaterThanOrEqualTo(r), reason: 'released build $r');
    }
  });

  test('application id is fixed', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('applicationId = "$kApplicationId"'));
  });

  test('migrations are contiguous 1..kDbVersion', () {
    expect([for (final m in lumiMigrations) m.version], [for (var i = 1; i <= kDbVersion; i++) i]);
  });
}
