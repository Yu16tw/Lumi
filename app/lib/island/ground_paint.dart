import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart';

import '../core/island.dart';
import 'iso.dart';

/// Paints terrain, terraces, steps, water and paths.
///
/// The pictures (art/pipeline/render_ground.py) are seamless and seen from straight
/// above; a matrix lays them into the diamond, so one draw call covers any number of
/// cells without a joint. Everything that stands still is recorded once per zone and
/// played back; only water, waterfalls and sparkles are drawn anew in each frame.
class GroundPainter {
  GroundPainter(this.load);
  final Future<ui.Image?> Function(String asset) load;

  final Map<String, ui.Image> _images = {};
  final Set<String> _asked = {};
  int _arrived = 0;
  final Map<(int, int, bool), _ZoneArt> _zones = {};
  final Map<(String, bool), ui.ImageShader> _shaders = {};

  static String asset(String name) => 'assets/ground/$name.webp';

  /// Pictures that have been loaded so far.
  int get arrived => _arrived;

  @visibleForTesting
  int get recordedZones => _zones.length;

  ui.Image? image(String name) {
    if (_asked.add(name)) {
      load(asset(name)).then((i) {
        if (i == null) return;
        _images[name] = i;
        _arrived++;
      });
    }
    return _images[name];
  }

  void dispose() {
    for (final z in _zones.values) {
      z.picture.dispose();
    }
    for (final s in _shaders.values) {
      s.dispose();
    }
    for (final i in _images.values) {
      i.dispose();
    }
    _zones.clear();
    _shaders.clear();
    _images.clear();
  }

  // ---------------------------------------------------------------- paints

  static const terrainColor = <Terrain, Color>{
    Terrain.grass: Color(0xFFBCE093), Terrain.cloud: Color(0xFFF3F5FE), Terrain.water: Color(0xFF9ADCEB), Terrain.flowers: Color(0xFFBFE098),
    Terrain.snow: Color(0xFFEEF4FE), Terrain.plaza: Color(0xFFF4D6A6), Terrain.moss: Color(0xFF86B77A),
  };
  static const pathColor = <PathStyle, Color>{
    PathStyle.stone: Color(0xFFF3EADB), PathStyle.cobble: Color(0xFFDAD0DC), PathStyle.boardwalk: Color(0xFFD9AC80), PathStyle.cloudBrick: Color(0xFFFBEAF0),
    PathStyle.stardust: Color(0xFF9B8AD2), PathStyle.moss: Color(0xFFA9BF98), PathStyle.snowPine: Color(0xFFDDE7F3), PathStyle.maple: Color(0xFFE3CDB6),
    PathStyle.sakura: Color(0xFFF3C0CD), PathStyle.glass: Color(0xFFA9C8F6),
  };

