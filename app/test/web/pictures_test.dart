// Runs in a real browser:
//   CHROME_EXECUTABLE=<chromium> flutter test --platform chrome test/web
// Pictures at half and quarter size must load there as well. (The web engine can
// not tell the size of a picture before decoding it, and lost them all.)
@TestOn('browser')
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/texture_cache.dart';

/// 16 x 16 WebP, left half red, right half blue.
const _picture = 'UklGRiYAAABXRUJQVlA4TBkAAAAvD8ADAA8Q87//8x8OxILJ/KW7M4jof+QCAA==';

class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(base64Decode(_picture));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final down in [1, 2, 4]) {
    test('a picture at 1/$down of its size', () async {
      final i = await loadAssetImage('any.webp@$down', bundle: _Bundle());
      expect(i, isNotNull);
      expect((i!.width, i.height), (16 ~/ down, 16 ~/ down));
    });
  }
}
