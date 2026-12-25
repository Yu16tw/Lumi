// 小店長: what each friend does at its shop, where it stands and how long.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/island/friend_brain.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/keeper_acts.dart';
import 'package:lumi/island/roaming.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
final shop = catalog.defs.firstWhere((d) => d.w == 2 && d.h == 2 && d.category == 'cloud_homes');
const home = Placement(id: 7, defId: '', x: 30, y: 30);
Placement get house => Placement(id: home.id, defId: shop.id, x: home.x, y: home.y);

IslandGame island() {
  final g = IslandGame(
    catalog: catalog,
    snapshot: IslandSnapshot(allZones().toSet(), 'doris', 31, 31, 1, const {}, [house], const {}, 0, ground: IslandGround()),
    onPersistCamera: (_, _, _) {},
    onCreatureMoved: (_, _, _) {},
    onInteract: (_, _) async => false,
    textures: TextureCache<ui.Image>(load: (_) async => null, sizeOf: (_) => 0, release: (_) {}),
    loadGround: (_) async => null,
    loadMeta: (_) async => null,
  )..onGameResize(Vector2(360, 760));
  // no pictures here: everybody may walk, as if the walking frames had arrived
  for (final a in g.actors) {
    a.hasMoveFrames = true;
  }
  return g;
}

void main() {
  test('ten friends, ten acts, gentle words, noah is 諾亞', () {
    expect(keeperActs.keys.toSet(), friendHabits.keys.toSet());
    const banned = [
      '限定', '倒數', '最後機會', '錯過', '僅剩', '剩下', '絕版', '趕快', '快點', '連續', //
      '簽到', '體力', '逾期', '過期', '失敗', '稀有', '機率', '廣告', '抽獎', '未完成',
    ];
    for (final act in keeperActs.values) {
      expect(act.lines, isNotEmpty);
      for (final word in banned) {
        expect([act.label, ...act.lines].join(), isNot(contains(word)));
      }
    }
    expect(File('lib/island/keeper_acts.dart').readAsStringSync(), isNot(contains('諾雅')));
  });

  test('every prop paints, moving and still, without any friend picture', () {
    for (final id in keeperActs.keys) {
      for (final t in [0.0, 1.7, 9.3]) {
        final record = ui.PictureRecorder();
        paintKeeperProp(ui.Canvas(record), id, ui.Offset.zero, t);
        record.endRecording().dispose();
      }
    }
  });

  test('the shift goes to a free cell beside the building, the front first', () {
    final g = island();
    final s = nextShift(id: 'puffy', from: const math.Point(24, 24), placement: 7, grid: g.grid, rng: math.Random(1))!;
    expect(s.doing, kKeeping);
    expect(s.placement, 7);
    expect(besideBuilding(s.way.last, house, shop), isTrue);
    expect(s.way.last.x >= 32 || s.way.last.y >= 32, isTrue);
    expect(s.seconds, inInclusiveRange(kShiftSeconds.$1, kShiftSeconds.$2));
    expect(nextShift(id: 'puffy', from: const math.Point(24, 24), placement: 99, grid: g.grid, rng: math.Random(1)), isNull);
  });

  test('a shopkeeper is at its shop most of the time and still strolls', () {
    final g = island()..keepers = {'puffy': 7};
    final a = g.actor('puffy')!;
    var there = 0, away = 0;
    for (var i = 0; i < 12000; i++) {
      g.update(0.1);
      g.atShop(a) ? there++ : away++;
    }
    expect(there / (there + away), inInclusiveRange(0.55, 0.85));
  });

  test('a building that was taken away is no shop, and nothing breaks', () {
    final g = island()..keepers = {'puffy': 7, 'noah': 99};
    for (var i = 0; i < 600; i++) {
      g.update(0.1);
    }
    g.removePlacement(7);
    for (var i = 0; i < 600; i++) {
      g.update(0.1);
    }
    expect(g.atShop(g.actor('puffy')!), isFalse);
    expect(g.atShop(g.actor('noah')!), isFalse);
  });

  test('minding a shop does not keep the island at full speed', () {
    final g = island()..keepers = {'puffy': 7};
    final a = g.actor('puffy')!;
    for (var i = 0; i < 1200 && !g.atShop(a); i++) {
      g.update(0.1);
    }
    expect(g.atShop(a), isTrue);
    for (final o in g.actors) {
      o
        ..nextWander = 1e9
        ..hop = 0
        ..mode = o == a ? o.mode : CreatureMode.idle;
    }
    g
      ..stopSkit()
      ..holdTheatre = () => true; // a little scene between friends is quick by design
    for (var i = 0; i < 100; i++) {
      g.update(0.1);
    }
    expect(g.atShop(a), isTrue);
    expect(g.busy, isFalse);
  });
}
