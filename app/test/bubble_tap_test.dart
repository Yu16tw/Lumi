// Bubbles over buildings: where they are, which one a finger gets, and when
// there are none.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/economy/repo.dart' show FoundItem;
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/roaming.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
final shop = catalog.defs.firstWhere((d) => d.w == 2 && d.h == 2 && d.category == 'cloud_homes');

IslandGame island() => IslandGame(
      catalog: catalog,
      snapshot: IslandSnapshot(allZones().toSet(), 'doris', 33, 32, 1, const {}, [
        Placement(id: 1, defId: shop.id, x: 30, y: 30),
        Placement(id: 2, defId: shop.id, x: 33, y: 30),
      ], const {}, 0, ground: IslandGround()),
      onPersistCamera: (_, _, _) {},
      onCreatureMoved: (_, _, _) {},
      onInteract: (_, _) async => false,
      textures: TextureCache<ui.Image>(load: (_) async => null, sizeOf: (_) => 0, release: (_) {}),
      loadGround: (_) async => null,
      loadMeta: (_) async => null,
    )
      ..onGameResize(Vector2(360, 760))
      ..harvests = {1: const Bundle({Res.dew: 3}), 2: const Bundle({Res.cloud: 1})};

/// Puts the puffy of [g] at the front of building 1, minding it.
CreatureActor mind(IslandGame g) {
  g.keepers = {'puffy': 1};
  return g.actor('puffy')!
    ..x = 30.5
    ..y = 32.5
    ..visiting = 1
    ..stop = Stop.rest
    ..stopT = 60;
}

void main() {
  test('48 dp around each bubble at every zoom, the nearest wins', () {
    final g = island();
    for (final z in [kMinZoom, 1.0, kMaxZoom]) {
      g.zoom = z;
      final all = g.readyBubbles;
      expect(all.map((b) => b.id), [1, 2], reason: 'zoom $z');
      final a = all[0].at, b = all[1].at;
      // away from the other one, the whole radius is its own
      final out = (a - b) / (a - b).distance;
      expect(g.readyAt(a + out * 23.5), 1, reason: 'zoom $z');
      expect(g.readyAt(a + out * 25), isNull, reason: 'zoom $z');
      // between the two, also where the circles overlap
      expect(g.readyAt(Offset.lerp(a, b, 0.45)!), (b - a).distance * 0.45 <= kBubbleReach ? 1 : isNull);
      expect(g.readyAt(Offset.lerp(a, b, 0.55)!), (b - a).distance * 0.45 <= kBubbleReach ? 2 : isNull);
    }
  });

  test('none while a postcard is taken, while building or visiting', () {
    final g = island();
    final at = g.readyBubbles.first.at;
    for (final hide in <void Function(bool)>[(v) => g.photoMode = v, (v) => g.buildMode = v, (v) => g.sightseeing = v]) {
      hide(true);
      expect(g.readyBubbles, isEmpty);
      expect(g.readyAt(at), isNull);
      hide(false);
    }
  });

  test('nothing ready, no bubble', () {
    final g = island()..harvests = {1: Bundle.empty, 99: const Bundle({Res.dew: 1})};
    expect(g.readyBubbles, isEmpty);
  });

  test('the bubble moves to the shopkeeper and back', () {
    final g = island();
    final roof = g.readyBubbles.first.at;
    final a = mind(g);
    final held = g.readyBubbles.first.at;
    final feet = g.worldToScreen(g.feetOf(a));
    expect(held, isNot(roof));
    expect(held.dx, closeTo(feet.dx, 0.01));
    expect(held.dy, lessThan(feet.dy));
    expect(g.readyAt(held), 1);
    // a little light of its own comes first; the building keeps its bubble
    g.showFinds([FoundItem(1, Res.dew, 1, 1, 1, false, a.id)]);
    expect(g.readyBubbles.first.at, roof);
    g.showFinds(const []);
    // out for a stroll
    a.visiting = null;
    expect(g.readyBubbles.first.at, roof);
  });
}
