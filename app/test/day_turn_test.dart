// Dusk, night and morning arrive softly: the island never jumps in brightness.

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/island/island_game.dart';

import 'roaming_test.dart' show gameWith;

void main() {
  test('each change of the time of day is spread over several small steps', () {
    final g = gameWith()..forcedPhase = DayPhase.day;
    g.update(1 / 60);
    expect(g.light.r, 1);
    for (final next in [DayPhase.dusk, DayPhase.night, DayPhase.dawn, DayPhase.day]) {
      final to = Lighting.table[next]!;
      var last = g.light;
      var biggest = 0.0;
      g.forcedPhase = next;
      var seen = <double>{};
      for (var i = 0; i < 150; i++) {
        g.update(1 / 60);
        final l = g.light;
        biggest = [biggest, (l.r - last.r).abs(), (l.g - last.g).abs()].reduce((a, b) => a > b ? a : b);
        seen.add(l.r);
        last = l;
      }
      expect(last.r, to.r, reason: '$next');
      expect(last.glow, to.glow);
      expect(biggest, lessThan(0.1), reason: 'no jump towards $next');
      expect(seen.length, lessThanOrEqualTo(10), reason: 'the ground is not painted every frame');
    }
  });

  test('turning back half way starts from what is on the screen', () {
    final g = gameWith()..forcedPhase = DayPhase.day;
    g.update(1 / 60);
    g.forcedPhase = DayPhase.night;
    for (var i = 0; i < 48; i++) {
      g.update(1 / 60);
    }
    final half = g.light.r;
    g.forcedPhase = DayPhase.day;
    g.update(1 / 60);
    expect(g.light.r, half);
  });
}
