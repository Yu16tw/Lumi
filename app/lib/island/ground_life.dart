import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'iso.dart';

enum GroundItemKind { flower, lily, puff }

/// A small thing on the ground that may move: it is not part of the recorded
/// picture of its zone, but drawn in each frame.
class GroundItem {
  final GroundItemKind kind;
  final String picture;
  final Offset at;
  final double size;
  const GroundItem(this.kind, this.picture, this.at, this.size);
}

/// One footprint in the snow.
class Footprint {
  final Offset at;
  final double since, angle;

  /// The cell it is on and that cell's height.
  final int cell, level;
  const Footprint(this.at, this.since, this.angle, this.cell, this.level);
}

/// Footprints, swaying flowers, floating lily pads and breathing clouds. All of
/// them are functions of the time; with "fewer moving things" they stand still.
class GroundLife {
  static const printSeconds = 12.0, printFade = 4.0, maxPrints = 160, maxSwaying = 160, maxBreathing = 80;

  final List<Footprint> prints = [];

  void step(Offset at, double time, double angle, int cell, int level) {
    prints.add(Footprint(at, time, angle, cell, level));
    if (prints.length > maxPrints) prints.removeAt(0);
  }

  /// The prints on the low ground or on terraces; with [cell] only that cell's.
  void drawPrints(Canvas c, double time, int level, ColorFilter filter, {int? cell}) {
    final paint = Paint()..colorFilter = filter;
    for (final p in prints) {
      if (p.level != level || (cell != null && p.cell != cell)) continue;
      final age = time - p.since;
      if (age >= printSeconds) continue;
      // in the last seconds a print grows wider and pales, as if it melted
      final melt = math.max(0.0, (age - (printSeconds - printFade)) / printFade);
      c
        ..save()
        ..translate(p.at.dx, p.at.dy)
        ..scale(1, 0.55)
        ..rotate(p.angle);
      paint.color = const Color(0xFF8FA9D0).withValues(alpha: 0.46 * (1 - melt));
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 6 * (1 + melt * 0.6), height: 3.6 * (1 + melt)), paint);
      c.drawCircle(Offset(3.8 + melt, 0), 1.1 * (1 + melt), paint);
      c.restore();
    }
  }

  void prune(double time) => prints.removeWhere((p) => time - p.since >= printSeconds);

  /// Flowers and lily pads in one call per picture, cloud puffs one by one.
  /// [move]: whether they sway; [time] is ignored otherwise.
  void draw(Canvas c, Iterable<GroundItem> items, Rect view, double time, ui.Image? Function(String) image, ColorFilter Function(GroundItemKind) filter, {required bool move}) {
    final batch = <String, (List<RSTransform>, List<Rect>, ui.Image, GroundItemKind)>{};
    var swaying = 0, breathing = 0;
    final seen = view.inflate(40);
    for (final it in items) {
      if (!seen.contains(it.at)) continue;
      final img = image(it.picture);
      if (img == null) continue;
      // the island camera frames one cell: diamond 86 % of the width, its centre at 72 % of the height
      var k = kTileW / (img.width * 0.86) * it.size, turn = 0.0, lift = 0.0;
      final phase = (it.at.dx + it.at.dy * 3.1) * 0.013;
      if (move) {
        switch (it.kind) {
          case GroundItemKind.flower:
            // the wind goes from left to right
            if (swaying++ < maxSwaying) turn = 0.052 * math.sin(time * 1.7 - it.at.dx * 0.021 + phase);
          case GroundItemKind.lily:
            if (swaying++ < maxSwaying) lift = math.sin(time * 1.3 + phase * 7);
          case GroundItemKind.puff:
            if (breathing++ < maxBreathing) k *= 1 + 0.03 * math.sin(time * 0.95 + phase * 11);
        }
      }
      final (moves, cuts, _, _) = batch[it.picture] ??= (<RSTransform>[], <Rect>[], img, it.kind);
      moves.add(RSTransform.fromComponents(rotation: turn, scale: k, anchorX: img.width / 2, anchorY: img.height * 0.72, translateX: it.at.dx, translateY: it.at.dy + lift));
      cuts.add(Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()));
    }
    for (final (moves, cuts, img, kind) in batch.values) {
      c.drawAtlas(img, moves, cuts, null, null, null, Paint()
        ..colorFilter = filter(kind)
        ..filterQuality = FilterQuality.medium);
    }
  }
}
