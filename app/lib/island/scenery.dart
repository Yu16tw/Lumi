import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart';

import '../core/ground.dart';
import '../core/land.dart';
import 'contact_shadow.dart';
import 'garland.dart';
import 'ground_paint.dart';
import 'iso.dart';
import 'loops.dart';

/// Everything around the squares of the island: the wild rim, the cliffs with their
/// waterfalls, mountains above the clouds, floating rocks and drifting clouds.
/// All of it can be seen from the first minute; none of it can be built on.
///
/// The shape never changes, so positions are worked out once. Rim, trees and cliffs
/// are recorded; only water, mist, clouds and rocks move.
class Scenery {
  Scenery(this.load, this.ground);
  final Future<ui.Image?> Function(String asset) load;
  final GroundPainter ground;

  static final Shore shore = Shore._();

  final Map<String, ui.Image> _images = {};
  final Set<String> _asked = {};
  int _arrived = 0;
  /// The rim is recorded in pieces, so that a frame replays only what it shows.
  final Map<int, ui.Picture> _rim = {};
  Object? _rimOf;
  ui.Image? _puff;
  final List<(Rect, ui.Vertices)> _rock = [];
  ui.ImageShader? _rockShader;

  @visibleForTesting
  int get loaded => _images.length;

  static const names = ['cliff', 'peak_a', 'peak_b', 'peak_c', 'rock_a', 'rock_b', 'rock_c', 'rock_d', 'green', 'pink', 'gold', 'pine', 'shrub', 'boulder', 'cloud_a', 'cloud_b'];
  /// 'snow:pine' is the snow that lies on the picture 'pine' in the 雪絨 look.
  static String asset(String name) =>
      name.startsWith('snow:') ? 'assets/snow/scenery_${name.substring(5)}.webp' : 'assets/scenery/$name.webp';

  /// The snow on a picture, over exactly the place the picture was drawn.
  void _snowOn(Canvas c, String name, Offset foot, double width, Paint p, {required double footAt, required bool flip}) {
    if (name.startsWith('cloud') || name.startsWith('peak')) return;
    _sprite(c, 'snow:$name', foot, width, p, footAt: footAt, flip: flip);
  }

  /// Under snow the leafy and golden trees are pines; the pink ones stay, as a
  /// touch of colour. Nothing moves.
  static String dressed(String name, {required bool snowy}) => snowy && (name == 'green' || name == 'gold') ? 'pine' : name;

  final Lights lights = Lights();
  List<ShoreProp> _lit = const [];

  @visibleForTesting
  int get litTrees => _lit.length;

  /// The pines in view that are closest to the middle of the screen.
  void _chooseTrees(Rect view, Offset cam, int most) {
    final pines = [for (final p in shore.props) if (dressed(p.name, snowy: true) == 'pine' && p.box.overlaps(view)) p];
    pines.sort((a, b) => (a.at - cam).distanceSquared.compareTo((b.at - cam).distanceSquared));
    _lit = pines.length > most ? pines.sublist(0, most) : pines;
  }

