import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart';

import '../core/island.dart';
import '../core/look.dart';
import 'ground_life.dart';
import 'ground_tone.dart';
import 'island_game.dart' show Lighting;
import 'iso.dart';
import 'terrace_paint.dart';
import 'terrace_water.dart';
import 'terrain_edges.dart';

/// Paints terrain, terraces, steps, water and paths.
///
/// The pictures (art/pipeline/render_ground.py) are seamless and seen from straight
/// above; a matrix lays them into the diamond, so one draw call covers any number of
/// cells without a joint. Borders between grounds are soft outlines (terrain_edges).
/// Everything that stands still is recorded once per zone and played back; water,
/// waterfalls, sparkles and the little things that move are drawn in each frame.
class GroundPainter {
  GroundPainter(this.load);
  final Future<ui.Image?> Function(String asset) load;
  final TerraceWater water = TerraceWater();

  final Map<String, ui.Image> _images = {};

  /// Only the painting changes with the look; the ground itself never does.
  IslandLook look = IslandLook.none;
  bool get snowy => look == IslandLook.snowyChristmas;

  /// What a cell looks like. Lawn, moss and flower beds lie under snow.
  Terrain shown(Terrain t) => snowy && (t == Terrain.grass || t == Terrain.moss || t == Terrain.flowers) ? Terrain.snow : t;

  /// The open ground between everything else.
  Paint lawnPaint(Lighting l) => snowy ? terrainPaint(Terrain.snow, creamed(l)) : terrainPaint(Terrain.grass, toned(l, GroundMat.plant));

  /// Decoded size of the ground's textures.
  int get bytes => _images.values.fold(0, (s, i) => s + i.width * i.height * 4);
  final Set<String> _asked = {};
  int _arrived = 0;
  final Map<(int, int, bool), _ZoneArt> _zones = {};
  final Map<int, _ZoneArt> _walls = {};
  Set<String>? _missing;
  final Map<(String, bool), ui.ImageShader> _shaders = {};

  static String asset(String name) => 'assets/ground/$name.webp';

  /// Pictures that have been loaded so far.
  int get arrived => _arrived;

  @visibleForTesting
  int get recordedZones => _zones.length;

  /// How often a zone has been recorded since the start.
  @visibleForTesting
  int recordings = 0;

  ui.Image? image(String name) {
    if (_asked.add(name)) {
      load(asset(name)).then((i) {
        if (i == null) return;
        _images[name] = i;
        _arrived++;
      });
    }
    if (!_images.containsKey(name)) _missing?.add(name);
    return _images[name];
  }

