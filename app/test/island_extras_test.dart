// The second half of v1.4.0 on a 360 x 760 dp phone: map, guide, mini-games,
// blueprints and postcard camera. An overflow or exception fails the test.

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/blueprints.dart';
import 'package:lumi/core/cues.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/demo_layouts.dart';
import 'package:lumi/core/postcard.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/screens/blueprints.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/island_camera.dart';
import 'package:lumi/screens/minigame_greenhouse.dart';
import 'package:lumi/screens/minigame_stargaze.dart';
import 'package:lumi/screens/workshop.dart';
import 'package:lumi/widgets/minigame_frame.dart';
import 'package:lumi/widgets/minimap.dart';
import 'package:lumi/widgets/tour_card.dart';

import 'management_screens.dart';
import 'management_screens.dart' show openFromMore;
import 'roaming_test.dart' show gameWith;
import 'package:lumi/core/db.dart' show kStarterNever;

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2280);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> until(WidgetTester tester, bool Function() ok, String what) async {
  for (var i = 0; i < 200 && !ok(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(ok(), isTrue, reason: what);
  await tester.pump(const Duration(milliseconds: 400));
}

Finder k(String key) => find.byKey(Key(key));
bool shows(String key) => k(key).evaluate().isNotEmpty;

Widget app(Widget home, {double text = 1, bool calm = false}) => MaterialApp(
      home: home,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text), disableAnimations: calm),
        child: child!,
      ),
    );

IslandGame gameOf(WidgetTester tester) => (tester.state(find.byType(IslandScreen)) as dynamic).gameForTest as IslandGame;

