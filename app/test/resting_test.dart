// Cooling down: the island's loop rests when nobody sees it, runs at half rate
// when nothing happens, and leaves out what is hidden under the land.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/resting_game.dart';
import 'package:lumi/widgets/fx.dart';
import 'package:lumi/widgets/sprite.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

class Counted extends IslandGame {
  Counted({super.textures, super.loadGround, super.loadMeta})
      : super(
          catalog: catalog,
          snapshot: IslandSnapshot(allZones().toSet(), 'doris', 36, 36, 1, const {}, const [], const {}, 0, ground: IslandGround()),
          onPersistCamera: (_, _, _) {},
          onCreatureMoved: (_, _, _) {},
          onInteract: (_, _) async => false,
        );
  int updates = 0;

  /// Friends wandering by chance would make the count of a calm island depend on luck.
  @override
  void update(double dt) {
    for (final a in actors) {
      a.nextWander = 1e9;
    }
    super.update(dt);
    updates++;
  }
}

Counted stub() => Counted(
      textures: TextureCache<ui.Image>(load: (_) async => null, sizeOf: (_) => 0, release: (_) {}),
      loadGround: (_) async => null,
      loadMeta: (_) async => null,
    );

/// Updates of the game in one second of a 60 Hz screen.
Future<int> perSecond(WidgetTester tester, Counted game) async {
  final from = game.updates;
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  return game.updates - from;
}

Future<Counted> open(WidgetTester tester, {bool rested = true}) async {
  final game = stub();
  final view = GameWidget(game: game);
  await tester.pumpWidget(MaterialApp(home: rested ? RestingGame(game: game, child: view) : view));
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return game;
}

void cover(WidgetTester tester, {required bool opaque}) {
  final nav = tester.state<NavigatorState>(find.byType(Navigator));
  nav.push(opaque ? MaterialPageRoute<void>(builder: (_) => const Scaffold()) : DialogRoute<void>(context: nav.context, builder: (_) => const Dialog()));
}

void main() {
  testWidgets('a page over the island stops the loop; a dialog does not', (tester) async {
    final plain = await open(tester, rested: false);
    cover(tester, opaque: true);
    await tester.pump(const Duration(seconds: 1));
    final before = await perSecond(tester, plain);
    await tester.pumpWidget(const SizedBox());

    final game = await open(tester);
    cover(tester, opaque: false);
    await tester.pump(const Duration(seconds: 1));
    expect(await perSecond(tester, game), greaterThan(25));
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump(const Duration(seconds: 1));

    cover(tester, opaque: true);
    await tester.pump(); // the page starts to come in
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    final after = await perSecond(tester, game);
    // ignore: avoid_print
    print('updates per second under a covering page: $before -> $after');
    expect(before, greaterThan(55));
    expect(after, 0);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    expect(await perSecond(tester, game), greaterThan(55));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('away from the app no frames; back at once at full rate', (tester) async {
    final game = await open(tester);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      expect(await perSecond(tester, game), 0, reason: '$state');
      expect(game.resting, isTrue);
    }
    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(await perSecond(tester, game), greaterThan(55));
    expect(game.resting, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('left alone it runs at half rate; a finger brings full rate back', (tester) async {
    final game = await open(tester);
    expect(await perSecond(tester, game), greaterThan(55));
    await tester.pump(kIdleAfter);
    await tester.pump(const Duration(milliseconds: 600));
    final time = game.time;
    final calm = await perSecond(tester, game);
    // ignore: avoid_print
    print('updates per second left alone: $calm');
    expect(calm, inInclusiveRange(27, 33));
    // the island's clock keeps up with the real one
    expect(game.time - time, closeTo(1, 0.1));
    final finger = await tester.startGesture(const Offset(200, 200));
    expect(await perSecond(tester, game), greaterThan(55));
    await finger.up();
    // something quick going on keeps it at full rate without any finger
    game.buildMode = true;
    await tester.pump(kIdleAfter);
    expect(await perSecond(tester, game), greaterThan(55));
    await tester.pumpWidget(const SizedBox());
  });

  test('pictures do not grow old while the game rests', () async {
    var now = DateTime(2026);
    final cache = TextureCache<String>(load: (k) async => k, sizeOf: (_) => 1, release: (_) {}, clock: () => now);
    cache.request('a');
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(minutes: 10));
    cache
      ..wake()
      ..sweep();
    expect(cache.contains('a'), isTrue);
  });

  testWidgets('drifting motes and a friend of one picture move without rebuilding', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Stack(children: [
        const AmbientMotes(),
        SpriteAnimation(frames: ['assets/creatures/doris/turn_three_quarter.webp'], fps: 10, width: 100, height: 100),
      ]),
    ));
    await tester.pump();
    var builds = 0;
    debugOnRebuildDirtyWidget = (_, _) => builds++;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    debugOnRebuildDirtyWidget = null;
    // ignore: avoid_print
    print('widgets built in 60 frames: $builds');
    // only the picture's own transform
    expect(builds, lessThanOrEqualTo(60));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('words are laid out once, not in every frame', (tester) async {
    await tester.runAsync(() async {
      final game = stub()..onGameResize(Vector2(412, 915));
      game.grid.unlocked
        ..clear()
        ..add(zoneId(2, 2));
      game.zoom = 0.2;
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
        final r = ui.PictureRecorder();
        game.render(Canvas(r));
        r.endRecording().dispose();
      }
      expect(game.textLayouts, inInclusiveRange(1, 30));
      final laid = game.textLayouts;
      final r = ui.PictureRecorder();
      game.render(Canvas(r));
      r.endRecording().dispose();
      expect(game.textLayouts, laid);
      game.onRemove();
    });
  });

  testWidgets('close up, the hidden sky is left out and the picture stays the same', (tester) async {
    await tester.runAsync(() async {
      final game = Counted()..onGameResize(Vector2(412, 915));
      await game.onLoad();
      game.cinema = true;
      Future<ByteData> picture() async {
        final r = ui.PictureRecorder();
        game.render(Canvas(r));
        final p = r.endRecording(), image = await p.toImage(412, 915);
        final bytes = (await image.toByteData())!;
        image.dispose();
        p.dispose();
        return bytes;
      }

      for (final (zoom, phase) in const [(1.0, DayPhase.day), (1.0, DayPhase.night), (1.6, DayPhase.dusk)]) {
        game
          ..zoom = zoom
          ..cam = gridToWorld(36, 36)
          ..forcedPhase = phase;
        for (var i = 0; i < 150; i++) {
          game.update(1 / 60);
          await picture();
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
        expect(game.coversView(Rect.fromCenter(center: game.cam, width: 412 / zoom, height: 915 / zoom)), isTrue);
        final lean = await picture();
        game.skipHidden = false;
        final full = await picture();
        game.skipHidden = true;
        var worst = 0;
        for (var i = 0; i < lean.lengthInBytes; i++) {
          final d = (lean.getUint8(i) - full.getUint8(i)).abs();
          if (d > worst) worst = d;
        }
        expect(worst, lessThanOrEqualTo(1), reason: '$zoom $phase');
      }
      // at the coast everything behind it is painted as before
      game.cam = gridToWorld(37, 74);
      expect(game.coversView(Rect.fromCenter(center: game.cam, width: 412, height: 915)), isFalse);
      game.zoom = 0.1;
      expect(game.coversView(Rect.fromCenter(center: gridToWorld(36, 36), width: 4120, height: 9150)), isFalse);
      game.onRemove();
    });
  }, timeout: const Timeout(Duration(minutes: 5)));
}
