// The example neighbourhoods: previewing changes nothing, building is all or
// nothing and can be taken back, and each frame is handed out once.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/blueprints.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/demo_layouts.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/widgets/demo_section.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

void main() {
  late TestEnv env;
  late Database db;
  late IslandRepo island;
  late DemoRepo demos;
  late BlueprintRepo plans;
  const zone = 'zone_1_1';
  final snow = demoLayouts.firstWhere((d) => d.id == 'snow_corner');

  setUp(() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    await openAround24(db);
    final clock = Clock(DateTime(2026, 12, 22, 10));
    island = IslandRepo(db, catalog, clock: clock.call);
    await island.load();
    plans = BlueprintRepo(EconomyRepo(db, catalog, clock: clock.call));
    demos = DemoRepo(plans);
  });
  tearDown(() async {
    await db.close();
    await env.dispose();
  });

  Future<void> own(String id, int n) =>
      db.execute('INSERT OR REPLACE INTO island_inventory(building_def_id, owned_count, unlocked_at) VALUES(?, ?, 0)', [id, n]);
  Future<void> ownFor(DemoLayout d) async {
    for (final e in d.wanted.entries) {
      await own(e.key, e.value);
    }
    if (d.style.price > 0) await db.execute('INSERT OR IGNORE INTO island_styles(style_id, unlocked_at) VALUES(?, 0)', [d.style.id]);
  }

  Future<String> everything() async => [
        for (final t in ['island_placements', 'island_terrain', 'island_paths', 'island_inventory', 'island_blueprints', 'stored_levels', 'progress'])
          '$t ${await db.query(t)}',
      ].join('\n');

  test('every demo is well formed: real buildings, inside the square, nothing on top of anything', () {
    for (final d in demoLayouts) {
      final taken = <(int, int)>{};
      for (final (id, x, y) in d.items) {
        final def = catalog[id];
        expect(def, isNotNull, reason: '${d.id} $id');
        for (var dy = 0; dy < def!.h; dy++) {
          for (var dx = 0; dx < def.w; dx++) {
            expect(x + dx, lessThan(kDemoSide));
            expect(y + dy, lessThan(kDemoSide));
            expect(taken.add((x + dx, y + dy)), isTrue, reason: '${d.id}: $id overlaps');
          }
        }
        expect({for (var dy = 0; dy < def.h; dy++) for (var dx = 0; dx < def.w; dx++) d.raised.contains((x + dx, y + dy))}, hasLength(1), reason: '${d.id}: $id stands level');
      }
      for (final c in d.path) {
        expect(taken.contains(c), isFalse, reason: '${d.id}: path under a building at $c');
      }
      expect(d.items.map((i) => i.$1).where((id) => catalog[id]!.series == d.series.id).length, greaterThanOrEqualTo(3), reason: '${d.id} makes a district');
    }
  });

  test('every demo fits into an empty zone once its pieces are there', () async {
    for (final d in demoLayouts) {
      await ownFor(d);
      final p = await demos.plan(d, zone);
      expect(p.ready, isTrue, reason: d.id);
      expect(p.add.length, d.items.length, reason: d.id);
    }
  });

  test('previewing changes nothing; with something missing, building changes nothing either', () async {
    final before = await everything();
    final p = await demos.plan(snow, zone);
    expect(p.ready, isFalse);
    expect(p.missing, {for (final e in snow.wanted.entries) e.key: e.value});
    expect(p.styleMissing, isTrue);
    expect(p.cost, greaterThan(snow.style.price));
    await expectLater(demos.build(snow, zone), throwsA(isA<IslandError>()));
    await expectLater(demos.build(snow, 'zone_4_4'), throwsA(isA<IslandError>()), reason: 'a locked zone');
    expect(await everything(), before);
  });

  test('building places it, the old layout can be taken back, and the frame comes once', () async {
    await ownFor(snow);
    await own('tulip_bed', 1);
    // one crystal lamp already stands somewhere else: it walks over, it is not doubled
    final lamp = await island.place('crystal_lamp', 12 + 1, 12 + 1);
    final before = {for (final p in (await db.query('island_placements')).map(Placement.fromRow)) '${p.id}@${p.x},${p.y}'};
    final plan = await demos.build(snow, zone);
    expect(plan.move.map((m) => m.$1.id), anyOf(isEmpty, contains(lamp.id)));
    final placed = (await db.query('island_placements')).map(Placement.fromRow).toList();
    expect(placed.where((p) => p.defId == 'crystal_lamp'), hasLength(2));
    expect(placed, hasLength(snow.items.length));
    expect((await island.load()).placements, hasLength(snow.items.length));

    final first = await demos.award();
    expect(first.map((f) => f.key), contains('frame_demo_snow_corner'));
    expect((await demos.award()), isEmpty, reason: 'once only');

    await plans.apply(kUndoSlot);
    expect({for (final p in (await db.query('island_placements')).map(Placement.fromRow)) '${p.id}@${p.x},${p.y}'}, before);
    expect(await db.query('island_paths'), isEmpty);
    expect(await demos.earned(), contains('frame_demo_snow_corner'), reason: 'a frame is never taken back');
  });

  test('a player who finished a series long ago gets its frame, one time', () async {
    for (final d in catalog.defs.where((d) => d.series == 'winter')) {
      await own(d.id, 1);
    }
    final got = await demos.award();
    expect(got.map((f) => f.key), ['frame_series_winter']);
    expect(await demos.award(), isEmpty);
    expect(await db.query('progress', where: 'key LIKE ?', whereArgs: ['frame_%']), hasLength(1));
  });

  testWidgets('cards and preview fit a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final d = demoLayouts.first;
    await tester.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
      home: Scaffold(body: ListView(children: [for (final d in demoLayouts) DemoCard(demo: d, catalog: catalog, owned: const {}, done: false, onPreview: () {})])),
    ));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
      home: DemoPreviewDialog(
          demo: d,
          catalog: catalog,
          zones: const ['zone_2_2'],
          plan: (_) async => DemoPlan(missing: {for (final e in d.wanted.entries) e.key: e.value}, styleMissing: true, cost: 300)),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.widget<FilledButton>(find.byKey(const Key('demo-apply'))).onPressed, isNull);
  });
}
