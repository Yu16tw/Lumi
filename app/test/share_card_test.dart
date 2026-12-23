import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/links.dart';

void main() {
  test('the web page carries a preview card with full addresses', () {
    final html = File('web/index.html').readAsStringSync();
    for (final tag in ['og:title', 'og:description', 'og:image', 'og:url', 'twitter:card', 'twitter:image']) {
      expect(html, contains('"$tag"'), reason: tag);
    }
    expect(html, contains('content="${kWebPlayUrl}og.jpg"'));
    expect(File('web/og.jpg').existsSync(), isTrue);
  });
}
