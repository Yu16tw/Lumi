// The small map shows the island as it is: 26 squares inside the coast.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/land.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/widgets/minimap.dart';

/// Notes the fill colour of every path.
class _Paths implements Canvas {
  final fills = <int>[];
  @override
  void drawPath(Path path, Paint paint) {
    if (paint.style == PaintingStyle.fill) fills.add(paint.color.toARGB32());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only the 26 squares of land are drawn, on top of the coast', () {
    final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
    final game = IslandGame(
      catalog: catalog,
      snapshot: IslandSnapshot(kFirstZones.toSet(), 'doris', 36, 36, 1, const {}, const [], const {}, 0, ground: IslandGround()),
      onPersistCamera: (_, _, _) {},
      onCreatureMoved: (_, _, _) {},
      onInteract: (_, _) async => false,
      loadMeta: (_) async => null,
      textures: TextureCache<ui.Image>(load: (_) async => null, sizeOf: (_) => 0, release: (_) {}),
      loadGround: (_) async => null,
    )..onGameResize(Vector2(412, 915));
    final canvas = _Paths();
    MinimapPainter(game, ValueNotifier(0)).paint(canvas, Minimap.size);
    final open = canvas.fills.where((c) => c == 0xFFBFE3B4).length, closed = canvas.fills.where((c) => c == 0xFFDCD5EC).length;
    expect((open, closed), (4, 22));
    expect(canvas.fills.first, 0xFFEDE7DA, reason: 'the coast lies below');
  });

  test('every point of the coast is on the map', () {
    for (final (x, y) in coastLine) {
      final at = Minimap.toMap(x, y, Minimap.size);
      expect((Offset.zero & Minimap.size).inflate(14).contains(at), isTrue, reason: '$x, $y -> $at');
    }
  });
}
