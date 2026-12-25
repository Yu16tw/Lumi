import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/economy/rules.dart' show Res;
import '../core/island.dart';
import '../core/land.dart';
import '../data.dart';
import '../island/island_game.dart';
import 'res_ui.dart' show resColors;
import 'study.dart';

/// The whole island (26 squares of a 72 x 72 grid, inside its coast) at a glance: opened zones, where the buildings
/// stand close together, the friends, everything that glows, and what the
/// camera sees. A touch flies there.
class Minimap extends StatefulWidget {
  final IslandGame game;
  final bool open;
  final VoidCallback onToggle;
  final void Function(double gx, double gy) onFly;

  /// Opens 《雲海圖鑑》; no button without it (a friend's island has none).
  final VoidCallback? onAtlas;
  const Minimap({super.key, required this.game, required this.open, required this.onToggle, required this.onFly, this.onAtlas});

  static const size = Size(164, 92);

  /// Grid cell -> point on the map. Same directions as the island itself.
  static Offset toMap(double gx, double gy, Size s) => Offset((gx - gy) / kGrid * s.width / 2 + s.width / 2, (gx + gy) / kGrid * s.height / 2);

  static (double, double) toGrid(Offset p, Size s) {
    final a = (p.dx - s.width / 2) / (s.width / 2) * kGrid, b = p.dy / (s.height / 2) * kGrid;
    return ((a + b) / 2, (b - a) / 2);
  }

  @override
  State<Minimap> createState() => _MinimapState();
}