  void _lightTrees(Canvas c, {required bool front, required double time, required bool calm, required double night}) {
    final pine = image('pine');
    if (pine == null) return;
    var n = 0;
    for (final p in _lit) {
      if (p.front != front) continue;
      final h = p.width * pine.height / pine.width;
      for (final swag in kPineSwags) {
        for (final u in swag) {
          final at = p.at + Offset((u.dx - 0.5) * p.width * (p.flip ? -1 : 1), (u.dy - propFoot('pine')) * h);
          lights.add(at, p.width * 0.021, n++ + p.at.dx.toInt(), time, calm: calm);
        }
      }
    }
    lights.draw(c, night);
  }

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
    _dropRim();
    _puff?.dispose();
    _puff = null;
    _rockShader?.dispose();
    for (final (_, v) in _rock) {
      v.dispose();
    }
    for (final i in _images.values) {
      i.dispose();
    }
    lights.dispose();
    _images.clear();
    _rock.clear();
  }

  void _sprite(Canvas c, String name, Offset foot, double width, Paint p, {double footAt = 0.86, bool flip = false}) {
    final i = image(name);
    if (i == null) return;
    final h = width * i.height / i.width;
    final r = Rect.fromLTWH(-width / 2, -h * footAt, width, h);
    c.save();
    c.translate(foot.dx, foot.dy);
    if (flip) c.scale(-1, 1);
    c.drawImageRect(i, Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()), r, p);
    c.restore();
  }

  /// Mountains, clouds behind the island, cliffs, falls and the rim. [view] is the
  /// visible part of the world, [cam] its middle.
  void behind(Canvas c, Rect view, Offset cam, SceneLight l, double time, {required bool rich, required bool calm, ui.FragmentProgram? water, required ShaderPool shaders, bool inland = false}) {
    // [inland]: the rim below covers the whole view, and with it all of this
    if (!inland) {
      // the further away, the more of the air's colour lies over it
      final far = Paint()..filterQuality = FilterQuality.medium;
      final ranges = <double, ColorFilter>{};
      for (final p in shore.peaks) {
        final at = p.at + (cam - shore.bounds.center) * (1 - p.near);
        final r = Rect.fromCenter(center: at - Offset(0, p.width * 0.3), width: p.width, height: p.width);
        if (!r.overlaps(view)) continue;
        far.colorFilter = ranges[p.near] ??= l.hazed(p.near < 0.85 ? 0.30 : 0.40);
        _sprite(c, p.name, at, p.width, far..color = Color.fromRGBO(0, 0, 0, p.alpha), footAt: 0.80, flip: p.flip);
      }
      for (final f in shore.rocks) {
        if (f.front || !Rect.fromCircle(center: f.at, radius: f.width).overlaps(view)) continue;
        _rockAt(c, f, l, time, calm, mist: 0.22);
      }
      _clouds(c, view, l, time, front: false, calm: calm, rich: rich);
      _cliffs(c, view, l);
      for (final (i, f) in shore.falls.indexed) {
        if (f.box.overlaps(view)) _fall(c, f, i, l, time, calm: calm, rich: rich, water: water, shaders: shaders);
      }
    }
    final key = (l.key, _arrived, ground.arrived);
    if (_rimOf != key) {
      _rimOf = key;
      _dropRim();
    }
    for (final (i, tile) in shore.tiles.indexed) {
      if (!tile.overlaps(view)) continue;
      c.drawPicture(_rim[i] ??= _record(tile, l));
    }
    if (l.snow != null) {
      _chooseTrees(view, cam, rich ? kLitTrees : kLitTreesLight);
      _lightTrees(c, front: false, time: time, calm: calm, night: l.night);
    } else {
      _lit = const [];
    }
  }

  ui.Picture _record(Rect tile, SceneLight l) {
    final r = ui.PictureRecorder(), c = Canvas(r);
    // hard edges on whole numbers: the pieces meet without a seam or an overlap
    c.clipRect(tile, doAntiAlias: false);
    _paintRim(c, l);
    return r.endRecording();
  }

  void _dropRim() {
    for (final p in _rim.values) {
      p.dispose();
    }
    _rim.clear();
  }

  @visibleForTesting
  int get rimPieces => _rim.length;

  /// Trees and stones on the near side, rocks and clouds that float in front.
  void before(Canvas c, Rect view, SceneLight l, double time, {required bool rich, required bool calm}) {
    // drawn one by one, so that only the visible ones cost something; the list is
    // sorted from back to front
    for (final p in shore.props) {
      if (p.front && p.box.overlaps(view)) _prop(c, p, l);
    }
    if (l.snow != null) _lightTrees(c, front: true, time: time, calm: calm, night: l.night);
    for (final f in shore.rocks) {
      if (!f.front || !Rect.fromCircle(center: f.at, radius: f.width).overlaps(view)) continue;
      _rockAt(c, f, l, time, calm);
    }
    _clouds(c, view, l, time, front: true, calm: calm, rich: rich);
  }

  void _rockAt(Canvas c, FloatingRock f, SceneLight l, double time, bool calm, {double mist = 0}) {
    final bob = calm ? 0.0 : 7 * math.sin(time * 0.55 + f.phase);
    final paint = Paint()
      ..colorFilter = mist == 0 ? l.filter : l.hazed(mist)
      ..filterQuality = FilterQuality.medium;
    _sprite(c, f.name, f.at + Offset(0, bob), f.width, paint, footAt: 0.45, flip: f.flip);
    if (l.snow != null) _snowOn(c, f.name, f.at + Offset(0, bob), f.width, paint, footAt: 0.45, flip: f.flip);
  }

  void _clouds(Canvas c, Rect view, SceneLight l, double time, {required bool front, required bool calm, required bool rich}) {
    final t = calm ? 0.0 : time;
    final air = front ? l.filter : l.hazed(0.22);
    for (final (i, k) in shore.clouds.indexed) {
      if (k.front != front || (!rich && i % 3 == 2)) continue;
      final at = k.at + Offset(k.reach * math.sin(t * k.speed + k.phase), 5 * math.sin(t * 0.23 + k.phase * 3));
      if (!Rect.fromCenter(center: at, width: k.width, height: k.width).overlaps(view)) continue;
      _sprite(c, k.name, at, k.width, Paint()
        ..colorFilter = air
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, k.alpha), footAt: 0.6, flip: k.flip);
    }
  }

  /// Height in its picture at which a tree or stone stands on the ground,
  /// measured from the pictures: trunks end at 0.81, a shrub spreads from 0.80
  /// and a stone from 0.84.
  static double propFoot(String name) => switch (name) {
        'shrub' => 0.80,
        'boulder' => 0.84,
        _ => 0.81,
      };

  void _prop(Canvas c, ShoreProp p, SceneLight l) {
    ContactShadow.prop(c, p.at, p.width, l.shade, l.shadeStrength);
    final name = dressed(p.name, snowy: l.snow != null), footAt = propFoot(name);
    final paint = Paint()
      ..colorFilter = l.filter
      ..filterQuality = FilterQuality.medium;
    _sprite(c, name, p.at, p.width, paint, footAt: footAt, flip: p.flip);
    if (l.snow != null) _snowOn(c, name, p.at, p.width, paint, footAt: footAt, flip: p.flip);
  }

  void _paintRim(Canvas c, SceneLight l) {
    final coast = Path()..addPolygon(shore.line, true);
    final snow = l.snow;
    Paint wild() => snow == null ? ground.terrainPaint(Terrain.grass, l.filter) : ground.terrainPaint(Terrain.snow, snow);
    c.drawPath(coast, wild());
    c.save();
    c.clipPath(coast);
    // wilder and darker than the lawn, with a stony edge
    c.drawPath(coast, Paint()
      ..colorFilter = l.filter
      ..color = snow == null ? const Color(0x2E4E8A54) : const Color(0x1FB9AEE0));
    // the lawn fades into the wild grass instead of ending at a straight line
    // (the squares are painted over the inner half of these bands)
    var squares = Path();
    for (final id in kLand) {
      final z = zoneXY(id);
      final x0 = z.zx * kZoneCells.toDouble(), y0 = z.zy * kZoneCells.toDouble(), x1 = x0 + kZoneCells, y1 = y0 + kZoneCells;
      squares = Path.combine(PathOperation.union, squares, Path()..addPolygon([gridToWorld(x0, y0), gridToWorld(x1, y0), gridToWorld(x1, y1), gridToWorld(x0, y1)], true));
    }
    for (final cells in const [3.2, 2.0, 1.0]) {
      final band = wild()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = cells * kTileH;
      band.color = band.color.withValues(alpha: 0.3);
      c.drawPath(squares, band);
    }
    for (final (w, col) in snow == null
        ? const [(34.0, Color(0x30E9D3B0)), (20.0, Color(0x55E6CDAA)), (9.0, Color(0x8CF3E3C6))]
        : const [(34.0, Color(0x30D9C9F2)), (20.0, Color(0x55E7E1F5)), (9.0, Color(0x99FFF4E8))]) {
      c.drawPath(coast, Paint()
        ..colorFilter = l.filter
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = col);
    }
    // small streams run to the falls
    for (final f in shore.falls) {
      c.drawPath(f.stream, Paint()
        ..colorFilter = l.filter
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xCCEBD9BC));
      c.drawPath(f.stream, ground.terrainPaint(Terrain.water, l.filter));
    }
    c.restore();
    // grass hangs over the edge
    final blades = [
      for (final g in snow == null
          ? const [Color(0xFFB9DD8C), Color(0xFFA3CF78), Color(0xFFCBE8A0)]
          : const [Color(0xFFFBF6F6), Color(0xFFE9E4F4), Color(0xFFFFF4E8)])
        Paint()..colorFilter = l.filter..color = g,
    ];
    for (final run in shore.fronts) {
      for (var k = 0; k + 1 < run.length; k++) {
        final a = shore.line[run[k]], b = shore.line[run[k + 1]], n = ((b - a).distance / 5.5).ceil();
        for (var j = 0; j < n; j++) {
          final at = Offset.lerp(a, b, j / n)!, r = Shore._r(run[k] * 7 + j, j * 3 + 1);
          if (shore.falls.any((f) => at.dx > f.from.dx + 3 && at.dx < f.to.dx - 3 && (at.dy - f.from.dy).abs() < 90)) continue;
          c.drawOval(Rect.fromCenter(center: at + Offset(0, 1 + 5 * r), width: 7 + 4 * r, height: 9 + 11 * r), blades[(r * 30).floor() % 3]);
        }
      }
    }
    for (final p in shore.props) {
      if (!p.front) _prop(c, p, l);
    }
  }

  void _cliffs(Canvas c, Rect view, SceneLight l) {
    if (_rock.isEmpty) {
      for (final run in shore.fronts) {
        _rock.add(shore.vertices(run));
      }
    }
    final img = image('cliff');
    if (img != null) {
      // 1024 x 512 pixels cover 512 x 256 of the world; coordinates below count in pixels
      final k = 1024 / img.width;
      _rockShader ??= ui.ImageShader(img, TileMode.repeated, TileMode.mirror, Float64List.fromList([k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]), filterQuality: FilterQuality.medium);
    }
    final p = Paint()..colorFilter = l.filter;
    _rockShader == null ? p.color = const Color(0xFFD4AE92) : p.shader = _rockShader;
    for (final (box, v) in _rock) {
      if (box.overlaps(view)) c.drawVertices(v, BlendMode.modulate, p);
    }
  }

  void _fall(Canvas c, Waterfall f, int i, SceneLight l, double time, {required bool calm, required bool rich, ui.FragmentProgram? water, required ShaderPool shaders}) {
    final t = calm ? 0.0 : time % 600;
    c.save();
    c.translate(f.from.dx, f.from.dy);
    final e = f.to - f.from;
    if (water != null) {
      final sh = shaders.of(('fall', i), water)
        ..setFloat(0, e.dx)
        ..setFloat(1, e.dy)
        ..setFloat(2, f.depth)
        ..setFloat(3, t)
        ..setFloat(4, l.night)
        ..setFloat(5, i * 3.7 + 1)
        ..setFloat(6, l.r)
        ..setFloat(7, l.g)
        ..setFloat(8, l.b);
      c.drawRect(Rect.fromLTRB(0, math.min(0, e.dy), e.dx, f.depth + math.max(0, e.dy)), Paint()..shader = sh);
    } else {
      final path = Path()..addPolygon([Offset.zero, e, e + Offset(0, f.depth), Offset(0, f.depth)], true);
      c.drawPath(path, Paint()
        ..colorFilter = l.filter
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, f.depth), const [Color(0xF0E6F7FF), Color(0xD0A9DCF2), Color(0x00FFFFFF)], const [0, 0.6, 1]));
    }
    c.restore();
    // mist where it meets the clouds, one soft dot drawn again and again
    final puff = _puff ??= _softDot();
    final src = Rect.fromLTWH(0, 0, puff.width.toDouble(), puff.height.toDouble());
    final n = rich ? 7 : 3, foot = Offset.lerp(f.from, f.to, 0.5)! + Offset(0, f.depth * 0.86);
    for (var k = 0; k < n; k++) {
      final a = (t * 0.10 + k / n) % 1, r = (18 + 46 * a) * (0.7 + f.wide * 0.22);
      final at = foot + Offset(math.sin(k * 2.4 + t * 0.2) * f.wide * 16, 10 - 34 * a);
      c.drawImageRect(puff, src, Rect.fromCircle(center: at, radius: r), Paint()
        ..colorFilter = l.filter
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(255, 255, 255, (0.44 * math.sin(math.pi * a)).clamp(0.0, 1.0)));
    }
  }

  static ui.Image _softDot() {
    const d = 64.0, mid = Offset(d / 2, d / 2);
    final r = ui.PictureRecorder();
    Canvas(r).drawCircle(mid, d / 2, Paint()..shader = ui.Gradient.radial(mid, d / 2, const [Color(0xFFFFFFFF), Color(0x00FFFFFF)]));
    final picture = r.endRecording(), image = picture.toImageSync(d.toInt(), d.toInt());
    picture.dispose();
    return image;
  }
}

