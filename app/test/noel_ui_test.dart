// 雪絨聖誕 on the island screen: with the look on, a friend's panel offers the
// gift exchange; with it off there is no trace of it.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/look.dart';
import 'package:lumi/core/noel.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/theatre.dart' show kDuetChance;
import 'package:lumi/island/island_game.dart';
import 'package:lumi/screens/island.dart';
import 'package:sqflite/sqflite.dart';

import 'island_extras_test.dart' show app, gameOf, k, phone, shows, until;
import 'management_screens.dart' show World, catalogJson, openFromMore;
import 'roaming_test.dart' show gameWith;

/// Some point of the screen where [a] is what a finger touches.
Offset touchPoint(IslandGame g, CreatureActor a, Size screen) {
  for (var y = 160.0; y < screen.height - 160; y += 6) {
    for (var x = 10.0; x < screen.width - 10; x += 6) {
      final at = Offset(x, y);
      // a bubble over a building comes before the friend under it
      if (g.creatureAt(at) == a && g.readyAt(at) == null) return at;
    }
  }
  throw StateError('${a.id} is not in view');
}

void main() {
  test('scenes: both speak in turn whoever comes first, other pairs keep their own talk', () {
    final rng = Random(3);
    for (final s in noelScenes) {
      final [a, b] = s.cast.toList();
      for (final (x, y) in [(a, b), (b, a)]) {
        var heard = 0;
        for (var i = 0; i < 200; i++) {
          final lines = noelSkit(x, y, rng);
          if (lines.isEmpty) continue;
          heard++;
          expect([for (final l in lines) (l.who == 0 ? x : y, l.line)], [for (final l in s.lines) (l.who, l.text)]);
        }
        expect(heard / 200, closeTo(kDuetChance, 0.12));
      }
    }
    expect(noelSkit('nimo', 'vera', rng), isEmpty);
  });

  test('the game plays a Christmas scene only under snow', () {
    final all = {for (final s in noelScenes) for (final l in s.lines) l.text};
    for (final look in IslandLook.values) {
      var noel = 0;
      for (var i = 0; i < 12; i++) {
        final g = gameWith()..look = look;
        final a = g.actor('doris')!, b = g.actor('lumia')!;
        a
          ..x = 24.5
          ..y = 24.5;
        b
          ..x = 25.5
          ..y = 24.5;
        // the game's dice are seeded: another number of throws each time
        for (var t = 0; t < i; t++) {
          g.pet(a);
          a.mode = CreatureMode.idle;
        }
        if (g.startSkit(a, b) && all.contains(a.bubble)) noel++;
      }
      expect(noel, look == IslandLook.none ? 0 : greaterThan(0), reason: look.key);
    }
  });

  testWidgets('switch on, touch a friend, give something, find the ornament in the cupboard', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.runAsync(() => Services.store.db
        .insert('goods', {'recipe_id': noelCocoaRecipe, 'amount': 20}, conflictAlgorithm: ConflictAlgorithm.replace));
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: 1.3, calm: true));
    await until(tester, () => shows('open-more'), 'the island opens');
    final game = gameOf(tester);

    Future<void> touchFriend() async {
      final a = game.actors.first..path = [];
      await tester.runAsync(() => Services.store.db.delete('friend_drops'));
      game.cam = game.feetOf(a);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(touchPoint(game, a, tester.view.physicalSize / 3));
      await until(tester, () => shows('act-pet'), 'the friend panel');
    }

    await touchFriend();
    expect(shows('act-gift'), isFalse, reason: 'no snow, no exchange');
    await tester.tap(find.byTooltip('關閉'));
    await tester.pump(const Duration(milliseconds: 300));

    await openFromMore(tester, 'toggle-look');
    await until(tester, () => game.snowy, 'it snows');
    await touchFriend();
    await tester.ensureVisible(k('act-gift'));
    await tester.tap(k('act-gift'));
    await until(tester, () => shows('gift-$noelCocoaRecipe'), 'the choice of gifts');
    await tester.tap(k('gift-$noelCocoaRecipe'));
    await until(tester, () => game.decor.any((d) => d.id == noelOrnaments.first.id), 'the ornament has arrived');
    expect(find.textContaining(noelOrnaments.first.name), findsOneWidget);
    await openFromMore(tester, 'decor-shelf');
    await until(tester, () => shows('shelf-${noelOrnaments.first.id}'), 'in the cupboard');
    await w.close(tester);
  });
}
