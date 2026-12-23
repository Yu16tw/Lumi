// The cards and sheets of 1.5.0 on a 360 x 760 dp phone with large letters:
// phone 1.0 and 1.5, both with LUMI's own 130% on top.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/bonds.dart';
import 'package:lumi/core/decor.dart';
import 'package:lumi/core/visits.dart';
import 'package:lumi/core/tour_code.dart';
import 'package:lumi/data.dart';
import 'package:lumi/widgets/bond_ui.dart';
import 'package:lumi/widgets/study.dart';
import 'package:lumi/widgets/visit_dialogs.dart';

void main() {
  final item = DecorItem(DecorSource.values.first, 'keepsake_puffy', 'puffy');
  for (final size in const [1.3, 1.95]) {
    testWidgets('dialogs and sheets fit at text x$size', (tester) async {
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final book = (await tester.runAsync(BondBook.load))!;
      final shows = <String, void Function(BuildContext)>{
        'rewards': (c) => showBondRewards(c, [for (final k in BondKind.values) BondReward(creatures.first.id, k)], book),
        'cupboard': (c) => showDecorShelf(c, items: () => [for (var i = 0; i < 12; i++) item], nameOf: (_) => '很長很長的小擺飾名字喔喔喔', toggle: (_) async {}),
        'ornament': (c) => showDecorSheet(c, item, '很長很長的小擺飾名字喔喔喔'),
        'share': (c) => showDialog<void>(
            context: c,
            builder: (_) => ShareIslandDialog(
                profile: ShareProfile('ab' * 8, '很長很長的島名字喔'),
                codeFor: (_, _) => 'LUMITOUR1.${'x' * 400}',
                rename: (_) async {},
                renewUid: () async => ShareProfile('cd' * 8, '島'))),
        'sent': (c) => showDialog<void>(context: c, builder: (_) => HeartSentDialog(note: HeartNote('ab' * 8, '1'.padLeft(16, '0'), kStickers.first, kTourFriends.first))),
      };
      for (final e in shows.entries) {
        await tester.pumpWidget(MaterialApp(
          key: ValueKey(e.key),
          theme: studyTheme(),
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(size)), child: child!),
          home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => e.value(c), child: const Text('open')))),
        ));
        await tester.tap(find.text('open'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(tester.takeException(), isNull, reason: e.key);
      }
    });
  }
}