/// The light of the hour, as the painters here need it.
class SceneLight {
  final double r, g, b, night;
  final ColorFilter filter;
  final Object key;

  /// Set in the 雪絨 look: the filter that turns the snow picture cream.
  final ColorFilter? snow;

  /// Colour and weight of contact shadows at this hour.
  final Color shade;
  final double shadeStrength;

  /// [filter] with some of the distant air mixed in.
  final ColorFilter Function(double mist)? _hazed;
  ColorFilter hazed(double mist) => _hazed?.call(mist) ?? filter;
  const SceneLight(this.r, this.g, this.b, this.night, this.filter, this.key, {this.shade = const Color(0xFF5B4A86), this.shadeStrength = 1, ColorFilter Function(double mist)? hazed, this.snow})
      : _hazed = hazed;
}

class Waterfall {
  final Offset from, to;
  final double depth, wide;
  final Path stream;
  final Rect box;
  const Waterfall(this.from, this.to, this.depth, this.wide, this.stream, this.box);
}

class Peak {
  final String name;
  final Offset at;
  final double width, near, alpha;
  final bool flip;
  const Peak(this.name, this.at, this.width, this.near, this.alpha, this.flip);
}

class FloatingRock {
  final String name;
  final Offset at;
  final double width, phase;
  final bool front, flip;
  const FloatingRock(this.name, this.at, this.width, this.phase, this.front, this.flip);
}