  /// Texture pixels to world: +x of the picture runs along +x of the grid.
  static Float64List _lay(double cellPx, {bool turned = false}) {
    const a = kTileW / 2, b = kTileH / 2;
    final u = [a / cellPx, b / cellPx], v = [-a / cellPx, b / cellPx];
    final (p, q) = turned ? (v, u) : (u, v);
    return Float64List.fromList([p[0], p[1], 0, 0, q[0], q[1], 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  }

  Paint _paint(String name, Color plain, ColorFilter? filter, {bool turned = false}) {
    final img = image(name), p = Paint()..colorFilter = filter;
    if (img == null) return p..color = plain;
    return p
      ..shader = _shaders[(name, turned)] ??=
          ui.ImageShader(img, TileMode.repeated, TileMode.repeated, _lay(img.width / 4, turned: turned), filterQuality: FilterQuality.medium);
  }

  Paint terrainPaint(Terrain t, ColorFilter? f) => _paint(t.id, terrainColor[t]!, f);

  // ---------------------------------------------------------------- shapes (grid coordinates)

  /// One cell of a region with rounded outer corners. [m] is the distance to the
  /// border on open sides (negative: the region laps over its neighbours).
  static void addCell(Path out, int x, int y, double m, double r, bool Function(int dx, int dy) same) {
    final l = x + m, t = y + m, rr = x + 1 - m, b = y + 1 - m;
    final up = same(0, -1), right = same(1, 0), down = same(0, 1), left = same(-1, 0);
    const o = 0.012; // laps over connected neighbours, so that no hairline is left
    final x0 = x - o, x1 = x + 1 + o, y0 = y - o, y1 = y + 1 + o;
    var first = true;
    void to(double px, double py) {
      final w = gridToWorld(px, py);
      first ? out.moveTo(w.dx, w.dy) : out.lineTo(w.dx, w.dy);
      first = false;
    }

    void curve(double cx, double cy, double px, double py) {
      final c = gridToWorld(cx, cy), p = gridToWorld(px, py);
      out.quadraticBezierTo(c.dx, c.dy, p.dx, p.dy);
    }

    // corners clockwise: a = side we come from, b = side we go to
    void corner(bool a, bool bb, bool diag, (double, double) c, (double, double) alongA, (double, double) alongB, (double, double) far) {
      // alongA/alongB: unit vectors from the corner towards the border of side a / b
      if (a && bb) {
        if (diag) {
          to(far.$1, far.$2);
        } else {
          final f = math.min(r, 0.16);
          to(c.$1 + alongA.$1 * (f + m), c.$2 + alongA.$2 * (f + m));
          curve(c.$1, c.$2, c.$1 + alongB.$1 * (f + m), c.$2 + alongB.$2 * (f + m));
        }
      } else if (a || bb) {
        to(c.$1, c.$2);
      } else {
        // open on both sides: round, backwards along the two edges
        to(c.$1 - alongB.$1 * r, c.$2 - alongB.$2 * r);
        curve(c.$1, c.$2, c.$1 - alongA.$1 * r, c.$2 - alongA.$2 * r);
      }
    }

    // top left -> top right
    if (up) {
      to(left && same(-1, -1) ? x0 : l, y0);
      to(right && same(1, -1) ? x1 : rr, y0);
    }
    corner(up, right, same(1, -1), (rr, t), (0, -1), (1, 0), (x1, y0));
    if (right) {
      to(x1, up && same(1, -1) ? y0 : t);
      to(x1, down && same(1, 1) ? y1 : b);
    }
    corner(right, down, same(1, 1), (rr, b), (1, 0), (0, 1), (x1, y1));
    if (down) {
      to(right && same(1, 1) ? x1 : rr, y1);
      to(left && same(-1, 1) ? x0 : l, y1);
    }
    corner(down, left, same(-1, 1), (l, b), (0, 1), (-1, 0), (x0, y1));
    if (left) {
      to(x0, down && same(-1, 1) ? y1 : b);
      to(x0, up && same(-1, -1) ? y0 : t);
    }
    corner(left, up, same(-1, -1), (l, t), (-1, 0), (0, -1), (x0, y0));
    out.close();
  }

  static const _pathMargin = 0.13, _pathRound = 0.24;

  /// Outline of one path cell; the sixteen neighbour patterns come out of [addCell].
  static Path pathCell(IslandGround g, int x, int y) {
    final p = g.pathAt(x, y);
    final out = Path();
    if (p != null) addCell(out, x, y, _pathMargin, _pathRound, (dx, dy) => g.pathAt(x + dx, y + dy) == p);
    return out;
  }

  // ---------------------------------------------------------------- recording

  int _hash(int x, int y, [int k = 0]) => ((x * 73856093) ^ (y * 19349663) ^ (k * 83492791)) & 0x7fffffff;

  void _sprite(Canvas c, String name, Offset at, Paint p, {double size = 1, bool mirror = false}) {
    final img = image(name);
    if (img == null) return;
    // the island camera frames one cell: diamond 86 % of the width, its centre at 72 % of the height
    final k = kTileW / (img.width * 0.86) * size;
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(mirror ? -k : k, k)
      ..drawImage(img, Offset(-img.width / 2, -img.height * 0.72), p)
      ..restore();
  }

  static const _order = [Terrain.moss, Terrain.flowers, Terrain.plaza, Terrain.snow, Terrain.cloud, Terrain.water];

  void _terrains(Canvas c, IslandGrid grid, Iterable<math.Point<int>> cells, int level, ColorFilter f) {
    final g = grid.ground;
    for (final t in _order) {
      final area = Path(), bank = Path();
      var any = false;
      for (final p in cells) {
        if (g.terrainAt(p.x, p.y) != t || g.heightAt(p.x, p.y) != level) continue;
        any = true;
        bool same(int dx, int dy) => g.terrainAt(p.x + dx, p.y + dy) == t && g.heightAt(p.x + dx, p.y + dy) == level;
        switch (t) {
          case Terrain.water:
            addCell(bank, p.x, p.y, 0.03, 0.34, same);
            addCell(area, p.x, p.y, 0.10, 0.30, same);
          case Terrain.cloud:
            addCell(area, p.x, p.y, -0.05, 0.36, same);
          default:
            addCell(area, p.x, p.y, -0.02, 0.30, same);
        }
      }
      if (!any) continue;
      switch (t) {
        case Terrain.water:
          // a bank that goes down to the water, deeper on the far side
          c.drawPath(bank, Paint()..colorFilter = f..color = const Color(0xFF9CC98A));
          c.drawPath(area.shift(const Offset(0, -1.5)), Paint()..colorFilter = f..color = const Color(0xFFB59A78));
          c.save();
          c.clipPath(area);
          c.drawPath(area.shift(const Offset(0, 3.5)), terrainPaint(t, f));
          c.restore();
        case Terrain.cloud:
          c.drawPath(area.shift(const Offset(0, 4)), Paint()..colorFilter = f..color = const Color(0x66A9B7DE));
          c.drawPath(area, terrainPaint(t, f));
        case Terrain.plaza:
          c.drawPath(area.shift(const Offset(0, 2.4)), Paint()..colorFilter = f..color = const Color(0xFFC79A66));
          c.drawPath(area, terrainPaint(t, f));
        default:
          c.drawPath(area, terrainPaint(t, f));
      }
    }
  }

  static const _pathRim = <PathStyle, Color>{
    PathStyle.stone: Color(0xFFC9B595), PathStyle.cobble: Color(0xFFA793A8), PathStyle.boardwalk: Color(0xFF8D6448), PathStyle.cloudBrick: Color(0xFFD9B2C2),
    PathStyle.stardust: Color(0xFF6656A8), PathStyle.moss: Color(0xFF6F8F62), PathStyle.snowPine: Color(0xFFA9BAD2), PathStyle.maple: Color(0xFFA9866A),
    PathStyle.sakura: Color(0xFFC98799), PathStyle.glass: Color(0xFF6C8FCB),
  };

  void _path(Canvas c, IslandGround g, int x, int y, ColorFilter f, double glow) {
    final p = g.pathAt(x, y);
    if (p == null) return;
    final shape = pathCell(g, x, y), wet = g.isWater(x, y);
    // over water the planks stand on posts, above their own shadow
    if (wet) c.drawPath(shape.shift(const Offset(0, 9)), Paint()..color = const Color(0x40304A6A));
    c.drawPath(shape.shift(Offset(0, wet ? 4.5 : 2.6)), Paint()..colorFilter = f..color = _pathRim[p]!);
    final m = g.pathMask(x, y);
    // boards lie across the way
    final turned = p == PathStyle.boardwalk && (m & 0xA) != 0 && (m & 0x5) == 0;
    c.drawPath(shape, _paint('path_${p.id}', pathColor[p]!, f, turned: turned));
    if (p.glows && glow > 0) {
      final light = _paint('path_${p.id}_glow', const Color(0x00000000), null);
      // steady on purpose: the light layer is recorded, so it can not flicker
      c.drawPath(shape, light..blendMode = BlendMode.plus..color = Color.fromRGBO(0, 0, 0, math.min(1, glow * 0.6)));
    }
  }

  void _decor(Canvas c, IslandGrid grid, int x, int y, Paint p) {
    final g = grid.ground;
    if (g.pathAt(x, y) != null || grid.occupantAt(x, y) != null) return;
    final h = _hash(x, y), at = gridToWorld(x + 0.25 + (h % 50) / 100, y + 0.25 + (h ~/ 50 % 50) / 100);
    final flip = h & 4096 != 0;
    void put(String n, [double s = 1]) => _sprite(c, n, at, p, size: s * (0.85 + (h % 7) / 20), mirror: flip);
    switch (g.terrainAt(x, y)) {
      case Terrain.grass:
        if (h % 6 == 0) put('tuft', 0.9);
        if (h % 41 == 0) put('bloom_pink', 0.9);
        if (h % 47 == 0) put('stones', 0.8);
      case Terrain.flowers:
        put(const ['bloom_pink', 'bloom_violet', 'bloom_gold'][h % 3]);
      case Terrain.moss:
        if (h % 4 == 0) put('mushrooms');
        if (h % 4 == 1) put('tuft');
        if (h % 9 == 2) put('stones');
      case Terrain.snow:
        if (h % 3 == 0) put('drift');
      case Terrain.cloud:
        // white rim: puffs along the open sides
        for (var s = 0; s < 4; s++) {
          final (dx, dy) = kSides[s];
          if (g.terrainAt(x + dx, y + dy) == Terrain.cloud && g.heightAt(x + dx, y + dy) == g.heightAt(x, y)) continue;
          final k = _hash(x, y, s + 1);
          final along = 0.2 + (k % 60) / 100;
          _sprite(c, k.isEven ? 'puff_a' : 'puff_b', gridToWorld(x + (dx == 0 ? along : (dx > 0 ? 0.98 : 0.02)), y + (dy == 0 ? along : (dy > 0 ? 0.98 : 0.02))), p, size: 0.95 + (k % 5) / 12, mirror: k & 8 != 0);
        }
      case Terrain.water:
        if (h % 5 == 0) put('lily');
        final shore = [for (final d in kSides) if (!g.isWater(x + d.$1, y + d.$2)) d];
        if (shore.isNotEmpty && h % 4 == 1) {
          final d = shore[h % shore.length];
          _sprite(c, 'reeds', gridToWorld(x + 0.5 + d.$1 * 0.36, y + 0.5 + d.$2 * 0.36), p, mirror: flip);
        }
      case Terrain.plaza:
        break;
    }
  }

  static String _faceOf(Terrain t) => switch (t) { Terrain.snow => 'face_snow', Terrain.cloud => 'face_cloud', Terrain.plaza => 'face_stone', _ => 'face_earth' };
  static const _facePlain = {'face_snow': Color(0xFFCBD8EC), 'face_cloud': Color(0xFFEAF0FC), 'face_stone': Color(0xFFEAD0A6), 'face_earth': Color(0xFFC49C7E)};

  Paint _facePaint(String name, int side, ColorFilter f) {
    final img = image(name), p = Paint()..colorFilter = f;
    if (img == null) return p..color = _facePlain[name]!;
    // picture x along the edge, picture y straight down
    final k = 4 / img.width, dir = side == 0 ? -1.0 : 1.0;
    return p
      ..shader = _shaders[(name, side == 0)] ??= ui.ImageShader(img, TileMode.repeated, TileMode.clamp,
          Float64List.fromList([dir * kTileW / 2 * k, kTileH / 2 * k, 0, 0, 0, kRise / img.height, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
          filterQuality: FilterQuality.medium);
  }

  /// The two faces of a high cell that look at the player.
  void _faces(Canvas c, IslandGrid grid, int x, int y, ColorFilter f) {
    final g = grid.ground;
    for (var s = 0; s < 2; s++) {
      final nx = x + kSides[s].$1, ny = y + kSides[s].$2;
      if (g.heightAt(nx, ny) == 1) continue;
      // from the corner of the grid line, so that the picture runs on along the whole side
      final origin = s == 0 ? gridToWorld(x + 1.0, 0) : gridToWorld(0, y + 1.0);
      final u = s == 0 ? y : x;
      Offset at(double t, double down) => Offset((s == 0 ? -1 : 1) * kTileW / 2 * t, kTileH / 2 * t + down);
      final quad = Path()..addPolygon([at(u - 0.01, 0), at(u + 1.01, 0), at(u + 1.01, kRise + 0.5), at(u - 0.01, kRise + 0.5)], true);
      c.save();
      c.translate(origin.dx, origin.dy);
      // contact shadow on the lower ground
      c.drawPath(Path()..addPolygon([at(u + 0.0, 0), at(u + 1.0, 0), at(u + 1.0, 7), at(u + 0.0, 7)], true), Paint()..color = const Color(0x22403060));
      c.translate(0, -kRise);
      if (g.isWater(nx, ny)) {
        final top = at(u + 0.5, 0), foot = at(u + 0.5, kRise);
        c.drawPath(quad, Paint()..colorFilter = f..shader = ui.Gradient.linear(top, foot, const [Color(0xFFBDEBF6), Color(0xFF8CD3E8)]));
      } else {
        c.drawPath(quad, _facePaint(_faceOf(g.terrainAt(x, y)), s, f));
      }
      if (s == 0) c.drawPath(quad, Paint()..color = const Color(0x2E5B4A86)); // the right-hand side lies in lilac shade
      c.restore();
    }
  }

  String _stairsOf(Terrain t) => switch (t) { Terrain.snow => 'stairs_snow', Terrain.cloud => 'stairs_cloud', _ => 'stairs_stone' };

  /// Steps on a low cell. Going up away from the player they are a picture; behind
  /// a terrace only the treads can be seen.
  void _stairs(Canvas c, IslandGrid grid, int x, int y, ColorFilter f) {
    for (var s = 0; s < 4; s++) {
      if (!grid.stairAt(x, y, s)) continue;
      final top = grid.ground.terrainAt(x + kSides[s].$1, y + kSides[s].$2);
      if (s >= 2) {
        _sprite(c, _stairsOf(top), gridToWorld(x + 0.5, y + 0.5), Paint()..colorFilter = f..filterQuality = FilterQuality.medium, mirror: s == 3);
        continue;
      }
      const n = 3;
      for (var k = 0; k < n; k++) {
        final a = 1 - kStairDepth + kStairDepth * k / n, b = 1 - kStairDepth + kStairDepth * (k + 1) / n;
        Offset p(double along, double off) => s == 0 ? gridToWorld(x + along, y + off) : gridToWorld(x + off, y + along);
        final tread = Path()..addPolygon([p(a, 0.12), p(b, 0.12), p(b, 0.88), p(a, 0.88)], true);
        c.drawPath(tread.shift(Offset(0, -kRise * (k + 1) / (n + 1))), Paint()..colorFilter = f..color = Color.lerp(const Color(0xFFE6D8BE), const Color(0xFFFAF2E2), k / (n - 1))!);
      }
    }
  }

  /// Top and faces of one high cell. Also used to cover the feet of whoever stands
  /// behind a terrace.
  void highCell(Canvas c, IslandGrid grid, int x, int y, ColorFilter f, double glow, {bool faces = true}) {
    if (faces) _faces(c, grid, x, y, f);
    c.save();
    c.translate(0, -kRise);
    final t = grid.ground.terrainAt(x, y);
    final cell = Path()..addPolygon([gridToWorld(x - 0.012, y - 0.012), gridToWorld(x + 1.012, y - 0.012), gridToWorld(x + 1.012, y + 1.012), gridToWorld(x - 0.012, y + 1.012)], true);
    c.drawPath(cell, terrainPaint(t == Terrain.water ? Terrain.grass : t, f));
    final g = grid.ground;
    // a bright rim where the ground breaks off towards the player
    final rim = Paint()
      ..color = const Color(0x66FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    if (g.heightAt(x + 1, y) == 0) c.drawLine(gridToWorld(x + 0.98, y + 0.0), gridToWorld(x + 0.98, y + 1.0), rim);
    if (g.heightAt(x, y + 1) == 0) c.drawLine(gridToWorld(x + 0.0, y + 0.98), gridToWorld(x + 1.0, y + 0.98), rim);
    _path(c, g, x, y, f, glow);
    _decor(c, grid, x, y, Paint()..colorFilter = f..filterQuality = FilterQuality.medium);
    c.restore();
  }

  ui.Picture _record(IslandGrid grid, int zx, int zy, bool high, ColorFilter f, double glow, void Function(Canvas c) under) {
    final rec = ui.PictureRecorder(), c = Canvas(rec), g = grid.ground;
    final cells = [
      for (var d = 0; d < 2 * kZoneCells - 1; d++)
        for (var i = math.max(0, d - kZoneCells + 1); i <= math.min(d, kZoneCells - 1); i++) math.Point(zx * kZoneCells + i, zy * kZoneCells + d - i),
    ];
    if (high) {
      for (final p in cells) {
        if (g.heightAt(p.x, p.y) == 1) {
          highCell(c, grid, p.x, p.y, f, glow);
        } else {
          _stairs(c, grid, p.x, p.y, f);
        }
      }
      return rec.endRecording();
    }
    under(c);
    _terrains(c, grid, cells, 0, f);
    for (final p in cells) {
      if (g.heightAt(p.x, p.y) == 0) _path(c, g, p.x, p.y, f, glow);
    }
    final dp = Paint()..colorFilter = f..filterQuality = FilterQuality.medium;
    for (final p in cells) {
      if (g.heightAt(p.x, p.y) == 0) _decor(c, grid, p.x, p.y, dp);
    }
    return rec.endRecording();
  }

  /// Plays the recorded ground of a zone; records it again when something changed.
  void zone(Canvas canvas, IslandGrid grid, int zx, int zy, {required bool high, required Object light, required int buildings, required ColorFilter filter, required double glow, required void Function(Canvas c) under}) {
    final key = (zx, zy, high), was = _zones[key];
    final state = Object.hash(grid.ground.revision, buildings, light, _arrived, identityHashCode(grid));
    if (was != null && was.state == state) {
      canvas.drawPicture(was.picture);
      return;
    }
    final pic = _record(grid, zx, zy, high, filter, glow, under);
    was?.picture.dispose();
    _zones[key] = _ZoneArt(pic, state);
    canvas.drawPicture(pic);
  }

  // ---------------------------------------------------------------- water that moves

  Path? _water;
  Rect _waterBox = Rect.zero;
  int _waterOf = -1;
  Object? _waterGrid;
  List<(int, int, int)> _falls = const [];

  /// Light on the water. Before the terraces are drawn, which may cover it.
  void ripples(Canvas c, IslandGrid grid, double time, double night, {bool calm = false, bool rich = true}) {
    final g = grid.ground;
    if (_waterOf != g.revision || !identical(_waterGrid, grid)) {
      final w = Path(), falls = <(int, int, int)>[];
      for (final e in g.cells.entries) {
        final x = e.key % kGrid, y = e.key ~/ kGrid;
        if (e.value.terrain == Terrain.water) {
          addCell(w, x, y, 0.10, 0.30, (dx, dy) => g.isWater(x + dx, y + dy));
        } else if (e.value.elevation == 1) {
          for (var s = 0; s < 2; s++) {
            if (g.isWater(x + kSides[s].$1, y + kSides[s].$2)) falls.add((x, y, s));
          }
        }
      }
      _water = w;
      _waterBox = w.getBounds();
      _falls = falls;
      _waterOf = g.revision;
      _waterGrid = grid;
    }
    if (!_waterBox.isEmpty && image('ripples') != null) {
      final light = _paint('ripples', const Color(0x00000000), null)..blendMode = BlendMode.plus;
      c.save();
      c.clipPath(_water!);
      final t = calm ? 0.0 : time;
      for (var k = 0; k < (rich ? 2 : 1); k++) {
        // the net of light drifts; two layers against each other never repeat visibly
        final o = Offset((t * (k == 0 ? 3.4 : -2.3)) % 256, (t * (k == 0 ? 1.3 : 1.9)) % 128);
        c.save();
        c.translate(o.dx, o.dy);
        c.drawRect(_waterBox.shift(-o).inflate(4), light..color = Color.fromRGBO(0, 0, 0, (k == 0 ? 0.34 : 0.20) * (1 - 0.45 * night)));
        c.restore();
      }
      c.restore();
    }
  }

  /// Waterfalls down the terraces and stars on the shining paths.
  void falls(Canvas c, IslandGrid grid, ({int x0, int x1, int y0, int y1}) v, double time, double night, {bool calm = false, bool rich = true}) {
    final g = grid.ground;
    for (final (x, y, s) in _falls) {
      if (x < v.x0 || x > v.x1 || y < v.y0 || y > v.y1) continue;
      final a = s == 0 ? gridToWorld(x + 1.0, y.toDouble()) : gridToWorld(x.toDouble(), y + 1.0);
      final dir = Offset((s == 0 ? -1 : 1) * kTileW / 2, kTileH / 2);
      final streak = Paint()..strokeCap = StrokeCap.round;
      final n = rich ? 7 : 4;
      for (var i = 0; i < n; i++) {
        final u = (i + 0.5) / n, h = _hash(x, y, i);
        final p = a + dir * u + const Offset(0, -kRise);
        final k = calm ? 0.4 : (time * (0.9 + (h % 40) / 100) + (h % 100) / 100) % 1;
        final from = kRise * math.max(0.0, k * 1.35 - 0.35), to = kRise * math.min(1.0, k * 1.35);
        c.drawLine(p + Offset(0, from), p + Offset(0, to), streak..color = Color.fromRGBO(255, 255, 255, 0.75 * math.sin(math.pi * k) * (1 - 0.4 * night))..strokeWidth = 1.3 + (h % 3) * 0.5);
      }
      for (var i = 0; i < 3; i++) {
        final b = calm ? 0.5 : 0.5 + 0.5 * math.sin(time * 2.6 + i * 2.1 + x + y);
        c.drawOval(Rect.fromCenter(center: a + dir * ((i + 0.5) / 3) + Offset(0, 2 + b), width: 11 + 4 * b, height: 4.5 + 1.5 * b), Paint()..color = Color.fromRGBO(255, 255, 255, 0.55 * (1 - 0.4 * night)));
      }
    }
    if (night > 0 && rich) {
      for (final e in g.cells.entries) {
        final p = e.value.path;
        if (p == null || !p.glows) continue;
        final x = e.key % kGrid, y = e.key ~/ kGrid;
        if (x < v.x0 || x > v.x1 || y < v.y0 || y > v.y1) continue;
        final h = _hash(x, y);
        final k = calm ? 0.6 : math.sin(time * 0.9 + (h % 628) / 100);
        if (k <= 0) continue;
        final at = gridToWorld(x + 0.25 + (h % 50) / 100, y + 0.25 + (h ~/ 64 % 50) / 100) - Offset(0, e.value.elevation * kRise + 2 + 7 * k);
        c.drawCircle(at, 1.0 + 1.1 * k, Paint()..color = Color.fromRGBO(255, 246, 214, 0.75 * k * night));
      }
    }
  }
}

class _ZoneArt {
  final ui.Picture picture;
  final int state;
  _ZoneArt(this.picture, this.state);
}
