import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/widgets/shop_shelf.dart';
import 'package:shared_preferences/shared_preferences.dart';

BuildingDef def(String id, String name, {String kind = '小屋'}) => BuildingDef(id: id, nameZh: name, category: 'home', categoryZh: kind);

final house = def('house', '奶油雲屋');
final lamp = def('lamp', '月亮燈', kind: '燈飾');
final pond = def('pond', '雲朵池塘', kind: '水景');

Placement put(int id, String building, int at) => Placement(id: id, defId: building, x: id, y: 0, placedAt: at);

Future<void> pump(WidgetTester tester, {List<Placement> placements = const [], List<BuildingDef>? visible, double width = 360, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: ShopShelf(
            visible: visible ?? [house, lamp, pond],
            all: [house, lamp, pond],
            placements: placements,
            card: (d) => SizedBox(key: Key('card-${d.id}'), width: 96, child: Text(d.nameZh)),
          ),
        ),
      ),
    ),
  ));
}

List<String> shown(WidgetTester tester) => [
      for (final d in [house, lamp, pond])
        if (find.byKey(Key('card-${d.id}')).evaluate().isNotEmpty) d.id,
    ];

void main() {
  test('recent buildings come newest first and only once', () {
    expect(recentlyPlaced([put(1, 'house', 10), put(2, 'lamp', 30), put(3, 'house', 20), put(4, 'pond', 30)]), ['pond', 'lamp', 'house']);
  });

  test('search looks at name, kind and theme, every word', () {
    expect(matchesBuilding(lamp, '月亮'), isTrue);
    expect(matchesBuilding(pond, '水景 池'), isTrue);
    expect(matchesBuilding(lamp, '月亮 池'), isFalse);
  });

  test('favourites are saved and travel with a backup', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = Prefs(await SharedPreferences.getInstance());
    expect(prefs.favoriteBuildings, isEmpty);
    await prefs.setFavoriteBuildings({'lamp', 'pond'});
    expect(prefs.favoriteBuildings, {'lamp', 'pond'});
    final copy = prefs.exportAll();
    SharedPreferences.setMockInitialValues({});
    final other = Prefs(await SharedPreferences.getInstance());
    await other.importAll(copy);
    expect(other.favoriteBuildings, {'lamp', 'pond'});
  });

  testWidgets('searching ignores the chips and can be cleared', (tester) async {
    await pump(tester, visible: [house]);
    expect(shown(tester), ['house']);
    await tester.enterText(find.byKey(const Key('shop-search')), '燈');
    await tester.pump();
    expect(shown(tester), ['lamp']);
    await tester.enterText(find.byKey(const Key('shop-search')), '沒有這種');
    await tester.pump();
    expect(find.textContaining('找不到'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shop-search-clear')));
    await tester.pump();
    expect(shown(tester), ['house']);
  });

  testWidgets('a star puts a building among the favourites', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('shop-favorites')));
    await tester.pump();
    expect(find.textContaining('星星'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shop-favorites')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('fav-pond')));
    await tester.tap(find.byKey(const Key('shop-favorites')));
    await tester.pump();
    expect(shown(tester), ['pond']);
  });

  testWidgets('recent shows what stands on the island', (tester) async {
    await pump(tester, placements: [put(1, 'house', 1), put(2, 'lamp', 2)]);
    await tester.tap(find.byKey(const Key('shop-recent')));
    await tester.pump();
    expect(shown(tester), ['house', 'lamp']);
    expect(tester.getTopLeft(find.byKey(const Key('card-lamp'))).dx, lessThan(tester.getTopLeft(find.byKey(const Key('card-house'))).dx));
  });

  testWidgets('fits a small phone with large text', (tester) async {
    await pump(tester, scale: 1.5);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byKey(const Key('shop-search'))).width, greaterThan(90));
  });
}