class DriftingCloud {
  final String name;
  final Offset at;
  final double width, alpha, reach, speed, phase;
  final bool front, flip;
  const DriftingCloud(this.name, this.at, this.width, this.alpha, this.reach, this.speed, this.phase, this.front, this.flip);
}

class ShoreProp {
  final String name;
  final Offset at;
  final double width;

  /// Nearer to the viewer than the squares behind it.
  final bool front, flip;
  const ShoreProp(this.name, this.at, this.width, this.front, this.flip);

  /// Everything its picture and shadow can cover.
  Rect get box => Rect.fromLTRB(at.dx - width, at.dy - width * 1.8, at.dx + width, at.dy + width * 0.7);
}

Rect get coastBounds => Scenery.shore.bounds;

/// Positions of everything around the island, worked out once from [coastLine].
class Shore {
  Shore._() {
    _measure();
    _placeFalls();
    _placeProps();
    _placeSky();
  }

  late final List<Offset> line = [for (final (x, y) in coastLine) gridToWorld(x, y)];
  late final Rect bounds = line.fold(Rect.fromCircle(center: line.first, radius: 1), (r, p) => r.expandToInclude(Rect.fromCircle(center: p, radius: 1)));
  final List<Offset> _out = []; // away from the island, on the picture
  final List<double> _depth = [], _along = [];

