// Text on the warm-wood pages has to be readable, whatever the hour.

import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/data.dart';
import 'package:lumi/widgets/study.dart';

double _lum(Color c) {
  double f(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  test('ink on every paper: at least 4.5 to 1', () {
    const papers = {'main card': Wood.main, 'paper': Wood.paper, 'paperDeep': Wood.paperDeep, 'cream': Lumi.cream, 'brass parchment': Lumi.lavender,
      'pink': Lumi.pink, 'blue': Lumi.blue, 'vanilla': Lumi.vanilla, 'mint': Lumi.mint, 'peach': Lumi.peach};
    for (final p in papers.entries) {
      expect(contrast(Lumi.ink, p.value), greaterThan(4.5), reason: 'ink on ${p.key}');
      expect(contrast(Lumi.inkSoft, p.value), greaterThan(4.0), reason: 'soft ink on ${p.key}');
    }
  });

  test('ink on a tinted note card: the tint mixed into cream', () {
    for (final tint in [Lumi.pink, Lumi.blue, Lumi.vanilla, Lumi.mint, Lumi.peach, Lumi.lavender]) {
      final card = Color.lerp(tint, Wood.main, 0.72)!;
      expect(contrast(Lumi.ink, card), greaterThan(7), reason: '$tint');
      expect(contrast(Lumi.inkSoft, card), greaterThan(4.5), reason: '$tint');
    }
  });

  test('words that warn or say done still read on the main card', () {
    expect(contrast(Wood.danger, Wood.main), greaterThan(4.5));
    expect(contrast(Wood.doneInk, Wood.main), greaterThan(4.5));
    expect(contrast(Wood.offInk, Wood.main), greaterThan(4.5));
  });

  test('light lettering on wooden buttons: at least 4.5 to 1', () {
    for (final wood in [Wood.walnut, Wood.walnutDeep, Lumi.deepLavender]) {
      expect(contrast(Lumi.cream, wood), greaterThan(4.5), reason: '$wood');
    }
  });
}
