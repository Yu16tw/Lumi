// The everyday island: only the bar, the book, build and more. Nothing may
// overflow on the small and the common phone, also with large text.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/screens/island.dart';

import 'island_extras_test.dart' show app, k, shows, until;
import 'management_screens.dart';

void main() {
  for (final size in const [Size(360, 760), Size(393, 852)]) {
    for (final text in [1.0, 1.3]) {
      testWidgets('clean island ${size.width.toInt()}x${size.height.toInt()} text x$text', (tester) async {
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final w = World();
        await w.open(tester);
        await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: text));
        await until(tester, () => shows('open-more') && shows('star-basket'), 'the island opens');
        for (final gone in ['minimap', 'minimap-open', 'academy-level', 'harvest-all', 'open-workshop', 'open-orders', 'open-mailbox']) {
          expect(shows(gone), isFalse, reason: gone);
        }
        // everything that is left stays in the top third: the south stays free
        for (final id in ['open-more', 'open-handbook', 'build-toggle', 'star-basket', 'res-shard']) {
          expect(tester.getRect(k(id)).bottom, lessThan(size.height / 3), reason: id);
        }
        await tester.tap(k('open-more'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(shows('academy-level'), isTrue);
        for (final id in ['open-workshop', 'open-orders', 'open-mailbox', 'visit-book', 'open-achievements']) {
          await tester.ensureVisible(k(id));
        }
        await tester.tapAt(const Offset(10, 10));
        await tester.pump(const Duration(milliseconds: 500));
        // build mode hides the basket
        await tester.tap(k('build-toggle'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(shows('star-basket'), isFalse);
        expect(tester.takeException(), isNull);
        await w.close(tester);
      });
    }
  }
}