  /// Runs of points whose cliff is seen from here.
  final List<List<int>> fronts = [];

  /// The area of the rim cut into 4 x 4 pieces.
  late final List<Rect> tiles = () {
    final all = bounds.inflate(260), n = 4;
    final xs = [for (var i = 0; i <= n; i++) (all.left + all.width * i / n).roundToDouble()];
    final ys = [for (var i = 0; i <= n; i++) (all.top + all.height * i / n).roundToDouble()];
    return [for (var y = 0; y < n; y++) for (var x = 0; x < n; x++) Rect.fromLTRB(xs[x], ys[y], xs[x + 1], ys[y + 1])];
  }();
  final List<Waterfall> falls = [];
  final List<ShoreProp> props = [];
  final List<Peak> peaks = [];
  final List<FloatingRock> rocks = [];
  final List<DriftingCloud> clouds = [];

  static double _r(num a, num b) {
    final v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }

  double depthAt(int i) => _depth[i % line.length];

  void _measure() {
    final n = line.length;
    var area = 0.0, s = 0.0;
    for (var i = 0; i < n; i++) {
      final a = line[i], b = line[(i + 1) % n];
      area += a.dx * b.dy - b.dx * a.dy;
      _along.add(s);
      s += (b - a).distance;
    }
    final turn = area > 0 ? 1.0 : -1.0;
    for (var i = 0; i < n; i++) {
      final d = line[(i + 3) % n] - line[(i - 3 + n) % n], l = d.distance;
      _out.add(Offset(d.dy / l * turn, -d.dx / l * turn));
      final hx = (line[i].dx - bounds.center.dx) / (bounds.width / 2);
      final wave = 0.5 + 0.5 * math.sin(_along[i] * 0.0062 + 1.3), small = 0.5 + 0.5 * math.sin(_along[i] * 0.031);
      final facing = ((_out[i].dy + 0.05) / 0.45).clamp(0.0, 1.0);
      _depth.add((150 + 190 * (1 - hx * hx) * (0.55 + 0.45 * wave) + 26 * small) * facing);
    }
    var run = <int>[];
    final start = _out.indexWhere((o) => o.dy <= -0.05);
    for (var k = 0; k <= n; k++) {
      final i = (start + k) % n;
      if (_out[i].dy > -0.05) {
        run.add(i);
        if (run.length >= 26) {
          fronts.add(run);
          run = [i];
        }
      } else {
        if (run.length > 1) fronts.add(run);
        run = [];
      }
    }
    if (run.length > 1) fronts.add(run);
  }