void main() {
  for (final text in [1.0, 1.5]) {
    testWidgets('island map: zones, a touch flies there, folds away (text x$text)', (tester) async {
      phone(tester);
      final w = World();
      await w.open(tester);
      await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: text));
      await until(tester, () => shows('open-more'), 'the island opens with the map put away');
      final game = gameOf(tester);
      expect(shows('minimap'), isFalse);
      await openFromMore(tester, 'toggle-minimap');
      await tester.pump(const Duration(milliseconds: 300));

      // touch the far corner: the camera glides there over several frames
      final box = tester.getRect(k('minimap'));
      final goal = Minimap.toMap(40, 8, box.size);
      final before = game.cam;
      await tester.tapAt(box.topLeft + goal);
      await tester.pump(const Duration(milliseconds: 60));
      game.update(0.05);
      final half = game.cam;
      expect((half - before).distance, greaterThan(0));
      final target = gridToWorld(40, 8);
      expect((half - target).distance, greaterThan(20), reason: 'a glide, not a jump');
      for (var i = 0; i < 80; i++) {
        game.update(0.05);
      }
      final (gx, gy) = worldToGrid(game.cam);
      expect(gx, closeTo(40, 0.6));
      expect(gy, closeTo(8, 0.6));

      await tester.tap(k('minimap-close'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(shows('minimap'), isFalse);
      expect(Services.store.prefs.minimapOpen, isFalse, reason: 'remembered');
      await openFromMore(tester, 'toggle-minimap');
      await tester.pump(const Duration(milliseconds: 300));
      expect(shows('minimap'), isTrue);
      await w.close(tester);
    });
  }

  test('map geometry round-trips and density follows the footprint', () {
    const s = Minimap.size;
    for (final (x, y) in [(0.0, 0.0), (48.0, 0.0), (0.0, 48.0), (48.0, 48.0), (13.5, 31.25)]) {
      final p = Minimap.toMap(x, y, s);
      expect((Offset.zero & s).inflate(0.01).contains(p), isTrue);
      final (a, b) = Minimap.toGrid(p, s);
      expect(a, closeTo(x, 1e-6));
      expect(b, closeTo(y, 1e-6));
    }
    final house = catalog['cream_cloud_house']!;
    final grid = IslandGrid(catalog: catalog, unlocked: {...allZones()}, placements: [Placement(id: 1, defId: house.id, x: 20, y: 20)]);
    final d = MinimapPainter.density(grid);
    expect(d.values.fold(0.0, (a, b) => a + b) * 16, closeTo(house.w * house.h, 1e-9));
  });

  group('island guide', () {
    testWidgets('played again later: four gentle steps, each done by doing it', (tester) async {
      phone(tester);
      final w = World();
      await w.open(tester, tour: 0, empty: true);
      // not a game that was just created: no first round
      await tester.runAsync(() => Services.store.db.update('island_state', {'starter_layout_applied': kStarterNever}));
      await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: 1.3));
      await until(tester, () => shows('tour-0') && find.byType(TourCard).evaluate().isNotEmpty, 'the guide greets');
      final game = gameOf(tester);
      expect(find.text('收下見面禮'), findsOneWidget);
      // nothing is locked meanwhile
      expect(shows('open-more'), isTrue);

      await tester.ensureVisible(k('tour-claim'));
      await tester.tap(k('tour-claim'));
      await until(tester, () => shows('tour-1'), 'gift taken');
      final stock = (await tester.runAsync(() => w.eco.load()))!.stock;
      expect(stock[Res.starlight], welcomeGift[Res.starlight]);
      expect(Services.store.prefs.tourStep, 1);

      // place a building through the real build mode
      await tester.ensureVisible(k('tour-build'));
      await tester.tap(k('tour-build'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(game.buildMode, isTrue);
      game.setGhost(catalog['cream_cloud_house']);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(k('confirm-place'));
      await until(tester, () => Services.store.prefs.tourStep == 2, 'a building stands');
      await until(tester, () => shows('tour-2'), 'step three');
      await tester.ensureVisible(k('tour-friend'));
      await tester.tap(k('tour-friend'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(Services.store.prefs.tourStep, 2, reason: 'looking is not petting');

      await tester.runAsync(() => game.pet(game.actors.first));
      await until(tester, () => shows('tour-orders'), 'step four');
      await tester.ensureVisible(k('tour-orders'));
      await tester.tap(k('tour-orders'));
      await until(tester, () => find.byType(WorkshopScreen).evaluate().isNotEmpty, 'orders open');
      expect(Services.store.prefs.tourStep, Prefs.tourDone);
      await w.close(tester);
    });

    testWidgets('can be skipped at once and does not come back', (tester) async {
      phone(tester);
      final w = World();
      await w.open(tester, tour: 0, empty: true);
      await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: 1.5));
      await until(tester, () => shows('tour-0'), 'the guide greets');
      await tester.tap(k('tour-skip'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(TourCard), findsNothing);
      expect(Services.store.prefs.tourStep, Prefs.tourDone);
      await w.close(tester);
    });

    testWidgets('someone who already has buildings gets the gift without the guide', (tester) async {
      phone(tester);
      final w = World();
      await w.open(tester, tour: 0);
      final before = (await tester.runAsync(() => w.eco.load()))!.stock[Res.starlight];
      await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson)));
      await until(tester, () => Services.store.prefs.tourStep == Prefs.tourDone, 'guide not needed');
      await until(tester, () => !shows('tour-0'), 'no card');
      final after = await tester.runAsync(() async {
        for (var i = 0; i < 60; i++) {
          if (!await w.eco.welcomeWaiting) break;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        return (await w.eco.load()).stock[Res.starlight];
      });
      expect(after, before + welcomeGift[Res.starlight]);
      await w.close(tester);
    });
  });

  group('one-minute games', () {
    for (final text in [1.0, 1.3, 1.5]) {
      testWidgets('shooting stars: play, catch, leave early, reward (text x$text)', (tester) async {
        phone(tester);
        final w = World();
        await w.open(tester);
        await tester.pumpWidget(app(StargazeScreen(life: w.life, rng: Random(4)), text: text));
        await until(tester, () => shows('minigame-intro'), 'intro');
        await tester.tap(k('minigame-start'));
        await tester.pump();
        final st = tester.state<StargazeState>(find.byType(StargazeScreen));
        final width = tester.getSize(k('stargaze-stage')).width;
        for (var i = 0; i < 300 && st.round.caught < 8; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          final s = st.round.stars.where((s) => s.glow > 0.6).firstOrNull;
          if (s != null) await tester.tapAt(Offset(s.x, s.y) * width);
        }
        await tester.pump(const Duration(milliseconds: 50));
        expect(st.round.caught, 8);
        expect(st.round.finished, 1);
        expect(tester.widget<Text>(k('minigame-score')).data, contains('流星 8'));
        expect(w.sounds.played, contains(Cue.constellation.sound));

        final before = w.life.snap.stock;
        await tester.tap(k('minigame-leave'));
        await until(tester, () => shows('minigame-reward'), 'thank-you card');
        final want = rewardFor(Minigame.stargaze, 8, 1, 0).bundle;
        expect(w.life.snap.stock[Res.starlight], before[Res.starlight] + want[Res.starlight]);
        expect(w.life.snap.stock[Res.shard], before[Res.shard] + 1);
        await until(tester, () => find.textContaining('還有 2 次大份獎勵').evaluate().isNotEmpty, 'the count of today');
        for (final t in ['失敗', '錯過', '沒接到 ', '體力']) {
          expect(find.textContaining(t), findsNothing);
        }
        // again, right away
        await tester.tap(k('minigame-start'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(st.phase, RoundPhase.playing);
        expect(st.round.caught, 0);
        await w.close(tester);
      });

      testWidgets('greenhouse: water, bloom, pick, full round (text x$text)', (tester) async {
        phone(tester);
        final w = World();
        await w.open(tester);
        await tester.pumpWidget(app(GreenhouseScreen(life: w.life, rng: Random(4), seconds: 12), text: text));
        await until(tester, () => shows('minigame-intro'), 'intro');
        await tester.tap(k('minigame-start'));
        await tester.pump();
        final st = tester.state<GreenhouseState>(find.byType(GreenhouseScreen));
        final bed = GreenhouseState.bedOf(tester.getSize(k('greenhouse-stage')));
        // one finger that rests on the pots one after the other
        final g = await tester.startGesture(bed.topLeft + Offset(bed.width / 6, bed.height / 6));
        for (var i = 0; i < 400 && !st.round.over; i++) {
          final pot = i ~/ 40 % 9;
          await g.moveTo(bed.topLeft + Offset((pot % 3 + 0.5) * bed.width / 3, (pot ~/ 3 + 0.5) * bed.height / 3));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await g.up();
        expect(st.round.harvested, greaterThan(1));
        await until(tester, () => shows('minigame-reward'), 'the round ends by itself');
        expect(find.textContaining('採收 ${st.round.harvested}'), findsWidgets);
        await w.close(tester);
      });
    }
  });

  testWidgets('blueprints: save, change the island, switch, undo (large text)', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    bool? changed;
    await tester.pumpWidget(app(
      Builder(
        builder: (c) => Center(
          child: FilledButton(
            onPressed: () async => changed = await Navigator.of(c).push<bool>(MaterialPageRoute(builder: (_) => BlueprintScreen(life: w.life, unlocked: {...kStartZones0}))),
            child: const Text('go'),
          ),
        ),
      ),
      text: 1.5,
    ));
    await tester.tap(find.text('go'));
    await until(tester, () => shows('blueprint-1'), 'page opens');

    await tester.tap(k('blueprint-save-1'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(k('blueprint-name'), '星空燈節');
    await tester.tap(k('blueprint-name-ok'));
    await until(tester, () => shows('blueprint-apply-1'), 'saved');
    expect(find.text('星空燈節'), findsWidgets);

    final island = IslandRepo(Services.store.db, catalog, clock: w.clock.call);
    await tester.runAsync(() => island.store(w.garden));
    final before = await tester.runAsync(() => Services.store.db.query('island_inventory', orderBy: 'building_def_id'));
    await tester.ensureVisible(k('blueprint-apply-1'));
    await tester.tap(k('blueprint-apply-1'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(k('blueprint-yes'));
    await until(tester, () => shows('blueprint-undo'), 'switched');
    final now = await tester.runAsync(() => Services.store.db.query('island_placements'));
    expect(now, hasLength(3));
    expect(await tester.runAsync(() => Services.store.db.query('island_inventory', orderBy: 'building_def_id')), before);
    final plans = (await tester.runAsync(() => BlueprintRepo(w.eco).all()))!;
    expect(plans[kUndoSlot]!.items, hasLength(2));

    await tester.binding.handlePopRoute();
    await until(tester, () => !shows('blueprint-1'), 'back');
    expect(changed, isTrue, reason: 'the island knows it has to redraw');
    await w.close(tester);
  });

  group('postcard camera', () {
    testWidgets('all controls step aside, filters, a waving friend, a real picture', (tester) async {
      phone(tester);
      final w = World();
      await w.open(tester);
      await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: 1.5));
      await until(tester, () => shows('open-more'), 'the island opens');
      final game = gameOf(tester);
      await tester.tap(k('open-more'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.ensureVisible(k('open-camera'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(k('open-camera'));
      await until(tester, () => shows('camera-shoot'), 'camera');
      for (final gone in ['minimap', 'open-more', 'star-basket', 'open-handbook', 'build-toggle']) {
        expect(shows(gone), isFalse, reason: gone);
      }
      expect(game.photoMode, isTrue);
      for (final p in DayPhase.values) {
        await tester.tap(k('filter-${p.name}'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(game.phase, p);
      }
      final a = game.actors.first, home = (a.x, a.y);
      await tester.ensureVisible(k('pose-${a.id}'));
      await tester.tap(k('pose-${a.id}'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(a.mode, CreatureMode.interact);
      for (var i = 0; i < 100; i++) {
        game.update(0.1);
      }
      expect(a.mode, CreatureMode.interact, reason: 'keeps waving until the picture is taken');
      await tester.tap(k('camera-close'));
      await tester.pump(const Duration(milliseconds: 400));
      expect((a.x, a.y), home, reason: 'and goes back where it was');
      expect(game.photoMode, isFalse);
      expect(shows('open-more'), isTrue);
      await w.close(tester);
    });

    testWidgets('shooting hands a full-size png to the gallery', (tester) async {
      phone(tester);
      final w = World();
      await w.open(tester);
      final view = GlobalKey();
      final game = IslandGame(
        catalog: catalog,
        snapshot: (await tester.runAsync(() => IslandRepo(Services.store.db, catalog, clock: w.clock.call).load()))!,
        onPersistCamera: (_, _, _) {},
        onCreatureMoved: (_, _, _) {},
        onInteract: (_, _) async => false,
      );
      Uint8List? saved;
      String? name;
      await tester.pumpWidget(app(Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          RepaintBoundary(key: view, child: const ColoredBox(color: Color(0xFF80C0FF))),
          IslandCamera(
            game: game,
            view: view,
            clock: w.clock.call,
            onClose: () {},
            save: (png, n) async {
              saved = png;
              name = n;
              return true;
            },
            share: (_, _) async => throw StateError('no app'),
          ),
        ]),
      )));
      await tester.pump(const Duration(milliseconds: 100));
      final st = tester.state<IslandCameraState>(find.byType(IslandCamera));
      await tester.runAsync(() async {
        st.shoot().ignore();
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      });
      await until(tester, () => shows('photo-dialog'), 'the picture is shown');
      await tester.tap(k('photo-save'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('相簿'), findsWidgets);
      expect(name, 'LUMI_20261222_150000.png');
      await tester.tap(k('photo-share'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('改用分享'), findsOneWidget);

      final img = (await tester.runAsync(() async => (await (await ui.instantiateImageCodec(saved!)).getNextFrame()).image))!;
      expect(Size(img.width.toDouble(), img.height.toDouble()), Postcard.sizeFor(4 / 5, frame: true));
      expect(img.width, 1200);
      final px = (await tester.runAsync(() => img.toByteData()))!;
      int at(int x, int y, int c) => px.getUint8((y * img.width + x) * 4 + c);
      expect([at(10, 10, 0), at(10, 10, 1), at(10, 10, 2)], everyElement(greaterThan(225)), reason: 'white frame');
      expect(at(600, 600, 2), greaterThan(at(600, 600, 0)), reason: 'the island in the middle');
      expect(at(600, 600, 3), 255);
      await w.close(tester);
    });

    testWidgets('put away the buttons, wear the wood frame, bring them back', (tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: IslandCamera(
                  game: gameWith(),
                  view: key,
                  clock: () => DateTime(2026, 12, 22, 15),
                  onClose: () {},
                  frames: () async => [allFrames.first]))));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(Key('camera-${allFrames.first.key}')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('camera-wood')));
      await tester.tap(find.byKey(const Key('camera-wood')));
      await tester.ensureVisible(find.byKey(const Key('camera-hide')));
      await tester.tap(find.byKey(const Key('camera-hide')));
      await tester.pump();
      for (final k in ['camera-shoot', 'camera-close', 'camera-panel', 'camera-hide']) {
        expect(find.byKey(Key(k)), findsNothing, reason: k);
      }
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(Text), findsNothing, reason: 'even the hint goes');
      await tester.drag(find.byKey(const Key('camera-bare')), const Offset(60, 0), warnIfMissed: false);
      await tester.pump();
      expect(find.byKey(const Key('camera-shoot')), findsNothing, reason: 'dragging the island is not a tap');
      await tester.tapAt(const Offset(180, 300));
      await tester.pump();
      expect(find.byKey(const Key('camera-shoot')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('wood frames and the postmark keep the size of the picture', () async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawColor(const Color(0xFF203060), BlendMode.src);
      final shot = await rec.endRecording().toImage(400, 500);
      for (final wood in [null, const Color(0xFF6FA9CF)]) {
        final img = await Postcard.compose(shot, const Rect.fromLTWH(0, 0, 400, 500), frame: true, wood: wood, stamp: DateTime(2026, 12, 22));
        expect(Size(img.width.toDouble(), img.height.toDouble()), Postcard.sizeFor(4 / 5, frame: true));
        final px = (await img.toByteData())!;
        expect(px.getUint8((200 * img.width + 40) * 4), wood == null ? greaterThan(225) : greaterThan(225), reason: 'paper beside the picture');
        expect(px.getUint8((8 * img.width + 600) * 4 + 2), wood == null ? greaterThan(225) : lessThan(120), reason: 'the wooden edge');
      }
    });

    test('the view finder always leaves room for the controls', () {
      for (final s in const [Size(360, 640), Size(360, 760), Size(412, 915), Size(800, 1200)]) {
        final f = Postcard.finder(s);
        expect(f.width / f.height, closeTo(4 / 5, 1e-6));
        expect(f.top, greaterThan(20));
        expect(s.height - f.bottom, greaterThan(170), reason: '$s');
      }
    });
  });
}

const kStartZones0 = ['zone_1_1', 'zone_2_1', 'zone_1_2', 'zone_2_2'];
