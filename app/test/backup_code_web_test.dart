// A code made by the Android side must read the same in the browser.
// Also run with: flutter test --platform chrome test/backup_code_web_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup_code.dart';

const _madeOnAndroid = 'LUMI1.H4sIAAAAAAAAAy3MQUrDQBiG4avItx7LJJlMJ_9VrJSZPzMmNElLkgE15AaCK4UupFeo6NLrVF16BLH47p93Qtj2rR1BaGJbXzrLm7iDQOnWA1e-taBCYNf7MIAmdDVvOtt6EE7Hx6_Xt5_Dwx4CNpb1du1uWtDYRz8LjNY1_mxG0NWEW1C2kAJ3ILlIBO5ByVJrJf8T6EBdbBqB4e_-_PJ5fL9Y4fTx9L0_rID5ehbgyvNmiC0IQ2XTXJNLOJXB5JlTwZdGlrmSCVtZMIfAS61NViiWvtDeF56NzDQblXJmVOpKbTD_AlN68XwEAQAA';

void main() {
  test('a code from the phone opens here, check and all', () {
    final d = readBackup(_madeOnAndroid);
    expect((d['prefs'] as Map)['nickname'], '小米🌙');
    expect(((d['tables'] as Map)['t'] as List).single['z'], 1766400000000);
    expect(readBackup(encodeCode('{"format":"lumi-backup","db_schema":9,"prefs":{},"tables":{}}'))['db_schema'], 9);
  });
}
