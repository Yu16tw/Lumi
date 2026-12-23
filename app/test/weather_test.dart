// 空島天氣: the same for the same hour, gentle changes, and drawing that stays
// inside its budget.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/core/weather.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/roaming.dart';
import 'package:lumi/island/weather_paint.dart';

import 'support.dart';

const seed = 12345;
final year = [for (var i = 0; i < 365; i++) DateTime(2027, 1, 1 + i)];

/// The first day of the year that fits.
(DateTime, DayWeather) dayWith(bool Function(DayWeather) fits) {
  for (final d in year) {
    final w = dayWeather(d, seed);
    if (fits(w)) return (d, w);
  }
  throw StateError('no such day');
}

DateTime at(DateTime day, double seconds) => DateTime(day.year, day.month, day.day, 0, 0, 0, (seconds * 1000).round());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('weather', () {
    test('the same hour and seed give the same sky', () {
      for (final d in year.take(60)) {
        final t = d.add(const Duration(hours: 6, minutes: 12));
        expect(weatherAt(t, seed), weatherAt(t, seed));
      }
      expect({for (final d in year) dayWeather(d, seed).rain?.from}.length, greaterThan(30));
    });

    test('mist and rain come about as often as meant, and never together', () {
      var mist = 0, rain = 0, expected = 0.0;
      for (final d in year) {
        final w = dayWeather(d, seed);
        expected += rainChance(d.month);
        if (w.mist) mist++;
        final r = w.rain;
        if (r == null) continue;
        rain++;
        expect(r.to - r.from, inInclusiveRange(40 * 60, 90 * 60));
        expect(r.from, lessThan(86400));
        if (w.mist) expect(r.to <= 5 * 3600 || r.from >= 8 * 3600, isTrue, reason: '$d');
      }
      expect(mist / 365, closeTo(kMistChance, 0.05));
      expect(rain / 365, closeTo(expected / 365, 0.05));
    });

    test('rain arrives over 20 seconds and the roofs dry over three minutes', () {
      final (d, w) = dayWith((w) => w.rain != null && w.rain!.to < 86000);
      final r = w.rain!;
      expect(weatherAt(at(d, r.from - 1), seed).rain, 0);
      expect(weatherAt(at(d, r.from + 10), seed).rain, closeTo(0.5, 0.01));
      expect(weatherAt(at(d, r.from + 25), seed).rain, 1);
      final after = weatherAt(at(d, r.to + 90), seed);
      expect(after.rain, 0);
      expect(after.wet, closeTo(0.5, 0.01));
      expect(weatherAt(at(d, r.to + 200), seed).wet, 0);
    });

    test('a shower goes on across midnight', () {
      // some seed has one early enough
      for (var s = 1; s < 400; s++) {
        for (final d in year.take(60)) {
          final r = dayWeather(d, s).rain;
          if (r == null || r.to < 86400 + 60) continue;
          expect(weatherAt(at(d, 86400 - 0.5), s).rain, closeTo(1, 0.05));
          expect(weatherAt(at(d, 86400 + 0.5), s).rain, closeTo(1, 0.05));
          return;
        }
      }
      fail('no shower over midnight found');
    });

    test('mist belongs to the early morning and thins out in its last half hour', () {
      final (d, _) = dayWith((w) => w.mist);
      expect(weatherAt(at(d, 4.9 * 3600), seed).mist, 0);
      expect(weatherAt(at(d, 6 * 3600), seed).mist, 1);
      expect(weatherAt(at(d, 7.75 * 3600), seed).mist, closeTo(0.5, 0.01));
      expect(weatherAt(at(d, 8.1 * 3600), seed).mist, 0);
      // a fixed time of day decides by itself
      expect(weatherAt(at(d, 15 * 3600), seed, forced: DayPhase.dawn).mist, 1);
      expect(weatherAt(at(d, 6 * 3600), seed, forced: DayPhase.night).mist, 0);
    });

    test('a fixed choice holds, and there is no sunlight at night', () {
      final t = DateTime(2027, 3, 1, 23);
      expect(weatherAt(t, seed, choice: WeatherChoice.rain).rain, 1);
      expect(weatherAt(t, seed, choice: WeatherChoice.mist).mist, 1);
      expect(weatherAt(t, seed, choice: WeatherChoice.clear, forced: DayPhase.day).beams, 1);
      expect(weatherAt(t, seed, choice: WeatherChoice.clear, forced: DayPhase.night).beams, 0);
      expect(weatherAt(t, seed).beams, 0);
      expect(weatherChoiceOf('nonsense'), WeatherChoice.auto);
    });

    test('the settings start at automatic and travel with a backup', () async {
      final Prefs prefs = await testPrefs();
      expect((prefs.weatherShown, prefs.weatherMode, prefs.ambienceOn), (true, 'auto', true));
      await prefs.setWeatherShown(false);
      await prefs.setWeatherMode('rain');
      await prefs.setAmbienceOn(false);
      final saved = prefs.exportAll();
      expect([saved['weather_show'], saved['weather_mode'], saved['ambience_on']], [false, 'rain', false]);
      await prefs.importAll({'weather_show': 'yes', 'ambience_on': true});
      expect(prefs.weatherShown, isFalse, reason: 'a value of the wrong kind is left out');
      expect(prefs.ambienceOn, isTrue);
    });
  });

  group('weather painting', () {
    test('saver, far and calm draw less', () {
      final full = WeatherBudget.of(saver: false, far: false, calm: false);
      final saver = WeatherBudget.of(saver: true, far: false, calm: false);
      final far = WeatherBudget.of(saver: false, far: true, calm: false);
      final calm = WeatherBudget.of(saver: false, far: false, calm: true);
      expect((full.drops, full.beams, full.fogLayers, full.roofs, full.roofPoints, full.leaves), (140, 5, 2, 24, 160, 10));
      expect((saver.drops, saver.beams, saver.fogLayers, saver.roofs, saver.moving), (40, 2, 1, 0, false));
      expect((far.drops, far.beams, far.roofs, far.leaves), (0, 2, 0, 0));
      expect((calm.drops, calm.roofs, calm.moving), (0, 0, false));
      expect(WeatherBudget.of(saver: false, far: false, calm: false, density: 0.5).drops, 70);
    });

    test('what is drawn stays inside the budget', () {
      final paint = WeatherPainter(), r = ui.PictureRecorder(), c = Canvas(r);
      final b = WeatherBudget.of(saver: false, far: false, calm: false);
      paint.beginFrame(b);
      final points = roofPoints((u, v) => v > 0.3);
      expect(points, hasLength(9));
      for (var i = 0; i < 60; i++) {
        paint.roof(c, points, 1, 1, 3, i);
      }
      paint.overlay(c, const Size(412, 915), const Weather(beams: 1, rain: 1, mist: 1, wet: 1), b, 7);
      expect(paint.roofs, lessThanOrEqualTo(24));
      expect(paint.roofDots, lessThanOrEqualTo(160));
      expect((paint.drops, paint.beams), (140, 5));
      r.endRecording().dispose();
    });
  });

  group('friends in the rain', () {
    late ui.Image dot;
    setUpAll(() async {
      final r = ui.PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 8, 8), Paint());
      dot = await r.endRecording().toImage(8, 8);
    });

    IslandGame island() {
      final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
      final house = catalog.defs.firstWhere((d) => d.w >= 2 && d.category != 'paths' && d.category != 'water' && d.category != 'garden');
      final houses = [for (var i = 0; i < 3; i++) Placement(id: i + 1, defId: house.id, x: 30 + i * 5, y: 30, level: 1)];
      final g = IslandGame(
        catalog: catalog,
        snapshot: IslandSnapshot(allZones().toSet(), 'doris', 36, 36, 1, const {}, houses, const {}, 0),
        onPersistCamera: (_, _, _) {},
        onCreatureMoved: (_, _, _) {},
        onInteract: (_, _) async => false,
        loadMeta: (a) async => File(a).existsSync() ? File(a).readAsStringSync() : null,
        textures: TextureCache<ui.Image>(load: (_) async => dot.clone(), sizeOf: (_) => 1000, release: (i) => i.dispose(), budgetBytes: 1 << 24),
        loadGround: (_) async => dot.clone(),
      )..onGameResize(Vector2(412, 915));
      for (final (i, a) in g.actors.indexed) {
        a
          ..x = 30.5 + i
          ..y = 36.5
          ..nextWander = 0;
      }
      return g;
    }

    test('half of them wait under the eaves and come out when it stops', () async {
      final g = island();
      var sky = const Weather(rain: 1, wet: 1);
      g.weatherOf = (_) => sky;
      await g.onLoad();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      for (var i = 0; i < 60 * 40; i++) {
        g.update(1 / 60);
      }
      final sheltered = [for (final a in g.actors) if (a.stop == Stop.shelter) a];
      expect(sheltered, isNotEmpty);
      expect(sheltered.every(g.sheltersFromRain), isTrue);
      final r = ui.PictureRecorder();
      g.render(Canvas(r));
      r.endRecording().dispose();
      expect(g.weatherPaint.drops, 140);

      sky = Weather.none;
      for (var i = 0; i < 60 * 25; i++) {
        g.update(1 / 60);
      }
      expect(g.weather, Weather.none, reason: 'gone after the 20 seconds of fading');
      expect(g.actors.where((a) => a.stop == Stop.shelter), isEmpty);
      g.onRemove();
    });

    test('the weather eases in, and can be hidden', () async {
      final g = island();
      var sky = Weather.none;
      g.weatherOf = (_) => sky;
      g.update(1 / 60);
      sky = const Weather(rain: 1, wet: 1);
      for (var i = 0; i < 60 * 11; i++) {
        g.update(1 / 60);
      }
      expect(g.weather.rain, closeTo(0.5, 0.06), reason: 'about half way after ten seconds');
      g.weatherShown = false;
      final r = ui.PictureRecorder();
      g.render(Canvas(r));
      r.endRecording().dispose();
      expect(g.weatherPaint.drops, 0);
      g.onRemove();
    });
  });
}