  /// The rock below one run of the coast; narrower towards its foot, where it
  /// fades into the clouds.
  (Rect, ui.Vertices) vertices(List<int> run) {
    const rows = [0.0, 0.05, 0.16, 0.32, 0.50, 0.68, 0.85, 1.0];
    final pos = <Offset>[], tex = <Offset>[], col = <Color>[], idx = <int>[];
    for (final (k, i) in run.indexed) {
      final p = line[i], d = _depth[i], o = _out[i];
      final hx = (p.dx - bounds.center.dx) / (bounds.width / 2);
      final u = _along[i] * 2 + (k > 0 && i < run[k - 1] ? (_along.last + (line.first - line.last).distance) * 2 : 0);
      for (final t in rows) {
        final jag = t < 0.3 ? 0.0 : 12 * math.sin(_along[i] * 0.05 + t * 9) * t;
        pos.add(p + Offset(-hx * d * 0.30 * math.pow(t, 1.4) + jag, d * t));
        tex.add(Offset(u, d * t * 2));
        final shade = (0.84 + 0.17 * o.dx) * (t == 0 ? 0.72 : (t < 0.1 ? 0.92 : 1.0));
        final v = Color.lerp(const Color(0xFFFFFFFF), const Color(0xFFC9B9EC), math.pow(t, 1.3).toDouble())!;
        col.add(Color.fromRGBO((v.r * 255 * shade).round(), (v.g * 255 * shade).round(), (v.b * 255 * shade).round(), t < 0.6 ? 1 : 1 - (t - 0.6) / 0.4));
      }
      if (k == 0) continue;
      const w = 8;
      for (var j = 0; j < w - 1; j++) {
        final a = (k - 1) * w + j, b = k * w + j;
        idx.addAll([a, b, a + 1, b, b + 1, a + 1]);
      }
    }
    var box = Rect.fromCircle(center: pos.first, radius: 1);
    for (final p in pos) {
      box = box.expandToInclude(Rect.fromCircle(center: p, radius: 1));
    }
    return (box, ui.Vertices(VertexMode.triangles, pos, textureCoordinates: tex, colors: col, indices: idx));
  }

