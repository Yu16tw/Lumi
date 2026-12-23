// Sightseeing links, postcard shapes, and what a store listing asks for: the
// policy and credits inside the app, and no words left over from six friends.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart' show Vector2;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/legal.dart';
import 'package:lumi/core/links.dart';
import 'package:lumi/core/milestones.dart';
import 'package:lumi/core/postcard.dart';
import 'package:lumi/core/store.dart';
import 'package:lumi/core/tour_code.dart';
import 'package:lumi/island/scenery.dart';
import 'package:lumi/screens/island_camera.dart';
import 'package:lumi/screens/legal.dart';

import 'island_extras_test.dart' show k;
import 'management_screens.dart';
import 'roaming_test.dart' show gameWith;

void main() {
  final island = TourIsland(uid: 'ab' * 8, name: '星星島', unlocked: {'zone_2_2'}, ground: IslandGround(), placements: const [
    Placement(id: 1, defId: 'teapot_house', x: 30, y: 30),
  ]);

  group('sightseeing link', () {
    final code = encodeTour(island);
    final link = tourLink(code);

    test('a link reads like its code, also wrapped or inside a message', () {
      expect(link, startsWith('$kWebPlayUrl#tour=LUMITOUR1.'));
      expect(tourCodeInLink(Uri.parse(link).toString()), code);
      for (final pasted in [link, '來我的島玩！\n$link\n（LUMI）', '${link.substring(0, 60)}\n${link.substring(60)}']) {
        expect(readTour(pasted, catalog).name, '星星島', reason: pasted);
      }
      expect(tourCodeInLink(code), isNull);
      expect(tourCodeInLink(kWebPlayUrl), isNull);
    });

    test('a broken link is refused politely and never echoed', () {
      for (final bad in [
        '$kWebPlayUrl#tour=',
        '$kWebPlayUrl#tour=hello',
        '$kWebPlayUrl#tour=LUMITOUR1.',
        '$kWebPlayUrl#tour=LUMITOUR1.!!!!',
        link.substring(0, link.length ~/ 2 + 20),
        '$kWebPlayUrl#tour=LUMI1.abcdef',
        '$kWebPlayUrl#tour=<script>alert(1)</script>',
        '$kWebPlayUrl#tour=${'A' * 40000}',
      ]) {
        expect(() => readTour(bad, catalog), throwsA(isA<TourError>().having((e) => e.message.contains('script'), 'echo', isFalse)),
            reason: bad.length > 80 ? bad.substring(0, 80) : bad);
      }
    });
  });

  group('postcard shapes', () {
    test('story and square come out in the platforms\' own sizes', () async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawColor(const Color(0xFF203060), BlendMode.src);
      final shot = await rec.endRecording().toImage(1200, 2200);
      for (final (shape, size) in [(CardShape.story, const Size(1080, 1920)), (CardShape.square, const Size(1080, 1080))]) {
        for (final frame in [true, false]) {
          final aspect = Postcard.photoAspect(shape, frame: frame);
          final img = await Postcard.compose(shot, Rect.fromLTWH(0, 0, 1000, 1000 / aspect),
              frame: frame, shape: shape, stamp: DateTime(2026, 12, 23), wood: frame ? const Color(0xFF6FA9CF) : null);
          expect(Size(img.width.toDouble(), img.height.toDouble()), size, reason: '${shape.name} $frame');
          img.dispose();
        }
      }
    });

    test('the finder has the photo\'s shape and leaves room for the controls', () {
      for (final s in const [Size(360, 640), Size(360, 760), Size(412, 915), Size(800, 1200)]) {
        for (final shape in CardShape.values) {
          for (final frame in [true, false]) {
            final a = Postcard.photoAspect(shape, frame: frame), f = Postcard.finder(s, a);
            expect(f.width / f.height, closeTo(a, 1e-6));
            expect(f.left, greaterThanOrEqualTo(19.9), reason: '$s $shape');
            expect(f.top, greaterThan(20), reason: '$s $shape');
            expect(s.height - f.bottom, greaterThan(170), reason: '$s $shape');
          }
        }
      }
    });

    testWidgets('switching shapes and 整座島 never overflows, even with large text', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final view = GlobalKey(), game = gameWith()..onGameResize(Vector2(360, 640));
      final before = (game.cam, game.zoom);
      Widget camera(bool on) => MaterialApp(
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
          home: Scaffold(
              body: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(key: view, child: const ColoredBox(color: Color(0xFF80C0FF))),
            if (on) IslandCamera(game: game, view: view, clock: () => DateTime(2026, 12, 23), onClose: () {}),
          ])));
      await tester.pumpWidget(camera(true));
      for (final shape in CardShape.values) {
        await tester.ensureVisible(k('shape-${shape.name}'));
        await tester.tap(k('shape-${shape.name}'));
        await tester.pump();
        await tester.ensureVisible(k('camera-whole'));
        await tester.tap(k('camera-whole'));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: shape.name);
        final f = Postcard.finder(const Size(360, 640), Postcard.photoAspect(shape, frame: true));
        final shore = Rect.fromPoints(game.worldToScreen(coastBounds.topLeft), game.worldToScreen(coastBounds.bottomRight));
        expect(f.inflate(0.5).contains(shore.topLeft) && f.inflate(0.5).contains(shore.bottomRight), isTrue, reason: '${shape.name}: $shore in $f');
      }
      await tester.pumpWidget(camera(false));
      expect((game.cam, game.zoom), before, reason: 'the camera goes back where it was');
    });
  });

  group('store listing', () {
    test('the policy in the app and in docs have the same sections and no blanks', () {
      final doc = File('../docs/PRIVACY_POLICY_DRAFT.md').readAsStringSync();
      for (final s in kPrivacyPolicy) {
        expect(doc, contains('## ${s.title}'));
        expect(s.body.contains('【'), isFalse, reason: s.title);
      }
      expect(kCredits.map((s) => s.body).join(), contains('Music/SFX by VidAssets'));
    });

    testWidgets('policy and credits open and fit a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final screen in const [LegalScreen.privacy(), LegalScreen.credits()]) {
        await tester.pumpWidget(MaterialApp(home: screen));
        await tester.pump();
        expect(find.text(screen.sections.first.title), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -6000));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    });

    test('ten friends and all the sky are what the app speaks of', () {
      expect(achievementList.firstWhere((a) => a.key == 'friends_all').name, '十位好朋友');
      expect(goals.firstWhere((g) => g.id == 'zones').steps.last, kLand.length);
      final old = RegExp('六位|六隻|6 ?位夥伴|6 ?隻');
      final left = [
        for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart') && old.hasMatch(f.readAsStringSync())) f.path,
      ];
      expect(left, isEmpty);
    });
  });
}
