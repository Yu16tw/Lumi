// Zero-guilt wording for everything of Cozy v2. Later work orders add their
// screens and word lists to [files]; a file that is not there yet is skipped.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cozy/items.dart';
import 'package:lumi/core/cozy/thanks.dart';
import 'package:lumi/core/economy/rules.dart';

const banned = [
  '限定', '倒數', '最後機會', '錯過', '僅剩', '剩下', '絕版', '趕快', '快點', '連續', //
  '簽到', '體力', '逾期', '過期', '失敗', '稀有', '機率', '廣告', '抽獎', '未完成',
];

const files = [
  'lib/screens/market.dart',
  'lib/screens/friend_room.dart',
  'lib/screens/star_fishing.dart',
  'lib/screens/wardrobe.dart',
  'lib/screens/friend_wall.dart',
  'lib/widgets/cover_card.dart',
  'lib/widgets/wish_sheet.dart',
  'lib/widgets/thanks_card.dart',
  'assets/data/wishes_v1.json',
  'assets/data/bottles_v1.json',
];

void main() {
  test('no pressing words in Cozy v2 text', () {
    final all = [
      ...Directory('lib/core/cozy').listSync(recursive: true).whereType<File>(),
      for (final f in files) File(f),
    ];
    for (final f in all.where((f) => f.existsSync())) {
      // comments are not shown to anyone
      final text = f.readAsStringSync().replaceAll(RegExp(r'//.*'), '');
      for (final word in banned) {
        expect(text, isNot(contains(word)), reason: '${f.path}: $word');
      }
    }
  });

  test('42 market items: fixed counts, unique ids, fair goods price', () {
    expect(cozyItems, hasLength(42));
    expect({for (final i in cozyItems) i.id}, hasLength(42));
    int count(CozyKind k) => cozyItems.where((i) => i.kind == k).length;
    expect([for (final k in CozyKind.values) count(k)], [12, 4, 14, 12]);
    expect(cozyItems.fold(0, (sum, i) => sum + i.starlight), 16040);
    for (final i in cozyItems) {
      final r = recipes.singleWhere((r) => r.id == i.recipeId);
      expect(r.level, 1, reason: '${i.id}: every player can make it');
      expect(r.price * i.goodsCount / i.starlight, inInclusiveRange(0.7, 0.9), reason: i.id);
      expect(cozyItem(i.id), same(i));
    }
  });

  test('40 postcards in the frozen order', () {
    expect(thanksCards, hasLength(40));
    final friends = [for (var i = 0; i < 10; i++) thanksCards[i * 3].from];
    expect(friends.toSet(), {for (final f in friendSpecs.keys) f});
    for (var i = 0; i < kShopThanksStart; i++) {
      expect(thanksCards[i].from, friends[i ~/ 3], reason: '$i');
      expect(thanksCards[i].wish, isNotNull);
    }
    for (var i = 0; i < 10; i++) {
      expect(thanksCards[kShopThanksStart + i].from, friends[i]);
      expect(thanksCards[kShopThanksStart + i].wish, isNull);
    }
    expect({for (final c in thanksCards) c.text}, hasLength(40));
    expect(thanksAt(40), isNull);
    expect(thanksAt(null), isNull);
  });
}
