// What a finger gets when buildings, terraces and friends overlap on screen.

import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/island/hit.dart';
import 'package:lumi/island/island_game.dart';

import 'roaming_test.dart' show catalog, gameWith, terrace;

/// A picture of 512 px whose anchor is the middle of the footprint; [solid] is
/// given in picture pixels.
const meta = SpriteMeta(anchorX: 256, anchorY: 400, tileW: 128, res: 512, frames: 1);

SpriteMask maskOf(Rect solid) {
  const n = 512;
  final rgba = Uint8List(n * n * 4);
  for (var y = solid.top.toInt(); y < solid.bottom; y++) {
    for (var x = solid.left.toInt(); x < solid.right; x++) {
      rgba[(y * n + x) * 4 + 3] = 255;
    }
  }
  return SpriteMask.fromRgba(rgba, n, n);
}

/// A tall thing: from 300 picture pixels above the anchor down to it.
final tower = maskOf(const Rect.fromLTRB(192, 100, 320, 420));

/// Where picture pixel ([x], [y]) of the building at [cx],[cy] is on the screen.
Offset pixel(IslandGame g, double cx, double cy, double x, double y) =>
    g.worldToScreen(groundToWorld(g.grid, cx, cy) + Offset(x - meta.anchorX, y - meta.anchorY) * (kTileW / meta.tileW));

void main() {
  final def = catalog['cream_cloud_house']!;
  // back stands two footprints behind front, straight up on the screen
  IslandGame two({bool flipped = false, SpriteMask? mask, IslandGround? ground}) {
    final g = gameWith(ground: ground, placements: [
      Placement(id: 1, defId: def.id, x: 20, y: 20),
      Placement(id: 2, defId: def.id, x: 20 + def.w, y: 20 + def.h, flipped: flipped),
    ]);
    g.setMask(def, meta, mask ?? tower);
    for (final a in g.actors) {
      a.x = a.y = 14.5;
    }
    return g..cam = gridToWorld(23, 23);
  }

  final back = (x: 20 + def.w / 2, y: 20 + def.h / 2);
  final front = (x: 20 + def.w * 1.5, y: 20 + def.h * 1.5);

  test('the mask keeps what is solid and drops faint shadows', () {
    final rgba = Uint8List(8 * 8 * 4)
      ..[3] = 255
      ..[7 * 4 + 3] = 60;
    final m = SpriteMask.fromRgba(rgba, 8, 8);
    expect(m.at(0.01, 0.01), isTrue);
    expect(m.at(0.9, 0.01), isFalse, reason: 'a faint shadow is not the house');
    expect(m.at(-0.1, 0), isFalse);
    expect(m.at(1, 1), isFalse);
  });

  for (final z in [0.1, 0.4, 1.0, 1.7]) {
    test('at zoom $z the house in front is the one that is hit', () {
      final g = two()..zoom = z;
      // on the ground of the house behind, but the roof of the front one is over it
      final over = pixel(g, front.x, front.y, 256, 130);
      expect(g.cellAt(over), isNotNull);
      for (var tap = 0; tap < 5; tap++) {
        expect(g.placementAt(over), 2);
      }
      expect(g.placementAt(pixel(g, back.x, back.y, 256, 130)), 1);
    });
  }

  test('a see-through part of a picture takes nothing', () {
    final g = two(mask: maskOf(const Rect.fromLTRB(250, 300, 262, 420)));
    final behind = g.worldToScreen(groundToWorld(g.grid, back.x, back.y));
    expect(g.placementAt(behind), 1, reason: 'the front picture is empty up there');
    // empty air beside the front house, over free ground
    final air = pixel(g, front.x, front.y, 60, 330);
    final c = g.cellAt(air)!;
    expect(g.grid.occupantAt(c.x, c.y), isNull);
    expect(g.placementAt(air), isNull);
  });

  test('a mirrored house is hit where its mirrored picture is', () {
    final g = two(flipped: true, mask: maskOf(const Rect.fromLTRB(60, 300, 180, 420)));
    expect(g.placementAt(pixel(g, front.x, front.y, 512 - 120, 360)), 2);
    expect(g.placementAt(pixel(g, front.x, front.y, 120, 360)), isNot(2));
  });

  test('a friend behind a house does not take the tap, one in front does', () {
    final g = two();
    final a = g.actor('fiona')!
      ..x = front.x - def.w / 2 - 0.4
      ..y = front.y - def.h / 2 - 0.4;
    final hidden = g.worldToScreen(g.feetOf(a) - const Offset(0, 20));
    expect(g.placementAt(hidden), 2);
    expect(g.creatureAt(hidden), isNull);
    a
      ..x = front.x + def.w / 2 + 0.4
      ..y = front.y + def.h / 2 + 0.4;
    expect(g.creatureAt(g.worldToScreen(g.feetOf(a) - const Offset(0, 20))), a);
  });

  test('a tiny friend far away still has a finger-sized target', () {
    final g = two()..zoom = 0.1;
    final a = g.actor('fiona')!
      ..x = 30.5
      ..y = 16.5;
    final feet = g.worldToScreen(g.feetOf(a));
    expect(g.creatureAt(feet + const Offset(15, -5)), a);
    expect(g.creatureAt(feet + const Offset(30, -5)), isNull);
  });

  test('a terrace in front hides the low house behind it', () {
    // the terrace lies just in front of the house
    final g = gameWith(ground: terrace(20 + def.w, 20 + def.h, 21 + def.w, 21 + def.h), placements: [Placement(id: 1, defId: def.id, x: 20, y: 20)])..cam = gridToWorld(23, 23);
    g.setMask(def, meta, maskOf(const Rect.fromLTRB(0, 0, 512, 512)));
    for (final a in g.actors) {
      a.x = a.y = 14.5;
    }
    final onTerrace = g.worldToScreen(groundToWorld(g.grid, 20.5 + def.w, 20.5 + def.h));
    expect(g.cellAt(onTerrace), isNotNull);
    expect(g.placementAt(onTerrace), isNull);
  });
}
