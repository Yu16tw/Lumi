import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/weather.dart';
import 'package:lumi/island/island_game.dart';

import 'island_picture_test.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('shots', () async {
    final ids = ['cream_cloud_house', 'mint_puff_house', 'strawberry_cloud_cottage', 'starry_fountain', 'blossom_tree', 'star_lantern'];
    const at = [(31, 31), (36, 29), (29, 37), (38, 37), (34, 34), (40, 33)];
    final houses = [for (var i = 0; i < ids.length; i++) if (p.catalog[ids[i]] != null) Placement(id: i + 1, defId: ids[i], x: at[i].$1, y: at[i].$2, level: 1)];
    for (final (name, phase, sky) in const [
      ('beams', DayPhase.day, Weather(beams: 1)),
      ('rain', DayPhase.day, Weather(rain: 1, wet: 1)),
      ('mist', DayPhase.dawn, Weather(mist: 1)),
      ('rain_night', DayPhase.night, Weather(rain: 1, wet: 1)),
    ]) {
      final g = p.gameOf(IslandSnapshot(allZones().toSet(), 'doris', 36, 36, 1, const {}, houses, const {}, 0))
        ..zoom = 0.85
        ..cam = gridToWorld(35, 35)
        ..forcedPhase = phase
        ..weatherOf = (_) => sky;
      for (final (i, a) in g.actors.indexed) {
        a..x = 33.5 + (i % 5) * 1.6..y = 36.5 + (i ~/ 5) * 2;
      }
      await p.settle(g);
      for (final a in g.actors) {
        a.nextWander = 0;
      }
      for (var i = 0; i < 400; i++) {
        g.update(1 / 30);
        if (i % 4 == 0) { (await p.shoot(g)).dispose(); await p.wait(5); }
      }
      await p.keep(g, name);
      if (name.startsWith('rain')) {
        g..zoom = 1.8..cam = gridToWorld(33, 33);
        for (var i = 0; i < 60; i++) { g.update(1 / 30); (await p.shoot(g)).dispose(); await p.wait(8); }
        await p.keep(g, '${name}_close');
        debugPrint('roofs ${g.weatherPaint.roofs} dots ${g.weatherPaint.roofDots} shelter ${[for (final a in g.actors) if (a.stop != null) a.stop]}');
      }
      g.onRemove();
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
