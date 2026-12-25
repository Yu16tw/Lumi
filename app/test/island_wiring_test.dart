// The island screen with bubbles, shopkeepers and the wall of friends wired in.

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/economy/keepers.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/screens/friend_wall.dart';
import 'package:lumi/screens/island.dart';

import 'island_extras_test.dart' show app, gameOf, k, phone, shows, until;
import 'management_screens.dart';

void main() {
  testWidgets('a tap on the bubble harvests without opening the drawer', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson)));
    await until(tester, () => shows('open-more') && gameOf(tester).harvests.containsKey(w.house), 'something is ready');
    final game = gameOf(tester)..showBuilding(w.house);
    for (var i = 0; i < 80; i++) {
      game.update(0.05);
    }
    await tester.pump(const Duration(milliseconds: 100));
    final before = (await tester.runAsync(w.eco.load))!.stock;
    final at = game.readyBubbles.firstWhere((b) => b.id == w.house).at;
    expect(game.readyAt(at), w.house);

    await tester.tapAt(at);
    await until(tester, () => !game.harvests.containsKey(w.house), 'harvested in one tap');
    expect(shows('building-drawer'), isFalse);
    final after = (await tester.runAsync(w.eco.load))!.stock;
    expect(Res.values.any((r) => after[r] > before[r]), isTrue);
    expect(game.readyAt(at), isNull);
    await w.close(tester);
  });

  testWidgets('keepers reach the island, and go when their building is put away', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.runAsync(() => assignKeeper(w.eco, 'puffy', w.house));
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson)));
    await until(tester, () => shows('open-more') && gameOf(tester).keepers.isNotEmpty, 'the keeper is known');
    final game = gameOf(tester);
    expect(game.keepers, {'puffy': w.house});

    // build mode offers moving and storing without unfolding
    await tester.tap(k('build-toggle'));
    await tester.pump(const Duration(milliseconds: 400));
    (tester.state(find.byType(IslandScreen)) as dynamic).openBuilding(w.house);
    await until(tester, () => shows('store-placement'), 'move and store are in sight');
    expect(shows('move-placement'), isTrue);
    await tester.ensureVisible(k('store-placement'));
    await tester.tap(k('store-placement'));
    await until(tester, () => game.keepers.isEmpty, 'its keeper goes strolling');
    await w.close(tester);
  });

  testWidgets('更多 → 夥伴 opens the wall of friends, and back', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson)));
    await until(tester, () => shows('open-more'), 'the island opens');
    await openFromMore(tester, 'open-friends');
    await until(tester, () => shows('friend-list'), 'ten friends');
    expect(find.byType(FriendWall), findsOneWidget);
    await tester.binding.handlePopRoute();
    await until(tester, () => find.byType(FriendWall).evaluate().isEmpty, 'back on the island');
    expect(tester.takeException(), isNull);
    await w.close(tester);
  });
}