class _MinimapState extends State<Minimap> {
  final _beat = ValueNotifier<int>(0);
  final _land = MinimapLand();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // four times a second is plenty for walking friends and costs almost nothing
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (widget.open && !widget.game.resting) _beat.value++;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _beat.dispose();
    _land.dispose();
    super.dispose();
  }

  void _touch(Offset p) {
    final (x, y) = Minimap.toGrid(p, Minimap.size);
    widget.onFly(x.clamp(0, kGrid - 0.01).toDouble(), y.clamp(0, kGrid - 0.01).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.open) {
      return Material(
        color: Wood.paper.withValues(alpha: 0.9),
        shape: const StudyBorder(cut: 8, inner: false),
        child: InkWell(
          key: const Key('minimap-open'),
          customBorder: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
          onTap: widget.onToggle,
          child: const Tooltip(message: '打開地圖', child: Padding(padding: EdgeInsets.all(11), child: Icon(Icons.map_rounded, size: 22, color: Color(0xFF6F869C)))),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      decoration: studyPaper(color: Wood.paper.withValues(alpha: 0.9)),
      child: SizedBox(
        width: Minimap.size.width,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            key: const Key('minimap-close'),
            borderRadius: BorderRadius.circular(12),
            onTap: widget.onToggle,
            child: const Row(children: [
              Icon(Icons.map_rounded, size: 14, color: Color(0xFF6F869C)),
              SizedBox(width: 4),
              Expanded(child: Text('空島地圖', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Lumi.inkSoft))),
              Icon(Icons.expand_less_rounded, size: 18, color: Lumi.inkSoft),
            ]),
          ),
          const SizedBox(height: 3),
          Semantics(
            label: '空島地圖，點一下移動鏡頭',
            child: GestureDetector(
              key: const Key('minimap'),
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _touch(d.localPosition),
              onPanUpdate: (d) => _touch(d.localPosition),
              child: RepaintBoundary(
                child: CustomPaint(size: Minimap.size, painter: MinimapPainter(widget.game, _beat, calm: MediaQuery.disableAnimationsOf(context), land: _land)),
              ),
            ),
          ),
          if (widget.onAtlas != null)
            InkWell(
              key: const Key('minimap-atlas'),
              borderRadius: BorderRadius.circular(8),
              onTap: widget.onAtlas,
              child: const Padding(
                padding: EdgeInsets.only(top: 8, bottom: 2),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.public_rounded, size: 16, color: Color(0xFF6F869C)),
                  SizedBox(width: 4),
                  Flexible(child: Text('雲海圖鑑', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Lumi.ink))),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

const _groundColors = <Terrain, Color>{
  Terrain.cloud: Color(0xFFF6FAFF), Terrain.water: Color(0xFF8FD3EE), Terrain.flowers: Color(0xFFF2BFD2), //
  Terrain.snow: Color(0xFFE3EEFB), Terrain.plaza: Color(0xFFF3D69B), Terrain.moss: Color(0xFF7FAF72),
};

/// Grounds, terraces and paths as small tiles; [all] = every cell of a map.
void paintGroundMap(Canvas canvas, IslandGround ground, Size size) {
  final step = size.width / (2 * kGrid), half = step * size.height / size.width;
  final by = <Color, Path>{};
  ground.cells.forEach((k, c) {
    final col = c.path != null ? const Color(0xFFFFF4DE) : _groundColors[c.terrain] ?? (c.elevation == 1 ? const Color(0xFFA5D491) : null);
    if (col == null) return;
    final at = Minimap.toMap(k % kGrid + 0.5, k ~/ kGrid + 0.5, size);
    (by[col] ??= Path()).addPolygon([at - Offset(step, 0), at - Offset(0, half), at + Offset(step, 0), at + Offset(0, half)], true);
  });
  by.forEach((col, path) => canvas.drawPath(path, Paint()..color = col));
}

/// Coast, squares, ground and buildings of the map, recorded once per change of
/// the island instead of four times a second.
class MinimapLand {
  Object? _of;
  ui.Picture? _picture;
  int recordings = 0;

  ui.Picture of(IslandGame game, Size size, void Function(Canvas c, Size s) paint) {
    final g = game.grid, now = (identityHashCode(g), g.changes, g.ground.revision, game.shownZones.length, size);
    if (_of != now || _picture == null) {
      _of = now;
      _picture?.dispose();
      final r = ui.PictureRecorder();
      paint(Canvas(r), size);
      _picture = r.endRecording();
      recordings++;
    }
    return _picture!;
  }

  void dispose() {
    _picture?.dispose();
    _picture = null;
  }
}

class MinimapPainter extends CustomPainter {
  final IslandGame game;
  final ValueNotifier<int> beat;
  final bool calm;
  final MinimapLand? land;
  MinimapPainter(this.game, this.beat, {this.calm = false, this.land}) : super(repaint: beat);

  static const _block = 4;

  /// Occupied cells per 4 x 4 block, 0..1: how closely the island is built up.
  static Map<int, double> density(IslandGrid grid) {
    final out = <int, double>{};
    const n = kGrid ~/ _block;
    for (final p in grid.placements.values) {
      final d = grid.catalog[p.defId];
      if (d == null) continue;
      for (final c in grid.footprint(d, p.x, p.y)) {
        final k = c.y ~/ _block * n + c.x ~/ _block;
        out[k] = math.min(1, (out[k] ?? 0) + 1 / (_block * _block));
      }
    }
    return out;
  }

  /// The coast of the island on the map.
  static Path coastPath(Size s) => Path()..addPolygon([for (final (x, y) in coastLine) Minimap.toMap(x, y, s)], true);

  Path _tile(double x, double y, double n, Size s) => Path()
    ..addPolygon([Minimap.toMap(x, y, s), Minimap.toMap(x + n, y, s), Minimap.toMap(x + n, y + n, s), Minimap.toMap(x, y + n, s)], true);

  void _paintLand(Canvas canvas, Size size) {
    final edge = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    // the rim up to the coast, which nobody builds on
    canvas.drawPath(coastPath(size), Paint()..color = const Color(0xFFEDE7DA));
    for (var zy = 0; zy < kZonesPerSide; zy++) {
      for (var zx = 0; zx < kZonesPerSide; zx++) {
        if (!isLand(zx, zy)) continue; // the sea and the bay are no squares to open
        final open = game.shownZones.contains(zoneId(zx, zy));
        final t = _tile(zx * kZoneCells.toDouble(), zy * kZoneCells.toDouble(), kZoneCells.toDouble(), size);
        canvas
          ..drawPath(t, Paint()..color = open ? const Color(0xFFBFE3B4) : const Color(0xFFDCD5EC))
          ..drawPath(t, edge);
      }
    }
    paintGroundMap(canvas, game.grid.ground, size);
    const n = kGrid ~/ _block;
    density(game.grid).forEach((k, v) {
      canvas.drawPath(_tile(k % n * _block.toDouble(), k ~/ n * _block.toDouble(), _block.toDouble(), size),
          Paint()..color = const Color(0xFF9C84D6).withValues(alpha: 0.18 + 0.55 * v));
    });
    for (final p in game.grid.placements.values) {
      final d = game.catalog[p.defId];
      if (d == null) continue;
      canvas.drawCircle(Minimap.toMap(p.x + d.w / 2, p.y + d.h / 2, size), 1.3 + 0.35 * d.w, Paint()..color = const Color(0xFF7A5FB8));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cache = land;
    if (cache == null) {
      _paintLand(canvas, size);
    } else {
      canvas.drawPicture(cache.of(game, size, _paintLand));
    }

    // what the camera sees
    final v = game.size;
    if (v.x > 0) {
      final corners = [
        for (final c in [Offset.zero, Offset(v.x, 0), Offset(v.x, v.y), Offset(0, v.y)])
          () {
            final (x, y) = game.screenToGrid(c);
            return Minimap.toMap(x, y, size);
          }(),
      ];
      canvas
        ..save()
        ..clipRect(Offset.zero & size)
        ..drawPath(Path()..addPolygon(corners, true), Paint()..color = Colors.white.withValues(alpha: 0.28))
        ..drawPath(
            Path()..addPolygon(corners, true),
            Paint()
              ..color = const Color(0xFF5B4560).withValues(alpha: 0.65)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4)
        ..restore();
    }

    // things that glow: buildings with a harvest
    final pulse = calm ? 1.0 : 0.75 + 0.25 * math.sin(beat.value * 0.9);
    final rim = Paint()..color = Colors.white;
    // harvests are drops, friends are dots: told apart without colour
    void glow(Offset at, Color c, Path Function(Offset, double) shape) {
      canvas
        ..drawCircle(at, 5.2 * pulse, Paint()..color = c.withValues(alpha: 0.35))
        ..drawPath(shape(at, 4.4), rim)
        ..drawPath(shape(at, 3.2), Paint()..color = Color.lerp(c, Lumi.ink, 0.25)!);
    }

    for (final id in game.harvests.keys) {
      final p = game.grid.placements[id], d = p == null ? null : game.catalog[p.defId];
      if (d != null) glow(Minimap.toMap(p!.x + d.w / 2, p.y + d.h / 2, size), resColors[Res.starlight]!, dropMark);
    }
    for (final a in game.actors) {
      final at = Minimap.toMap(a.x, a.y, size);
      canvas
        ..drawCircle(at, 3.7, rim)
        ..drawCircle(at, 2.7, Paint()..color = a.creature.deep);
    }
  }

  static Path dropMark(Offset at, double r) => Path()
    ..moveTo(at.dx, at.dy - r * 1.35)
    ..lineTo(at.dx + r * 0.82, at.dy)
    ..arcToPoint(Offset(at.dx - r * 0.82, at.dy), radius: Radius.circular(r * 0.82), largeArc: true)
    ..close();

  @override
  bool shouldRepaint(covariant MinimapPainter old) => old.game != game || old.calm != calm;
}
