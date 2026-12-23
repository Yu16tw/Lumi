import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/material_index.dart';
import 'package:lumi/widgets/material_filter.dart';
import 'package:lumi/widgets/shop_shelf.dart';

BuildingDef def(String id, String name, String category, {int w = 1, int h = 1}) =>
    BuildingDef(id: id, nameZh: name, category: category, w: w, h: h);

final garden = def('garden', '花圃', 'garden');
final house = def('house', '雲屋', 'cloud_homes', w: 2, h: 2);
final tower = def('tower', '星塔', 'observatory', w: 3, h: 3);
final lamp = def('lamp', '月亮燈', 'lighting');
final all = [garden, house, tower, lamp];

/// The shelf as the wiring puts it together.
class Demo extends StatefulWidget {
  const Demo({super.key, required this.defs, this.placements = const []});
  final List<BuildingDef> defs;
  final List<Placement> placements;
  @override
  State<Demo> createState() => _DemoState();
}

class _DemoState extends State<Demo> {
  Res? material;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
    MaterialFilter(selected: material, counts: MaterialIndex(widget.defs).counts, onPick: (m) => setState(() => material = m)),
    ShopShelf(
      visible: byMaterial(widget.defs, material),
      all: byMaterial(widget.defs, material),
      material: material == null ? null : resNames[material],
      placements: widget.placements,
      card: (d) => SizedBox(key: Key('card-${d.id}'), width: 70, child: Text(d.nameZh)),
    ),
  ]);
}

Future<void> pump(WidgetTester tester, Widget child, {double scale = 1}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(body: Padding(padding: const EdgeInsets.all(12), child: child)),
    ),
  ));
}

List<String> shown(WidgetTester tester) => [
  for (final d in all)
    if (find.byKey(Key('card-${d.id}')).evaluate().isNotEmpty) d.id,
];

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  group('index', () {
    final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
    final index = MaterialIndex(catalog.defs);

    test('agrees with what the economy actually harvests, for all buildings', () {
      expect(catalog.defs, hasLength(kBuildingCount));
      for (final d in catalog.defs) {
        final p = Producer(placementId: 1, def: d, x: 0, y: 0, since: 0);
        expect(materialOf(d), rateOf(p).res, reason: d.id);
        expect(materialOf(d) != null, p.produces, reason: d.id);
      }
    });

    test('each producer is listed once and the numbers add up', () {
      final ids = [for (final m in kBuildingMaterials) ...index.buildings[m]!.map((d) => d.id)];
      expect(ids.toSet(), hasLength(ids.length));
      expect(index.total, ids.length);
      for (final m in kBuildingMaterials) {
        expect(index.count(m), greaterThan(0));
        expect(index.sizes(m).values.fold(0, (a, b) => a + b), index.count(m));
      }
    });

    test('keeps the order, leaves out scenery, and null means everything', () {
      final i = MaterialIndex([lamp, tower, garden]);
      expect(i.counts, {Res.dew: 1, Res.cloud: 0, Res.shard: 1});
      expect(i.sizes(Res.shard), {SizeClass.small: 0, SizeClass.medium: 0, SizeClass.large: 1});
      expect(materialOf(lamp), isNull);
      expect(materialOf(def('x', '新類別', 'unknown')), isNull);
      expect(byMaterial([lamp, garden], null), [lamp, garden]);
    });
  });

  testWidgets('chips show counts, pick, and a second tap takes it off', (tester) async {
    Res? picked;
    await pump(
      tester,
      StatefulBuilder(
        builder: (_, set) => MaterialFilter(selected: picked, counts: MaterialIndex([garden, tower]).counts, onPick: (m) => set(() => picked = m)),
      ),
    );
    expect(find.text('星露 1'), findsOneWidget);
    expect(find.byKey(const Key('material-cloud')), findsNothing);
    await tapKey(tester, 'material-dew');
    expect(picked, Res.dew);
    await tapKey(tester, 'material-dew');
    expect(picked, isNull);
    await tapKey(tester, 'material-shard');
    await tapKey(tester, 'material-all');
    expect(picked, isNull);
  });

  testWidgets('a picked material with nothing left can still be taken off', (tester) async {
    Res? picked = Res.cloud;
    await pump(tester, MaterialFilter(selected: picked, counts: const {}, onPick: (m) => picked = m));
    await tapKey(tester, 'material-cloud');
    expect(picked, isNull);
  });

  testWidgets('works together with search, favourites and recent', (tester) async {
    await pump(tester, Demo(defs: all, placements: [Placement(id: 1, defId: 'house', x: 0, y: 0, placedAt: 1), Placement(id: 2, defId: 'garden', x: 1, y: 0, placedAt: 2)]));
    await tapKey(tester, 'fav-garden');
    await tapKey(tester, 'fav-house');
    await tapKey(tester, 'material-cloud');
    expect(shown(tester), ['house']);

    await tapKey(tester, 'shop-favorites');
    expect(shown(tester), ['house']);
    await tapKey(tester, 'shop-recent');
    expect(shown(tester), ['house']);
    await tapKey(tester, 'shop-recent');

    await tester.enterText(find.byKey(const Key('shop-search')), '花');
    await tester.pump();
    expect(shown(tester), isEmpty);
    expect(find.textContaining('雲絮建築'), findsOneWidget);
    await tapKey(tester, 'material-all');
    expect(shown(tester), ['garden']);
  });

  for (final scale in [1.15, 1.3]) {
    testWidgets('fits a small phone at ${(scale * 100).round()}% text', (tester) async {
      await pump(tester, Demo(defs: all), scale: scale);
      expect(tester.takeException(), isNull);
      // no chip is squeezed: each is at least as tall as its own text
      for (final label in ['全部素材', '星露 1', '雲絮 1', '魔法碎片 1']) {
        final text = tester.getRect(find.text(label));
        expect(text.height, greaterThanOrEqualTo(14 * scale), reason: label);
        final strip = tester.getRect(find.byKey(const Key('material-filter')));
        expect(text.top >= strip.top && text.bottom <= strip.bottom, isTrue, reason: label);
      }
      await tapKey(tester, 'material-shard');
      expect(shown(tester), ['tower']);
    });
  }
}