  /// Near these places (grid) water leaves the island; the last number is its width in cells.
  static const _mouths = [(30.0, 74.0, 2.6), (43.5, 74.0, 1.8), (17.0, 75.0, 1.6), (52.0, 63.0, 1.7), (61.0, 47.5, 3.4), (75.0, 17.0, 1.7), (74.0, 30.0, 2.2), (70.0, 62.0, 1.6)];

  void _placeFalls() {
    final n = line.length;
    for (final (gx, gy, wide) in _mouths) {
      final w = gridToWorld(gx, gy);
      var best = -1;
      for (var i = 0; i < n; i++) {
        if (_out[i].dy < 0.5 || _depth[i] < 120) continue;
        if (best < 0 || (line[i] - w).distance < (line[best] - w).distance) best = i;
      }
      if (best < 0) continue;
      var a = best, b = best;
      while ((line[a % n] - line[b % n]).distance < wide * 34) {
        a = (a - 1 + n) % n;
        b = (b + 1) % n;
      }
      var from = line[a], to = line[b];
      if (from.dx > to.dx) (from, to) = (to, from);
      final depth = _depth[best] * 1.02;
      // a stream from the squares to the edge
      final mid = Offset.lerp(from, to, 0.5)!, back = -_out[best], half = (to - from) / 2;
      Offset at(double s, double side) => mid + Offset(back.dx * s, back.dy * s) + half * side + Offset(10 * math.sin(s * 0.05 + gx), 0);
      final stream = Path()..moveTo(from.dx, from.dy + 3);
      for (final s in [16.0, 34.0, 52.0, 70.0]) {
        final p = at(s, -(1 - s * 0.006));
        stream.lineTo(p.dx, p.dy);
      }
      final tip = at(92, 0);
      final r = at(70, 1 - 0.42);
      stream.quadraticBezierTo(tip.dx, tip.dy, r.dx, r.dy);
      for (final s in [52.0, 34.0, 16.0]) {
        final p = at(s, 1 - s * 0.006);
        stream.lineTo(p.dx, p.dy);
      }
      stream
        ..lineTo(to.dx, to.dy + 3)
        ..close();
      falls.add(Waterfall(from, to, depth, wide, stream, Rect.fromLTRB(from.dx - 40, math.min(from.dy, to.dy) - 20, to.dx + 40, math.max(from.dy, to.dy) + depth + 60)));
    }
  }

  static double _toSquares(double x, double y) {
    var d = 99.0;
    for (final id in kLand) {
      final z = zoneXY(id);
      final dx = math.max(0.0, math.max(z.zx * kZoneCells - x, x - (z.zx + 1) * kZoneCells));
      final dy = math.max(0.0, math.max(z.zy * kZoneCells - y, y - (z.zy + 1) * kZoneCells));
      d = math.min(d, math.sqrt(dx * dx + dy * dy));
    }
    return d;
  }

  void _placeProps() {
    for (var iy = -8; iy < kGrid + 8; iy++) {
      for (var ix = -8; ix < kGrid + 8; ix++) {
        final x = ix + 0.2 + 0.6 * _r(ix, iy), y = iy + 0.2 + 0.6 * _r(iy + 50, ix);
        final d = _toSquares(x, y);
        if (d < 0.75 || d > 9 || !onIsland(x, y)) continue;
        // not over the edge, not in a stream
        if (const [(0.7, 0.0), (-0.7, 0.0), (0.0, 0.7), (0.0, -0.7)].any((o) => !onIsland(x + o.$1, y + o.$2))) continue;
        final at = gridToWorld(x, y), k = _r(ix * 3 + 1, iy * 7);
        if (falls.any((f) => f.stream.getBounds().inflate(14).contains(at))) continue;
        if (k > 0.40) continue;
        // in front of squares only low things, so that nothing hides a building
        final infront = [for (var s = 1; s < 5; s++) s].any((s) => _inSquare(x - s, y - s) || _inSquare(x - s, y) || _inSquare(x, y - s));
        final (name, w) = switch (k * 25) {
          < 1.6 => ('green', 78.0),
          < 2.6 => ('pink', 78.0),
          < 3.1 => ('gold', 74.0),
          < 4.6 => ('pine', 74.0),
          < 7.4 => ('shrub', 46.0),
          _ => ('boulder', 40.0),
        };
        final tall = w > 60;
        if (tall && infront && d < 2.2) continue;
        props.add(ShoreProp(name, at, w * (0.8 + 0.45 * _r(ix, iy + 9)), infront, _r(ix + 4, iy) > 0.5));
      }
    }
    props.sort((a, b) => a.at.dy.compareTo(b.at.dy));
  }

