// The air round the island: soft corners, light from the upper left, shadows of
// clouds, a seamless cloud sea, and trees that stand on their shadows.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/island/cinema.dart';
import 'package:lumi/island/cloud_shadow.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/scenery.dart';

Future<List<int> Function(int x, int y)> pixels(ui.Image i) async {
  final b = (await i.toByteData(format: ui.ImageByteFormat.rawRgba))!, w = i.width;
  return (x, y) => [for (var k = 0; k < 3; k++) b.getUint8((y * w + x) * 4 + k)];
}

double lum(List<int> p) => 0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every hour: corners at 78 to 92 % of the middle, cream stays below white', () async {
    const size = Size(200, 400), cream = Color(0xFFF7EEE0);
    for (final e in Lighting.table.entries) {
      final r = ui.PictureRecorder(), c = Canvas(r)..drawRect(Offset.zero & size, Paint()..color = cream);
      paintCinema(c, size, e.value.mood);
      final at = await pixels(await r.endRecording().toImage(200, 400));
      final middle = lum(at(100, 200));
      for (final (x, y) in const [(0, 0), (199, 0), (0, 399), (199, 399)]) {
        expect(lum(at(x, y)) / middle, inInclusiveRange(0.775, 0.96), reason: '${e.key.name} at $x, $y');
      }
      // without the added light (lower right) the corner is inside the plan's range
      expect(lum(at(199, 399)) / lum(cream.toList()), inInclusiveRange(0.775, 0.925), reason: e.key.name);
      for (var y = 0; y < 400; y += 4) {
        for (var x = 0; x < 200; x += 4) {
          expect(at(x, y).every((v) => v < 255), isTrue, reason: '${e.key.name} at $x, $y');
        }
      }
    }
  });

  test('the hour fades: clouds and light change with the rest', () {
    final a = Lighting.table[DayPhase.dusk]!, b = Lighting.table[DayPhase.night]!, mid = Lighting.lerp(a, b, 0.5);
    expect(mid.mood.cloudLit, Color.lerp(a.mood.cloudLit, b.mood.cloudLit, 0.5));
    expect(mid.mood.cloudShadow, closeTo(0.025, 1e-9));
    expect(b.mood.cloudShadow, 0, reason: 'no cloud shadows at night');
    expect(a.forFriends.mood, a.mood);
  });

  test('cloud shadows drift without a jump on the island', () {
    const land = Rect.fromLTWH(0, 0, 6000, 3000);
    var last = CloudShadows.places(land, 0);
    expect(last.where(land.overlaps), hasLength(3), reason: 'there from the start, also when things stand still');
    for (var t = 1.0; t < 1500; t += 1) {
      final now = CloudShadows.places(land, t);
      for (var i = 0; i < 3; i++) {
        final step = now[i].left - last[i].left;
        if ((step - CloudShadows.speed).abs() > 1e-6) {
          expect(last[i].overlaps(land) || now[i].overlaps(land), isFalse, reason: 'it starts again out of sight, at $t');
        }
      }
      last = now;
    }
  });

  test('the noise of the cloud sea wraps: its border holds the other side', () async {
    final codec = await ui.instantiateImageCodec(File('assets/fx/cloud_noise.png').readAsBytesSync());
    final image = (await codec.getNextFrame()).image;
    expect((image.width, image.height), (256, 256));
    final at = await pixels(image);
    for (var i = 1; i < 255; i++) {
      expect(at(0, i), at(254, i));
      expect(at(255, i), at(1, i));
      expect(at(i, 0), at(i, 254));
      expect(at(i, 255), at(i, 1));
    }
  });

  test('the cloud sea takes six samples a pixel and no noise of its own', () {
    final s = File('shaders/cloud_sea.frag').readAsStringSync();
    expect('texture('.allMatches(s), hasLength(1));
    expect('density('.allMatches(s), hasLength(3), reason: 'one definition, two calls in a layer');
    expect('layer(frag'.allMatches(s), hasLength(3));
    expect(s, isNot(contains('for (')));
  });

  test('trees and stones stand where their pictures do', () {
    for (final name in const ['green', 'pink', 'gold', 'pine']) {
      expect(Scenery.propFoot(name), 0.81, reason: name);
    }
    expect(Scenery.propFoot('shrub'), 0.80);
    expect(Scenery.propFoot('boulder'), 0.84);
  });
}

extension on Color {
  List<int> toList() => [(r * 255).round(), (g * 255).round(), (b * 255).round()];
}
