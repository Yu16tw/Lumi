import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/loops.dart';

void main() {
  test('a building is decoded as small as the screen allows, without going back and forth', () {
    expect(needDown(6.88, 1.0, 3), 2);
    expect(needDown(4.59, 1.0, 3), 1);
    expect(needDown(6.88, 0.2, 3), 4);
    // a hair further out than the limit: stay; clearly further out: go smaller
    final edge = 6.88 / 2 / (0.95 * 3);
    expect(needDown(6.88, edge, 3, was: 1), 1);
    expect(needDown(6.88, edge, 3, was: 2), 2);
  });

  test('when pictures do not fit, frames are given up before sharpness', () {
    final needs = [for (var i = 0; i < 9; i++) LoopNeed('b$i', 512, 12, lit: true, down: 1), const LoopNeed('friend', 384, 8, down: 1, moving: true)];
    final sharp = planLoops(needs, 68 << 20, sharp: true);
    final total = needs.fold(0, (s, n) => s + sharp[n.id]!.bytes(n));
    expect(total, lessThanOrEqualTo(68 << 20));
    expect(sharp.values.every((p) => p.down == 1), isTrue, reason: '$sharp');
    expect(sharp['friend']!.step, lessThan(8), reason: 'who walks keeps moving');
    // the saver order is what it was: size first
    expect(planLoops(needs, 68 << 20).values.any((p) => p.down > 1), isTrue);
  });

  test('no hour pushes a bright surface past white', () {
    for (final e in Lighting.table.entries) {
      final l = e.value, g = l.grade;
      // cream paving and clouds, the brightest things on the island
      const c = Color(0xFFF7EEE0);
      final lum = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
      double lit(double v, double tint) => (lum + (v - lum) * l.sat) * tint;
      final x = [lit(c.r, l.r), lit(c.g, l.g), lit(c.b, l.b)];
      final lum2 = 0.2126 * x[0] + 0.7152 * x[1] + 0.0722 * x[2];
      final gain = [g.gainR, g.gainG, g.gainB], lift = [g.liftR, g.liftG, g.liftB];
      for (var i = 0; i < 3; i++) {
        final out = (lum2 + (x[i] - lum2) * g.sat) * gain[i] * (1 - lift[i]) + lift[i];
        expect(out, lessThanOrEqualTo(1.0), reason: '${e.key.name}, channel $i');
      }
    }
  });

  test('the grade fades with the light', () {
    final a = Lighting.table[DayPhase.dusk]!, b = Lighting.table[DayPhase.night]!;
    final mid = Lighting.lerp(a, b, 0.5);
    expect(mid.grade, isNot(a.grade));
    expect(mid.grade, isNot(b.grade));
    expect(Lighting.lerp(a, b, 1).grade, b.grade);
    expect(b.forFriends.grade, b.grade);
  });
}