  static bool _inSquare(double x, double y) => x >= 0 && y >= 0 && isLand(x ~/ kZoneCells, y ~/ kZoneCells);

  /// Highest and lowest point of the coast above and below [x].
  (double, double) _span(double x) {
    var top = double.infinity, bottom = double.negativeInfinity;
    for (final p in line) {
      if ((p.dx - x).abs() > 90) continue;
      top = math.min(top, p.dy);
      bottom = math.max(bottom, p.dy);
    }
    return top.isFinite ? (top, bottom) : (bounds.center.dy, bounds.center.dy);
  }

  void _placeSky() {
    const kinds = ['peak_a', 'peak_b', 'peak_c'];
    final w = bounds.width;
    // a far range behind the island ...
    for (var i = 0; i < 13; i++) {
      final x = bounds.left - 380 + (w + 760) * (i + 0.5 * _r(i, 1)) / 12.5, top = _span(x).$1;
      peaks.add(Peak(kinds[(i * 2 + 1) % 3], Offset(x, top + 40 - 150 * _r(i, 2)), 620 + 420 * _r(i, 3), 0.80, 0.95, _r(i, 4) > 0.5));
    }
    // ... and summits that look out of the clouds far below
    for (var i = 0; i < 15; i++) {
      final x = bounds.left - 300 + (w + 600) * (i + 0.5 * _r(i, 5)) / 14.5, bottom = _span(x).$2;
      peaks.add(Peak(kinds[i % 3], Offset(x, bottom + 330 + 300 * _r(i, 6)), 330 + 230 * _r(i, 7), 0.88, 0.80, _r(i, 8) > 0.5));
    }
    peaks.sort((a, b) => a.at.dy.compareTo(b.at.dy));
    const stones = ['rock_a', 'rock_b', 'rock_c', 'rock_d'];
    final n = line.length;
    for (var i = 0; i < 16; i++) {
      final k = ((i + 0.5 * _r(i, 11)) / 16 * n).floor() % n, o = _out[k], away = 170 + 190 * _r(i, 12);
      final front = o.dy > 0;
      rocks.add(FloatingRock(stones[(i * 3 + 1) % 4], line[k] + Offset(o.dx * away * 1.25, o.dy * away * 0.9 + (front ? 90 : -20)), 92 + 86 * _r(i, 13), i * 1.9, front, _r(i, 14) > 0.5));
    }
    // clouds: at the feet of the cliffs, and all around
    for (var i = 0; i < n; i += 9) {
      if (_depth[i] < 90) continue;
      final deep = _depth[i], hx = (line[i].dx - bounds.center.dx) / (w / 2);
      clouds.add(DriftingCloud(_r(i, 20) > 0.45 ? 'cloud_a' : 'cloud_b', line[i] + Offset(-hx * deep * 0.24 + 60 * (_r(i, 21) - 0.5), deep * (0.92 + 0.22 * _r(i, 22))), 230 + 190 * _r(i, 23), 0.92, 16, 0.10, i * 0.7, true, _r(i, 24) > 0.5));
    }
    for (var i = 0; i < 30; i++) {
      final a = i / 30 * 2 * math.pi, k = 1.12 + 0.45 * _r(i, 30);
      final at = bounds.center + Offset(math.cos(a) * w / 2 * k, math.sin(a) * bounds.height / 2 * k * 1.12);
      clouds.add(DriftingCloud(i.isEven ? 'cloud_a' : 'cloud_b', at, 260 + 260 * _r(i, 31), 0.72, 130, 0.035 + 0.02 * _r(i, 32), i * 1.3, math.sin(a) > 0 && i % 3 == 0, _r(i, 33) > 0.5));
    }
  }

  @visibleForTesting
  Offset outward(int i) => _out[i];
}