  void dispose() {
    for (final z in [..._zones.values, ..._walls.values]) {
      z.picture.dispose();
    }
    _walls.clear();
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

  /// A thin coat of cream over the snowy lawn: it quiets the blue shadows of
  /// the snow picture, so the open ground reads as soft fresh snow.
  Paint snowVeil(Lighting l) => Paint()
    ..colorFilter = creamed(l)
    ..color = const Color(0x52FFFFFF);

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

  /// How far a border fades outwards, in cells.
  static const _feather = {Terrain.moss: 0.28, Terrain.flowers: 0.28, Terrain.snow: 0.20, Terrain.cloud: 0.09};

  /// The cells of one ground. A lower ground also lies under the higher one next
  /// to it, so that no lawn shows where the two meet.
  Set<math.Point<int>> _area(IslandGround g, Iterable<math.Point<int>> cells, Terrain t, int level) {
    final own = {
      for (final p in cells)
        if (g.terrainAt(p.x, p.y) == t && g.heightAt(p.x, p.y) == level) p,
    };
    if (own.isEmpty || t == Terrain.water) return own;
    final higher = _order.indexOf(t);
    return {
      ...own,
      for (final p in cells)
        if (_order.indexOf(g.terrainAt(p.x, p.y)) > higher &&
            g.heightAt(p.x, p.y) == level &&
            kSides.any((d) => own.contains(math.Point(p.x + d.$1, p.y + d.$2))) &&
            kSides.every((d) => g.terrainAt(p.x + d.$1, p.y + d.$2) != Terrain.grass))
          p,
    };
  }

  static Paint _solid(Color color, ColorFilter f) => Paint()
    ..colorFilter = f
    ..color = color;

  Paint _faded(Terrain t, ColorFilter f, double alpha) {
    final p = terrainPaint(t, f);
    return p..color = p.shader == null ? p.color.withValues(alpha: alpha) : Color.fromRGBO(0, 0, 0, alpha);
  }

  void _terrains(Canvas c, IslandGround g, List<math.Point<int>> cells, int level, Lighting l, {required bool rich}) {
    final plant = toned(l, GroundMat.plant), snow = toned(l, GroundMat.snow), stone = toned(l, GroundMat.rock), wet = toned(l, GroundMat.water);
    for (final t in _order) {
      final area = _area(g, cells, t, level);
      // the lawn is snow already; a player's own snow field keeps its blue white
      if (area.isEmpty || snowy && (t == Terrain.moss || t == Terrain.flowers)) continue;
      final loops = TerrainEdges.loops(area);
      Path grown(double by) => TerrainEdges.trace(loops, grow: by);
      final f = switch (t) { Terrain.snow || Terrain.cloud => snow, Terrain.plaza => stone, Terrain.water => wet, _ => plant };
      switch (t) {
        case Terrain.water:
          // grass bank, wet sand, shallows and the deep: four rings around one shape
          if (snowy) {
            if (rich) c.drawPath(grown(0.14), _faded(Terrain.snow, creamed(l), 0.6));
            c.drawPath(grown(0.05), terrainPaint(Terrain.snow, creamed(l)));
          } else {
            if (rich) c.drawPath(grown(0.12), _solid(const Color(0x809CC98A), plant));
            c.drawPath(grown(0.04), _solid(const Color(0xFF9CC98A), plant));
          }
          c.drawPath(grown(-0.04), _solid(const Color(0xFFD8C49A), stone));
          final pool = grown(-0.11);
          c.drawPath(pool.shift(const Offset(0, -1.5)), _solid(const Color(0xFFB59A78), stone));
          c.save();
          c.clipPath(pool);
          c.drawPath(pool.shift(const Offset(0, 3.5)), terrainPaint(t, f));
          if (rich) {
            c.drawPath(grown(-0.11), Paint()
              ..color = const Color(0x55FFF4E8)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 7);
          }
          c.drawPath(grown(-0.34), _solid(const Color(0x2E3F88C0), f));
          c.restore();
        case Terrain.plaza:
          final shape = grown(-0.02);
          c.drawPath(shape.shift(const Offset(0, 2.4)), _solid(const Color(0xFFC79A66), f));
          c.drawPath(shape, terrainPaint(t, f));
        default:
          final soft = _feather[t]!;
          if (t == Terrain.cloud) c.drawPath(grown(-0.02).shift(const Offset(0, 4)), _solid(const Color(0x66A9B7DE), f));
          if (rich) {
            c.drawPath(grown(soft), _faded(t, f, 0.28));
            c.drawPath(grown(soft / 2), _faded(t, f, 0.55));
          }
          c.drawPath(grown(-0.02), terrainPaint(t, f));
      }
    }
  }

  static const _pathRim = <PathStyle, Color>{
    PathStyle.stone: Color(0xFFC9B595), PathStyle.cobble: Color(0xFFA793A8), PathStyle.boardwalk: Color(0xFF8D6448), PathStyle.cloudBrick: Color(0xFFD9B2C2),
    PathStyle.stardust: Color(0xFF6656A8), PathStyle.moss: Color(0xFF6F8F62), PathStyle.snowPine: Color(0xFFA9BAD2), PathStyle.maple: Color(0xFFA9866A),
    PathStyle.sakura: Color(0xFFC98799), PathStyle.glass: Color(0xFF6C8FCB),
  };

  static GroundMat _matOf(PathStyle p) => switch (p) {
        PathStyle.boardwalk => GroundMat.wood,
        PathStyle.moss => GroundMat.plant,
        PathStyle.snowPine || PathStyle.cloudBrick || PathStyle.sakura => GroundMat.snow,
        PathStyle.stardust || PathStyle.glass => GroundMat.water,
        _ => GroundMat.rock,
      };

  void _path(Canvas c, IslandGround g, int x, int y, Lighting l) {
    final p = g.pathAt(x, y);
    if (p == null) return;
    final shape = pathCell(g, x, y), wet = g.isWater(x, y), f = toned(l, _matOf(p));
    // over water the planks stand on posts, above their own shadow
    if (wet) c.drawPath(shape.shift(const Offset(0, 9)), Paint()..color = const Color(0x40304A6A));
    c.drawPath(shape.shift(Offset(0, wet ? 4.5 : 2.6)), _solid(_pathRim[p]!, f));
    final m = g.pathMask(x, y);
    // boards lie across the way
    final turned = p == PathStyle.boardwalk && (m & 0xA) != 0 && (m & 0x5) == 0;
    c.drawPath(shape, _paint('path_${p.id}', pathColor[p]!, f, turned: turned));
    if (p.glows && l.glow > 0) {
      final light = _paint('path_${p.id}_glow', const Color(0x00000000), null);
      // steady on purpose: the light layer is recorded, so it can not flicker
      c.drawPath(shape, light..blendMode = BlendMode.plus..color = Color.fromRGBO(0, 0, 0, math.min(1, l.glow * 0.6)));
    }
  }

  /// Small things of one cell. Flat ones are drawn; with [moving] the ones that
  /// sway are handed over to be drawn in each frame instead.
  void _decor(Canvas c, IslandGrid grid, int x, int y, Lighting l, {List<GroundItem>? moving}) {
    final g = grid.ground;
    if (g.pathAt(x, y) != null || grid.occupantAt(x, y) != null) return;
    final h = _hash(x, y), at = gridToWorld(x + 0.25 + (h % 50) / 100, y + 0.25 + (h ~/ 50 % 50) / 100);
    final flip = h & 4096 != 0;
    Paint paint(GroundMat m) => Paint()
      ..colorFilter = toned(l, m)
      ..filterQuality = FilterQuality.medium;
    void put(String n, [double s = 1, GroundMat m = GroundMat.plant]) => _sprite(c, n, at, paint(m), size: s * (0.85 + (h % 7) / 20), mirror: flip);
    void item(GroundItemKind kind, String n, double s, Offset where, GroundMat m) {
      final size = s * (0.85 + (h % 7) / 20);
      if (moving == null) {
        _sprite(c, n, where, paint(m), size: size, mirror: flip);
      } else {
        image(n);
        moving.add(GroundItem(kind, n, where, size));
      }
    }

    const blooms = ['bloom_pink', 'bloom_violet', 'bloom_gold'];
    bool near(Terrain t) => kSides.any((d) => g.terrainAt(x + d.$1, y + d.$2) == t && g.heightAt(x + d.$1, y + d.$2) == g.heightAt(x, y));
    // under snow most plants are asleep: [kept] of ten still look out
    bool peeks(int kept) => !snowy || (h >> 7) % 10 < kept;
    Paint cream() => Paint()
      ..colorFilter = creamed(l)
      ..filterQuality = FilterQuality.medium;
    void drift(double s) {
      if (!snowy) return put('drift', s, GroundMat.snow);
      _sprite(c, 'drift', at, cream(), size: s * (0.85 + (h % 7) / 20), mirror: flip);
    }

    switch (g.terrainAt(x, y)) {
      case Terrain.grass:
        // what grows or lies next door spills over the border
        if (h % 3 == 0 && near(Terrain.flowers) && peeks(4)) item(GroundItemKind.flower, blooms[h ~/ 3 % 3], 0.75, at, GroundMat.plant);
        if (h % 4 == 1 && near(Terrain.snow)) drift(0.45);
        if (h % 4 == 2 && near(Terrain.moss) && peeks(3)) put('mushrooms', 0.55);
        if (h % 6 == 0) peeks(3) ? put('tuft', 0.9) : drift(0.7);
        if (h % 41 == 0 && peeks(4)) item(GroundItemKind.flower, 'bloom_pink', 0.9, at, GroundMat.plant);
        if (h % 47 == 0) put('stones', 0.8, GroundMat.rock);
      case Terrain.flowers:
        // flowers peeping out of the snow: the player still finds their beds
        peeks(4) ? item(GroundItemKind.flower, blooms[h % 3], 1, at, GroundMat.plant) : drift(0.55);
      case Terrain.moss:
        if (h % 4 == 0) put('mushrooms');
        if (h % 4 == 1) peeks(3) ? put('tuft') : drift(0.8);
        if (h % 9 == 2) put('stones', 1, GroundMat.rock);
      case Terrain.snow:
        if (h % 3 == 0) put('drift', 1, GroundMat.snow);
      case Terrain.cloud:
        // white rim: puffs along the open sides
        for (var s = 0; s < 4; s++) {
          final (dx, dy) = kSides[s];
          if (g.terrainAt(x + dx, y + dy) == Terrain.cloud && g.heightAt(x + dx, y + dy) == g.heightAt(x, y)) continue;
          final k = _hash(x, y, s + 1);
          final along = 0.2 + (k % 60) / 100;
          item(GroundItemKind.puff, k.isEven ? 'puff_a' : 'puff_b', 0.95 + (k % 5) / 12, gridToWorld(x + (dx == 0 ? along : (dx > 0 ? 0.98 : 0.02)), y + (dy == 0 ? along : (dy > 0 ? 0.98 : 0.02))), GroundMat.snow);
        }
      case Terrain.water:
        if (h % 5 == 0) item(GroundItemKind.lily, 'lily', 1, at, GroundMat.plant);
        final shore = [for (final d in kSides) if (!g.isWater(x + d.$1, y + d.$2)) d];
        if (shore.isNotEmpty && h % 4 == 1) {
          final d = shore[h % shore.length];
          _sprite(c, 'reeds', gridToWorld(x + 0.5 + d.$1 * 0.36, y + 0.5 + d.$2 * 0.36), paint(GroundMat.plant), mirror: flip);
        }
        // pebbles on the bank
        if (shore.isNotEmpty && h % 3 == 0) {
          final d = shore[h ~/ 5 % shore.length];
          _sprite(c, 'stones', gridToWorld(x + 0.5 + d.$1 * 0.5 + (h % 5 - 2) / 12, y + 0.5 + d.$2 * 0.5 + (h % 7 - 3) / 16), paint(GroundMat.rock), size: 0.5, mirror: flip);
        }
      case Terrain.plaza:
        // tufts in the cracks along the edge
        if (h % 3 == 0 && near(Terrain.grass) && peeks(3)) put('tuft', 0.4);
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
  void _faces(Canvas c, IslandGrid grid, int x, int y, Lighting l, {required bool rich}) {
    final g = grid.ground, f = toned(l, GroundMat.rock);
    for (var s = 0; s < 2; s++) {
      final nx = x + kSides[s].$1, ny = y + kSides[s].$2;
      if (g.heightAt(nx, ny) == 1) continue;
      // from the corner of the grid line, so that the picture runs on along the whole side
      final origin = s == 0 ? gridToWorld(x + 1.0, 0) : gridToWorld(0, y + 1.0);
      final u = s == 0 ? y : x;
      Offset at(double t, double down) => Offset((s == 0 ? -1 : 1) * kTileW / 2 * t, kTileH / 2 * t + down);
      final quad = Path()..addPolygon([at(u - 0.01, 0), at(u + 1.01, 0), at(u + 1.01, kRise + 0.5), at(u - 0.01, kRise + 0.5)], true);
      c.save();
      c.translate(origin.dx, origin.dy - kRise);
      final t = g.terrainAt(x, y);
      c.drawPath(quad, _facePaint(_faceOf(shown(t)), s, shown(t) == t ? f : creamed(l)));
      TerraceLook.layers(c, quad, at(u + 0.5, 0), l, wet: g.isWater(nx, ny));
      if (s == 0) c.drawPath(quad, Paint()..color = shade(l, 0.18)); // the right-hand side lies in lilac shade
      c.restore();
      if (rich && !snowy) TerraceLook.vine(c, grid, x, y, s, toned(l, GroundMat.plant));
    }
  }

  String _stairsOf(Terrain t) => switch (t) { Terrain.snow => 'stairs_snow', Terrain.cloud => 'stairs_cloud', _ => 'stairs_stone' };

  /// Steps on a low cell. Going up away from the player they are a picture; behind
  /// a terrace only the treads can be seen.
  void _stairs(Canvas c, IslandGrid grid, int x, int y, Lighting l) {
    final f = toned(l, GroundMat.rock);
    for (var s = 0; s < 4; s++) {
      if (!grid.stairAt(x, y, s)) continue;
      final top = grid.ground.terrainAt(x + kSides[s].$1, y + kSides[s].$2);
      if (s >= 2) {
        _sprite(c, _stairsOf(shown(top)), gridToWorld(x + 0.5, y + 0.5), Paint()..colorFilter = shown(top) == top ? f : creamed(l)..filterQuality = FilterQuality.medium, mirror: s == 3);
        continue;
      }
      const n = 3;
      for (var k = 0; k < n; k++) {
        final a = 1 - kStairDepth + kStairDepth * k / n, b = 1 - kStairDepth + kStairDepth * (k + 1) / n;
        Offset p(double along, double off) => s == 0 ? gridToWorld(x + along, y + off) : gridToWorld(x + off, y + along);
        final tread = Path()..addPolygon([p(a, 0.12), p(b, 0.12), p(b, 0.88), p(a, 0.88)], true);
        c.drawPath(tread.shift(Offset(0, -kRise * (k + 1) / (n + 1))), _solid(Color.lerp(const Color(0xFFE6D8BE), const Color(0xFFFAF2E2), k / (n - 1))!, f));
      }
    }
  }

  /// Top and faces of one high cell.
  void highCell(Canvas c, IslandGrid grid, int x, int y, Lighting l, {required bool rich, bool far = false}) {
    final g = grid.ground;
    _faces(c, grid, x, y, l, rich: rich && !far);
    c.save();
    c.translate(0, -kRise);
    bool high(int dx, int dy) => g.heightAt(x + dx, y + dy) == 1;
    // the far corner is round; the sides towards the player stay straight, so that they sit on the wall
    final top = Path();
    addCell(top, x, y, -0.012, 0.30, (dx, dy) => dx > 0 || dy > 0 || high(dx, dy));
    c.save();
    c.clipPath(top);
    final t = g.terrainAt(x, y);
    c.drawPaint(lawnPaint(l));
    if (snowy) c.drawPaint(snowVeil(l));
    if (t != Terrain.water) {
      final around = [
        for (var j = -2; j <= 2; j++)
          for (var i = -2; i <= 2; i++) math.Point(x + i, y + j),
      ];
      _terrains(c, g, around, 1, l, rich: rich);
    }
    c.restore();
    // a bright rim where the ground breaks off towards the player
    final rim = Paint()
      ..color = const Color(0x66FFFFFF)
      ..colorFilter = toned(l, GroundMat.rock)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    if (g.heightAt(x + 1, y) == 0) c.drawLine(gridToWorld(x + 0.98, y + 0.0), gridToWorld(x + 0.98, y + 1.0), rim);
    if (g.heightAt(x, y + 1) == 0) c.drawLine(gridToWorld(x + 0.0, y + 0.98), gridToWorld(x + 1.0, y + 0.98), rim);
    _path(c, g, x, y, l);
    _decor(c, grid, x, y, l);
    c.restore();
    if (far) return;
    for (var s = 0; s < 2; s++) {
      if (g.heightAt(x + kSides[s].$1, y + kSides[s].$2) == 0) {
        final f = shown(t) != t ? creamed(l) : toned(l, t == Terrain.snow || t == Terrain.cloud ? GroundMat.snow : GroundMat.plant);
        TerraceLook.drape(c, grid, x, y, s, f, as: shown(t));
      }
    }
  }

  /// Draws a high cell once more, to cover the feet of whoever stands behind the
  /// terrace. It looks exactly as in the recorded picture: no second shadow, and
  /// the water that falls over its edge is drawn again.
  void redrawHigh(Canvas canvas, IslandGrid grid, int x, int y, Lighting l, {required bool rich, required bool far, required double time, required bool calm}) {
    final key = IslandGrid.cellIndex(x, y), zx = x ~/ kZoneCells, zy = y ~/ kZoneCells;
    final state = Object.hash(grid.ground.zoneRevision(zx, zy), grid.changes, l.r, l.g, l.b, l.glow, l.grade, identityHashCode(grid), rich, far, look);
    var was = _walls[key];
    if (was == null || was.state != state || was.stale(_images)) {
      was?.picture.dispose();
      was = _walls[key] = _keep(state, (c, art) => highCell(c, grid, x, y, l, rich: rich, far: far));
    }
    canvas.drawPicture(was.picture);
    for (final r in _falls) {
      if (r.line != (r.side == 0 ? x : y)) continue;
      final i = (r.side == 0 ? y : x) - r.from;
      if (i >= 0 && i < r.length) water.draw(canvas, r, l, time, rich: rich, far: far, calm: calm, onlyCell: i);
    }
  }

  _ZoneArt _keep(int state, void Function(Canvas c, _ZoneArt art) draw) {
    final rec = ui.PictureRecorder(), c = Canvas(rec), art = _ZoneArt(state);
    final outer = _missing;
    _missing = art.missing;
    draw(c, art);
    _missing = outer;
    return art..picture = rec.endRecording();
  }

  _ZoneArt _record(IslandGrid grid, int zx, int zy, bool high, int state, Lighting l, bool rich, bool far, void Function(Canvas c) under) => _keep(state, (c, art) {
        final g = grid.ground;
        final cells = [
          for (var d = 0; d < 2 * kZoneCells - 1; d++)
            for (var i = math.max(0, d - kZoneCells + 1); i <= math.min(d, kZoneCells - 1); i++) math.Point(zx * kZoneCells + i, zy * kZoneCells + d - i),
        ];
        recordings++;
        if (high) {
          for (final p in cells) {
            if (g.heightAt(p.x, p.y) == 1) {
              highCell(c, grid, p.x, p.y, l, rich: rich, far: far);
            } else {
              _stairs(c, grid, p.x, p.y, l);
            }
          }
          return;
        }
        final x0 = zx * kZoneCells, y0 = zy * kZoneCells, x1 = x0 + kZoneCells, y1 = y0 + kZoneCells;
        // one ring and a half more than the zone, so that borders run on into the next
        final wide = [
          for (var y = y0 - 2; y < y1 + 2; y++)
            for (var x = x0 - 2; x < x1 + 2; x++) math.Point(x, y),
        ];
        const o = 0.012;
        c.save();
        c.clipPath(Path()..addPolygon([gridToWorld(x0 - o, y0 - o), gridToWorld(x1 + o, y0 - o), gridToWorld(x1 + o, y1 + o), gridToWorld(x0 - o, y1 + o)], true));
        under(c);
        _terrains(c, g, wide, 0, l, rich: rich);
        for (final p in cells) {
          if (g.heightAt(p.x, p.y) == 0) TerraceLook.contactShadow(c, grid, p.x, p.y, l, rich: rich);
        }
        c.restore();
        for (final p in cells) {
          if (g.heightAt(p.x, p.y) == 0) _path(c, g, p.x, p.y, l);
        }
        for (final p in cells) {
          if (g.heightAt(p.x, p.y) == 0) _decor(c, grid, p.x, p.y, l, moving: art.items);
        }
        final pool = {
          for (final p in wide)
            if (g.terrainAt(p.x, p.y) == Terrain.water) p,
        };
        if (pool.isNotEmpty) {
          art.water = Path.combine(PathOperation.intersect, TerrainEdges.path(pool, grow: -0.11),
              Path()..addPolygon([gridToWorld(x0.toDouble(), y0.toDouble()), gridToWorld(x1.toDouble(), y0.toDouble()), gridToWorld(x1.toDouble(), y1.toDouble()), gridToWorld(x0.toDouble(), y1.toDouble())], true));
        }
      });

  /// Plays the recorded ground of a zone; records it again when something in or
  /// next to it changed. Returns the small things that move.
  List<GroundItem> zone(Canvas canvas, IslandGrid grid, int zx, int zy, {required bool high, required Lighting light, required int buildings, required bool rich, bool far = false, required void Function(Canvas c) under}) {
    final key = (zx, zy, high);
    var was = _zones[key];
    final state = Object.hash(grid.ground.zoneRevision(zx, zy), buildings, light.r, light.g, light.b, light.glow, light.grade, identityHashCode(grid), rich, far, look);
    if (was == null || was.state != state || was.stale(_images)) {
      final art = _record(grid, zx, zy, high, state, light, rich, far, under);
      was?.picture.dispose();
      was = _zones[key] = art;
    }
    canvas.drawPicture(was.picture);
    return was.items;
  }

  // ---------------------------------------------------------------- water that moves

  int _waterOf = -1;
  Object? _waterGrid;
  List<TerraceRun> _falls = const [];

  /// Cells of the paths that twinkle at night.
  List<(int, int, int)> _glowing = const [];

  @visibleForTesting
  List<TerraceRun> get terraceFalls => _falls;

  void _findFalls(IslandGrid grid) {
    final g = grid.ground;
    if (_waterOf == g.revision && identical(_waterGrid, grid)) return;
    _falls = TerraceRun.of(g);
    _glowing = [
      for (final e in g.cells.entries)
        if (e.value.path?.glows ?? false) (e.key % kGrid, e.key ~/ kGrid, e.value.elevation),
    ];
    _waterOf = g.revision;
    _waterGrid = grid;
  }

  /// Light on the water of the zones in view. Before the terraces are drawn,
  /// which may cover it.
  void ripples(Canvas c, IslandGrid grid, Iterable<(int, int)> zones, double time, Lighting l, {bool calm = false, bool rich = true}) {
    _findFalls(grid);
    Paint? light;
    final t = calm ? 0.0 : time;
    for (final (zx, zy) in zones) {
      final pool = _zones[(zx, zy, false)]?.water;
      if (pool == null || image('ripples') == null) continue;
      light ??= _paint('ripples', const Color(0x00000000), toned(l, GroundMat.water))..blendMode = BlendMode.plus;
      c.save();
      c.clipPath(pool);
      final box = pool.getBounds();
      for (var k = 0; k < (rich ? 2 : 1); k++) {
        // the net of light drifts; two layers against each other never repeat visibly
        final o = Offset((t * (k == 0 ? 3.4 : -2.3)) % 256, (t * (k == 0 ? 1.3 : 1.9)) % 128);
        c.save();
        c.translate(o.dx, o.dy);
        c.drawRect(box.shift(-o).inflate(4), light..color = Color.fromRGBO(0, 0, 0, (k == 0 ? 0.34 : 0.20) * (1 - 0.45 * l.night)));
        c.restore();
      }
      c.restore();
    }
  }

  /// Waterfalls down the terraces and stars on the shining paths.
  void falls(Canvas c, IslandGrid grid, ({int x0, int x1, int y0, int y1}) v, double time, Lighting l, {bool calm = false, bool rich = true, bool far = false}) {
    final night = l.night;
    _findFalls(grid);
    for (final r in _falls) {
      final a = r.cell(0), b = r.cell(r.length - 1);
      if (b.x < v.x0 || a.x > v.x1 || b.y < v.y0 || a.y > v.y1) continue;
      water.draw(c, r, l, time, rich: rich, far: far, calm: calm);
    }
    if (night > 0 && rich) {
      for (final (x, y, elevation) in _glowing) {
        if (x < v.x0 || x > v.x1 || y < v.y0 || y > v.y1) continue;
        final h = _hash(x, y);
        final k = calm ? 0.6 : math.sin(time * 0.9 + (h % 628) / 100);
        if (k <= 0) continue;
        final at = gridToWorld(x + 0.25 + (h % 50) / 100, y + 0.25 + (h ~/ 64 % 50) / 100) - Offset(0, elevation * kRise + 2 + 7 * k);
        c.drawCircle(at, 1.0 + 1.1 * k, Paint()..color = Color.fromRGBO(255, 246, 214, 0.75 * k * night));
      }
    }
  }
}

class _ZoneArt {
  late final ui.Picture picture;
  final int state;
  final List<GroundItem> items = [];

  /// Where the open water of the zone is, for the light that plays on it.
  Path? water;

  /// Pictures that were not there yet when it was recorded.
  final Set<String> missing = {};
  _ZoneArt(this.state);

  bool stale(Map<String, ui.Image> have) => missing.any(have.containsKey);
}
