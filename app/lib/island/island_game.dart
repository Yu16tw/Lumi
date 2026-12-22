import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flame/particles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../core/economy/repo.dart' show FoundItem;
import '../core/economy/rules.dart' show Bundle, Res, kAuraRange;
import '../core/island.dart';
import '../core/texture_cache.dart';
import '../data.dart';
import '../widgets/res_ui.dart' show paintRes, resColors;
import 'loops.dart';

/// 雲海空島 game. Nothing here is a Flutter widget: the 2,304 cells, the
/// buildings and the creatures are painted straight onto one canvas, culled
/// to the viewport (+2 cells), depth-sorted, and lit for the time of day.
///
/// World space: cell (gx, gy) is the diamond whose centre is
///   wx = (gx - gy + 0) * kTileW / 2,  wy = (gx + gy + 1) * kTileH / 2.
/// gx grows toward the screen's lower right, gy toward the lower left.
const kTileW = 64.0;
const kTileH = 32.0;
const kMinZoom = 0.35;
const kMaxZoom = 2.0;
const kLowDetailZoom = 0.55;
const kCullBuffer = 2;

/// One creature unit (the Blender model) in building units: a 1.8-unit
/// fluffball stands about door-high next to the cloud cottage.
const kCreatureScale = 0.34;
const kWalkSpeed = 2.4; // cells per second

/// Level at which a building gets its floating halo.
const kMaxLevelGlow = 5;

AnimClip? _clip(String id) => clips.where((c) => c.id == id).firstOrNull;

Offset gridToWorld(double u, double v) => Offset((u - v) * kTileW / 2, (u + v) * kTileH / 2);

/// Inverse of [gridToWorld] (continuous grid coordinates).
(double, double) worldToGrid(Offset w) {
  final a = w.dx / (kTileW / 2);
  final b = w.dy / (kTileH / 2);
  return ((a + b) / 2, (b - a) / 2);
}

enum DayPhase { dawn, day, dusk, night }

const dayPhaseNames = {DayPhase.dawn: '清晨', DayPhase.day: '白天', DayPhase.dusk: '黃昏', DayPhase.night: '星空'};

DayPhase phaseForHour(int h) => h >= 5 && h < 8
    ? DayPhase.dawn
    : h >= 8 && h < 17
        ? DayPhase.day
        : h >= 17 && h < 19
            ? DayPhase.dusk
            : DayPhase.night;

class Lighting {
  final Color sky1, sky2;
  final double r, g, b, sat, glow, night;
  const Lighting(this.sky1, this.sky2, this.r, this.g, this.b, this.sat, this.glow, this.night);
  static const table = {
    DayPhase.dawn: Lighting(Color(0xFFF9D9E3), Color(0xFFFFF1DE), 1.02, 0.93, 0.95, 0.96, 0.45, 0.15),
    DayPhase.day: Lighting(Color(0xFFCFE6F5), Color(0xFFFFF4E8), 1, 1, 1, 1, 0.0, 0.0),
    DayPhase.dusk: Lighting(Color(0xFFF3BFA8), Color(0xFFD9C9F2), 1.04, 0.86, 0.82, 0.92, 0.85, 0.35),
    DayPhase.night: Lighting(Color(0xFF1E1D3D), Color(0xFF4A3F78), 0.44, 0.47, 0.72, 0.78, 1.6, 1.0),
  };

  /// Friends stay easier to see in the dark than the scenery: brown and navy fur
  /// would turn into a muddy grey under the full night tint.
  Lighting get forFriends {
    double up(double v) => v < 1 ? v + (1 - v) * 0.42 : v;
    return Lighting(sky1, sky2, up(r), up(g), up(b), up(sat), glow, night);
  }

  ColorFilter get filter => ColorFilter.matrix(<double>[
        r * (0.2126 + 0.7874 * sat), r * 0.7152 * (1 - sat), r * 0.0722 * (1 - sat), 0, 0,
        g * 0.2126 * (1 - sat), g * (0.7152 + 0.2848 * sat), g * 0.0722 * (1 - sat), 0, 0,
        b * 0.2126 * (1 - sat), b * 0.7152 * (1 - sat), b * (0.0722 + 0.9278 * sat), 0, 0,
        0, 0, 0, 1, 0,
      ]);
}

// ---------------------------------------------------------------- sprite meta

class SpriteMeta {
  final double anchorX, anchorY, tileW, ppu;
  final int frames, fps, res;
  const SpriteMeta({this.anchorX = 0, this.anchorY = 0, this.tileW = 0, this.ppu = 0, this.frames = 12,
      this.fps = 12, this.res = 512});
}

class Shaders {
  ui.FragmentProgram? cloud, dayNight, water;
  bool failed = false;

  static Future<Shaders> load() async {
    final s = Shaders();
    try {
      s.cloud = await ui.FragmentProgram.fromAsset('shaders/cloud_sea.frag');
      s.dayNight = await ui.FragmentProgram.fromAsset('shaders/day_night_emissive.frag');
      s.water = await ui.FragmentProgram.fromAsset('shaders/water_shimmer.frag');
    } catch (e) {
      // No white screen: everything has a plain colour-filter fallback.
      s.failed = true;
      debugPrint('island shaders unavailable, using fallback filters: $e');
    }
    return s;
  }
}

// ---------------------------------------------------------------- creatures

enum CreatureMode { idle, walk, held, interact, sit }

/// Movement of a friend that still has one single picture: hops of 0.44 s while
/// walking (height in world pixels), slow breathing while standing or asleep.
({double up, double stretch, double tilt}) portraitStep(double t, {required bool walking, bool still = false}) {
  if (!walking || still) return (up: 0, stretch: 1 + 0.016 * math.sin(t * (still ? 1.4 : 2.1)), tilt: 0);
  final p = (t % 0.44) / 0.44;
  final air = math.sin(math.pi * p);
  final side = (t / 0.44).floor().isEven ? 1 : -1;
  return (up: 6.5 * air, stretch: 0.95 + 0.09 * air, tilt: side * 0.055 * air);
}

class CreatureActor {
  CreatureActor(this.creature, this.x, this.y);
  final Creature creature;
  String get id => creature.id;
  double x, y; // continuous grid coordinates of the feet (cell centre = +0.5)
  CreatureMode mode = CreatureMode.idle;
  String dir = 'fl';
  List<math.Point<int>> path = [];

  /// The frame drawn last (texture key and its measures).
  (String, SpriteMeta)? shown;
  double animT = 0, hop = 0, bubbleT = 0, nextWander = 3, interactT = 0;
  String? bubble;
  String? pendingFriend; // walking over to play with this creature
  int? sittingOn;
  Offset? heldAt; // screen position while picked up
  String moveKind = 'walk';
  bool hasMoveFrames = false;
  bool hasInteractFrames = false;
  SpriteMeta? moveMeta;
  SpriteMeta? idleMeta;

  math.Point<int> get cell => math.Point(x.floor(), y.floor());
  void say(String text, [double seconds = 3.2]) {
    bubble = text;
    bubbleT = seconds;
  }
}

// ---------------------------------------------------------------- the game

typedef IslandToast = void Function(String message, {bool warn});

class _Pop {
  static const life = 1.7;
  final Offset at;
  final String text;
  final Res res;
  double age = 0;
  _Pop(this.at, this.text, this.res);
}

class IslandGame extends FlameGame {
  IslandGame({
    required this.catalog,
    required this.snapshot,
    required this.onPersistCamera,
    required this.onCreatureMoved,
    required this.onInteract,
    this.contextLines = const [],
    this.toast,
    this.loadMeta,
    TextureCache<ui.Image>? textures,
  }) : textures = textures ?? (kIsWeb ? imageTextureCache(budgetBytes: 96 << 20) : imageTextureCache()) {
    // Everything the Flutter overlay reads is ready before the first frame;
    // onLoad only adds the async parts (shaders, sprite metadata).
    grid = IslandGrid(catalog: catalog, unlocked: snapshot.unlocked, placements: snapshot.placements);
    zoom = snapshot.zoom.clamp(kMinZoom, kMaxZoom);
    cam = gridToWorld(snapshot.camX, snapshot.camY);
    companionId = snapshot.companion;
    for (final c in creatures) {
      final st = snapshot.creatures[c.id];
      actors.add(CreatureActor(c, (st?.x ?? 24) + 0.5, (st?.y ?? 24) + 0.5));
    }
  }

  final BuildingCatalog catalog;
  IslandSnapshot snapshot;
  final void Function(double x, double y, double zoom) onPersistCamera;
  final void Function(String id, int x, int y) onCreatureMoved;
  final Future<bool> Function(String id, String kind) onInteract;
  List<String> contextLines;
  IslandToast? toast;
  final Future<String?> Function(String asset)? loadMeta;
  final TextureCache<ui.Image> textures;

  late IslandGrid grid;
  Shaders shaders = Shaders();
  final ShaderPool _shaders = ShaderPool();
  @visibleForTesting
  int get shaderCount => _shaders.length;
  late final LoopPlanner loops = LoopPlanner(textures.budgetBytes);
  final Map<String, LoopShown> _shownLoops = {};

  /// Physical pixels per logical pixel: decides how large pictures must be.
  double pixelRatio = 3;
  double time = 0;
  double zoom = 1;
  Offset cam = Offset.zero; // world point at the screen centre
  DayPhase? forcedPhase;

  /// Picture settings: saver mode halves the animation rate and texture size
  /// everywhere, [farLowFps] only when zoomed out; particles are a density 0-1.
  /// [calm] is the comfort setting "fewer moving things".
  bool saver = false, farLowFps = true, calm = false;
  double particleDensity = 1;

  /// Clock of everything that only sways or shimmers.
  double get _t => calm ? 0 : time;
  final List<CreatureActor> actors = [];
  final Map<String, SpriteMeta?> _buildingMeta = {};
  final Set<String> _metaLoading = {};
  final List<Particle> _particles = [];
  final Map<String, double> _dissolving = {};
  final Map<int, double> _placePop = {};
  String? companionId;
  bool following = false;

  // build mode
  bool buildMode = false;
  BuildingDef? ghostDef;
  int ghostX = 24, ghostY = 24;
  bool ghostFlip = false;
  int? movingPlacement;
  PlaceProblem ghostProblem = PlaceProblem.none;
  int? selectedPlacement;
  final ValueNotifier<int> changes = ValueNotifier(0);

  // light management: what the economy wants to show on the island
  List<FoundItem> finds = const [];
  Map<int, Bundle> harvests = const {};

  /// Cells around the selected building that count for the resonance.
  int auraRange = kAuraRange;
  final List<_Pop> _pops = [];

  DayPhase get phase => forcedPhase ?? phaseForHour(DateTime.now().hour);
  Lighting get light => Lighting.table[phase]!;
  bool get lowDetail => zoom < kLowDetailZoom;
  bool get _slow => saver || (lowDetail && farLowFps);

  @override
  Color backgroundColor() => const Color(0xFFCFE6F5);

  @override
  Future<void> onLoad() async {
    for (final a in actors) {
      unawaited(_loadCreatureMeta(a));
    }
    shaders = await Shaders.load();
  }

  Future<String?> _text(String asset) async {
    if (loadMeta != null) return loadMeta!(asset);
    try {
      return await rootBundle.loadString(asset);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadCreatureMeta(CreatureActor a) async {
    final c = a.creature;
    // idle (320 px, orthographic camera framing `frameSize` units); the portrait is 512 px
    final px = c.moving ? 320 : 512;
    a.idleMeta = SpriteMeta(anchorX: px * c.anchorX, anchorY: px * c.groundFromTop, ppu: px / c.frameSize,
        frames: _clip('idle')?.frames ?? 12, fps: 10, res: px);
    if (!c.moving) return;
    final j = await _text('${c.dir}/island/island.json');
    if (j == null) return;
    try {
      final m = jsonDecode(j) as Map<String, dynamic>;
      final anchor = (m['anchor_px'] as List).cast<num>();
      a.moveKind = m['mode'] as String? ?? 'walk';
      a.moveMeta = SpriteMeta(anchorX: anchor[0].toDouble(), anchorY: anchor[1].toDouble(),
          ppu: (m['px_per_unit'] as num).toDouble(), frames: m['frames'] as int, fps: m['fps'] as int,
          res: m['res'] as int);
      final clips = (m['clips'] as Map).keys.toSet();
      a.hasMoveFrames = ['fl', 'fr', 'bl', 'br'].every((d) => clips.contains('${a.moveKind}_$d'));
      a.hasInteractFrames = clips.contains('interact');
    } catch (_) {}
  }

  SpriteMeta? metaFor(BuildingDef d) {
    if (_buildingMeta.containsKey(d.id)) return _buildingMeta[d.id];
    if (_metaLoading.add(d.id)) {
      _text('assets/world/buildings/${d.id}/meta.json').then((s) {
        SpriteMeta? m;
        if (s != null) {
          try {
            final j = jsonDecode(s) as Map<String, dynamic>;
            final a = (j['anchor_px'] as List).cast<num>();
            m = SpriteMeta(anchorX: a[0].toDouble(), anchorY: a[1].toDouble(),
                tileW: (j['tile_w_px'] as num).toDouble(), frames: j['frames'] as int, fps: j['fps'] as int,
                res: j['resolution_px'] as int);
          } catch (_) {}
        }
        _buildingMeta[d.id] = m;
      });
    }
    return null;
  }

  // ------------------------------------------------------------ camera

  Offset worldToScreen(Offset w) => (w - cam) * zoom + Offset(size.x / 2, size.y / 2);
  Offset screenToWorld(Offset s) => (s - Offset(size.x / 2, size.y / 2)) / zoom + cam;

  (double, double) screenToGrid(Offset s) => worldToGrid(screenToWorld(s));

  Offset? _camGoal;

  /// Glides until a building stands in the upper part of the screen, so the
  /// drawer below never hides it. Any drag of the player takes over.
  void showBuilding(int id) {
    final p = grid.placements[id];
    if (p == null || size.y <= 0) return;
    final d = catalog[p.defId]!;
    _camGoal = gridToWorld(p.x + d.w / 2, p.y + d.h / 2) + Offset(0, size.y * 0.20 / zoom);
  }

  /// Glides to a place on the island (map, guide).
  void flyTo(double gx, double gy) => _camGoal = gridToWorld(gx, gy);

  // ---- postcard camera
  /// Only the island itself: no bubbles, labels, finds or ranges.
  bool photoMode = false;
  CreatureActor? _posing;
  (double, double)? _posingFrom;

  /// One friend steps into the middle of the picture and waves; null sends it
  /// back to where it was. Nothing of this is stored.
  void posing(String? id) {
    final was = _posing, from = _posingFrom;
    if (was != null && from != null) {
      was
        ..x = from.$1
        ..y = from.$2
        ..mode = CreatureMode.idle
        ..interactT = 0;
    }
    _posing = _posingFrom = null;
    final a = id == null ? null : actor(id);
    if (a == null) return;
    // a little above the middle of the screen, where the view finder is
    final (gx, gy) = screenToGrid(Offset(size.x / 2, size.y * 0.42));
    final x = gx.floor().clamp(0, kGrid - 1), y = gy.floor().clamp(0, kGrid - 1);
    final spot = grid.standable(x, y) ? math.Point(x, y) : grid.nearestFree(x, y, reserved: _reserved(a));
    _posing = a;
    _posingFrom = (a.x, a.y);
    a
      ..path = []
      ..sittingOn = null
      ..bubble = null
      ..mode = CreatureMode.interact
      ..interactT = double.infinity
      ..dir = 'fl'
      ..hop = 0.8;
    if (spot != null) {
      a
        ..x = spot.x + 0.5
        ..y = spot.y + 0.5;
    }
  }

  /// The whole layout has changed (blueprint): new buildings, and friends that
  /// would stand inside one hop to the nearest free spot.
  void rebuild(List<Placement> all) {
    grid = IslandGrid(catalog: catalog, unlocked: grid.unlocked, placements: all);
    selectedPlacement = null;
    setGhost(null);
    for (final p in all) {
      _placePop[p.id] = 0;
    }
    for (final a in actors) {
      a
        ..path = []
        ..sittingOn = null;
      final c = a.cell;
      if (grid.standable(c.x, c.y)) continue;
      final spot = grid.nearestFree(c.x, c.y, reserved: _reserved(a));
      if (spot == null) continue;
      a
        ..x = spot.x + 0.5
        ..y = spot.y + 0.5
        ..hop = 1;
      onCreatureMoved(a.id, spot.x, spot.y);
    }
    changes.value++;
  }

  void panBy(Offset screenDelta) {
    _camGoal = null;
    cam -= screenDelta / zoom;
    final lim = gridToWorld(kGrid.toDouble(), kGrid.toDouble());
    cam = Offset(cam.dx.clamp(-kGrid * kTileW / 2, kGrid * kTileW / 2), cam.dy.clamp(-kTileH * 4, lim.dy + kTileH * 4));
  }

  void zoomAt(double newZoom, Offset focal) {
    final before = screenToWorld(focal);
    zoom = newZoom.clamp(kMinZoom, kMaxZoom);
    final after = screenToWorld(focal);
    cam += before - after;
  }

  void persistCamera() {
    final g = worldToGrid(cam);
    onPersistCamera(g.$1, g.$2, zoom);
  }

  /// Visible cell range (+2-cell buffer): the only cells, buildings and
  /// creatures that are looked at in a frame.
  ({int x0, int x1, int y0, int y1}) visibleCells() {
    final corners = [Offset.zero, Offset(size.x, 0), Offset(0, size.y), Offset(size.x, size.y)]
        .map((p) => screenToGrid(p))
        .toList();
    final xs = corners.map((c) => c.$1), ys = corners.map((c) => c.$2);
    // buildings rise above their footprint: extend the top by their height
    const tall = 6;
    return (
      x0: math.max(0, xs.reduce(math.min).floor() - kCullBuffer),
      x1: math.min(kGrid - 1, xs.reduce(math.max).ceil() + kCullBuffer + tall),
      y0: math.max(0, ys.reduce(math.min).floor() - kCullBuffer),
      y1: math.min(kGrid - 1, ys.reduce(math.max).ceil() + kCullBuffer + tall),
    );
  }

  // ------------------------------------------------------------ update

  @override
  void update(double dt) {
    super.update(dt);
    if (_fallAge.isNotEmpty) {
      _fallAge.updateAll((_, a) => a + dt);
      _fallAge.removeWhere((_, a) => a > 0.8);
    }
    time += dt;
    for (final k in _dissolving.keys.toList()) {
      _dissolving[k] = _dissolving[k]! + dt / 1.8;
      if (_dissolving[k]! >= 1) _dissolving.remove(k);
    }
    for (final k in _placePop.keys.toList()) {
      _placePop[k] = _placePop[k]! + dt / 0.45;
      if (_placePop[k]! >= 1) _placePop.remove(k);
    }
    for (final a in actors) {
      _updateActor(a, dt);
    }
    _groupCheck(dt);
    for (final p in _particles) {
      p.update(dt);
    }
    _particles.removeWhere((p) => p.shouldRemove);
    final goal = _camGoal;
    if (goal != null) {
      cam = calm ? goal : Offset.lerp(cam, goal, 1 - math.exp(-5.5 * dt))!;
      if ((cam - goal).distance < 0.5) _camGoal = null;
    }
    for (final p in _pops) {
      p.age += dt;
    }
    _pops.removeWhere((p) => p.age > _Pop.life);
    textures.sweep();
    _shaders.sweep();
    loops.update(time, down: _down, step: _slow ? 2 : 1, still: calm, reserved: actors.length << 20);
  }


  void _updateActor(CreatureActor a, double dt) {
    a.animT += dt;
    if (a.bubbleT > 0) {
      a.bubbleT -= dt;
      if (a.bubbleT <= 0) a.bubble = null;
    }
    if (a.hop > 0) a.hop = math.max(0, a.hop - dt * 1.6);
    if (a.mode == CreatureMode.interact) {
      a.interactT -= dt;
      if (a.interactT <= 0) a.mode = a.sittingOn != null ? CreatureMode.sit : CreatureMode.idle;
      return;
    }
    if (a.mode == CreatureMode.walk) {
      if (a.path.isEmpty) {
        a.mode = CreatureMode.idle;
        onCreatureMoved(a.id, a.cell.x, a.cell.y);
        final f = a.pendingFriend == null ? null : actor(a.pendingFriend!);
        a.pendingFriend = null;
        if (f != null && f.mode != CreatureMode.held) groupMoment(a, f);
        return;
      }
      final target = a.path.first;
      final tx = target.x + 0.5, ty = target.y + 0.5;
      final dx = tx - a.x, dy = ty - a.y;
      final dist = math.sqrt(dx * dx + dy * dy);
      final step = kWalkSpeed * dt;
      if (dx.abs() > 0.01 || dy.abs() > 0.01) {
        a.dir = dx.abs() >= dy.abs() ? (dx > 0 ? 'fr' : 'bl') : (dy > 0 ? 'fl' : 'br');
      }
      if (dist <= step) {
        a.x = tx;
        a.y = ty;
        a.path.removeAt(0);
      } else {
        a.x += dx / dist * step;
        a.y += dy / dist * step;
      }
      return;
    }
    if (a.mode == CreatureMode.idle) {
      a.nextWander -= dt;
      if (a.nextWander <= 0) {
        a.nextWander = 6 + _rng.nextDouble() * 10;
        if (_rng.nextDouble() < 0.45) {
          _contextBubble(a);
        } else if ((a.hasMoveFrames || (!a.creature.moving && !a.creature.stillAsleep)) && !(following && a.id == companionId)) {
          final c = a.cell;
          final t = math.Point(c.x + _rng.nextInt(7) - 3, c.y + _rng.nextInt(7) - 3);
          walkTo(a, t.x, t.y);
        }
      }
    }
  }

  final math.Random _rng = math.Random(7);

  /// Gentle context lines: time of day, today's letters, a nearby building.
  void _contextBubble(CreatureActor a) {
    final lines = <String>[
      ...contextLines,
      switch (phase) {
        DayPhase.dawn => '早安，雲海好像粉紅色的棉花糖～',
        DayPhase.day => '今天的風軟軟的，好舒服',
        DayPhase.dusk => '夕陽把雲染成蜜桃色了',
        DayPhase.night => '星星出來了，燈都亮起來囉',
      },
    ];
    final near = _nearestBuilding(a, 2.5);
    if (near != null) lines.add('我喜歡${near.nameZh}！');
    a.say(lines[_rng.nextInt(lines.length)]);
  }

  BuildingDef? _nearestBuilding(CreatureActor a, double radius) {
    BuildingDef? best;
    var bd = radius;
    for (final p in grid.placements.values) {
      final d = catalog[p.defId];
      if (d == null) continue;
      final cx = p.x + d.w / 2, cy = p.y + d.h / 2;
      final dist = math.sqrt(math.pow(cx - a.x, 2) + math.pow(cy - a.y, 2)) - d.w / 2;
      if (dist < bd) {
        bd = dist;
        best = d;
      }
    }
    return best;
  }

  double _groupCooldown = 4;

  /// Two creatures standing next to each other turn to each other and share
  /// a little moment (雙寵互動).
  void _groupCheck(double dt) {
    _groupCooldown -= dt;
    if (_groupCooldown > 0) return;
    _groupCooldown = 3;
    for (var i = 0; i < actors.length; i++) {
      for (var j = i + 1; j < actors.length; j++) {
        final a = actors[i], b = actors[j];
        if (a.mode != CreatureMode.idle || b.mode != CreatureMode.idle) continue;
        if ((a.x - b.x).abs() + (a.y - b.y).abs() > 1.6) continue;
        if (_rng.nextDouble() > 0.5) continue;
        groupMoment(a, b);
        _groupCooldown = 14;
        return;
      }
    }
  }

  void groupMoment(CreatureActor a, CreatureActor b) {
    final lines = [
      ('${b.creature.zh}，一起看雲！', '好呀～'),
      ('我們來玩鬼抓人！', '等等我～'),
      ('${b.creature.zh}的毛好軟', '你的也是！'),
    ];
    final l = lines[_rng.nextInt(lines.length)];
    a.say(l.$1);
    Future.delayed(const Duration(milliseconds: 900), () => b.say(l.$2));
    a.hop = b.hop = 1;
    a.mode = b.mode = CreatureMode.interact;
    a.interactT = b.interactT = 2.4;
    final mid = gridToWorld((a.x + b.x) / 2, (a.y + b.y) / 2);
    _burst(mid - const Offset(0, 40), const Color(0xFFF6A9BC), 8, heart: true);
    unawaited(onInteract(a.id, 'group'));
    unawaited(onInteract(b.id, 'group'));
  }

  // ------------------------------------------------------------ interactions

  CreatureActor? actor(String id) => actors.where((a) => a.id == id).firstOrNull;

  bool walkTo(CreatureActor a, int x, int y) {
    if (!a.hasMoveFrames) {
      // Never slide a creature on idle frames: without its walk/float loop it
      // stays put and says so gently.
      return false;
    }
    final from = a.cell;
    final p = grid.path(from, math.Point(x, y));
    if (p.length < 2) return false;
    a.path = p.sublist(1);
    a.mode = CreatureMode.walk;
    a.sittingOn = null;
    return true;
  }

  /// 撫摸: tap a creature.
  Future<void> pet(CreatureActor a) async {
    a.hop = 1;
    a.mode = CreatureMode.interact;
    a.interactT = 1.4;
    _burst(gridToWorld(a.x, a.y) - const Offset(0, 70), const Color(0xFFF6A9BC), 7, heart: true);
    final bonded = await onInteract(a.id, 'pet');
    a.say(bonded ? '嘿嘿，好舒服～（好感 +1）' : '最喜歡你摸摸了～');
  }

  /// 餵點心: a strawberry-cloud snack.
  Future<void> feed(CreatureActor a) async {
    a.hop = 1;
    a.mode = CreatureMode.interact;
    a.interactT = 1.8;
    _burst(gridToWorld(a.x, a.y) - const Offset(0, 60), const Color(0xFFFFD58A), 10);
    final bonded = await onInteract(a.id, 'snack');
    a.say(bonded ? '草莓雲點心！謝謝你～' : '吃飽飽了，等等再吃～');
  }

  /// 拿起: long-press picks a creature up; [drop] puts it on a cell or a
  /// building (it then plays the building's interaction pose).
  void pickUp(CreatureActor a, Offset screen) {
    a.mode = CreatureMode.held;
    a.heldAt = screen;
    a.path = [];
    a.sittingOn = null;
    a.say('哇～飛起來了！', 1.6);
  }

  void drag(CreatureActor a, Offset screen) => a.heldAt = screen;

  Future<void> drop(CreatureActor a, Offset screen) async {
    final g = screenToGrid(screen + const Offset(0, 24));
    final cx = g.$1.floor(), cy = g.$2.floor();
    a.heldAt = null;
    final pid = IslandGrid.inBounds(cx, cy) ? grid.occupantAt(cx, cy) : null;
    final def = pid == null ? null : catalog[grid.placements[pid]!.defId];
    if (def != null && def.interactive) {
      final p = grid.placements[pid]!;
      final spot = grid.nearestFree(p.x + def.w ~/ 2, p.y + def.h, reserved: _reserved(a)) ??
          math.Point(a.cell.x, a.cell.y);
      a.x = spot.x + 0.5;
      a.y = spot.y + 0.5;
      a.sittingOn = pid;
      a.mode = CreatureMode.interact;
      a.interactT = 3.5;
      a.say(_poseLine(def));
      _burst(gridToWorld(a.x, a.y) - const Offset(0, 50), const Color(0xFFFFF1C4), 8);
      unawaited(onInteract(a.id, 'building'));
    } else {
      final spot = grid.standable(cx, cy) ? math.Point(cx, cy) : grid.nearestFree(cx, cy, reserved: _reserved(a));
      if (spot != null) {
        a.x = spot.x + 0.5;
        a.y = spot.y + 0.5;
      }
      a.mode = CreatureMode.idle;
      a.hop = 0.6;
      a.say('安全降落！', 1.6);
    }
    onCreatureMoved(a.id, a.cell.x, a.cell.y);
  }

  Set<int> _reserved(CreatureActor me) =>
      {for (final o in actors) if (o != me) IslandGrid.cellIndex(o.cell.x, o.cell.y)};

  String _poseLine(BuildingDef d) => switch (d.pose) {
        'sit' => '在${d.nameZh}坐一下～',
        'sleep' => '${d.nameZh}好適合睡午覺…zzz',
        'read' => '在${d.nameZh}看書好安靜',
        'play' => '${d.nameZh}好好玩！',
        'splash' => '${d.nameZh}的水涼涼的！',
        'peek' => '從${d.nameZh}探出頭～',
        _ => '一起來看看${d.nameZh}！',
      };

  /// 雙寵互動 on demand: the creature (or its friend, whichever can walk)
  /// goes over to the nearest friend and they share a moment.
  void playWithFriend(CreatureActor a) {
    CreatureActor? b;
    var bd = double.infinity;
    for (final o in actors) {
      if (o == a || o.mode == CreatureMode.held) continue;
      final d = (o.x - a.x).abs() + (o.y - a.y).abs();
      if (d < bd) {
        bd = d;
        b = o;
      }
    }
    if (b == null) return;
    if (bd <= 2.2) {
      groupMoment(a, b);
      return;
    }
    final walker = a.hasMoveFrames ? a : (b.hasMoveFrames ? b : null);
    if (walker == null) {
      groupMoment(a, b); // both wave from where they are; nobody slides
      return;
    }
    final target = walker == a ? b : a;
    final reserved = _reserved(walker)..add(IslandGrid.cellIndex(target.cell.x, target.cell.y));
    final spot = grid.nearestFree(target.cell.x + 1, target.cell.y, reserved: reserved);
    if (spot != null && walkTo(walker, spot.x, spot.y)) {
      walker.pendingFriend = target.id;
      walker.say('${target.creature.zh}，我來找你玩！', 2);
    } else {
      groupMoment(a, b);
    }
  }

  /// 跟隨散步: the companion walks to a tapped cell.
  bool followTo(int x, int y) {
    final a = companionId == null ? null : actor(companionId!);
    if (a == null) return false;
    if (!a.hasMoveFrames) {
      a.say('我的散步動畫還在準備中，先在這裡陪你～', 2.6);
      return false;
    }
    final ok = walkTo(a, x, y);
    if (ok) unawaited(onInteract(a.id, 'walk'));
    return ok;
  }

  // ------------------------------------------------------------ hit testing

  CreatureActor? creatureAt(Offset screen) {
    CreatureActor? best;
    var bestD = double.infinity;
    for (final a in actors) {
      final s = worldToScreen(gridToWorld(a.x, a.y));
      final h = 70 * zoom;
      final r = Rect.fromCenter(center: s - Offset(0, h * 0.5), width: h * 0.9, height: h * 1.1);
      if (r.contains(screen)) {
        final d = (r.center - screen).distance;
        if (d < bestD) {
          bestD = d;
          best = a;
        }
      }
    }
    return best;
  }

  int? placementAt(Offset screen) {
    final g = screenToGrid(screen);
    final x = g.$1.floor(), y = g.$2.floor();
    if (!IslandGrid.inBounds(x, y)) return null;
    return grid.occupantAt(x, y);
  }

  /// The glowing find under the finger, with a generous touch area.
  FoundItem? findAt(Offset screen) {
    FoundItem? best;
    var bestD = math.max(26.0, 34 * zoom);
    for (final f in finds) {
      final d = (worldToScreen(gridToWorld(f.x + 0.5, f.y + 0.5) - const Offset(0, 14)) - screen).distance;
      if (d < bestD) {
        bestD = d;
        best = f;
      }
    }
    return best;
  }

  Offset _aboveBuilding(Placement p) {
    final d = catalog[p.defId]!;
    return gridToWorld(p.x + d.w / 2, p.y + d.h / 2) - Offset(0, 52 + 34.0 * d.w);
  }

  /// "+3 星露" floating up from a building or a find, with a burst of light.
  void popAtPlacement(int id, String text, Res res) {
    final p = grid.placements[id];
    if (p != null) _popAt(_aboveBuilding(p), text, res);
  }

  final Map<int, double> _fallAge = {};
  Set<int>? _dropsSeen;

  /// Finds and what the friends let fall. New drops fall down in front of the
  /// player; those that were already there when the island opened just lie.
  void showFinds(List<FoundItem> all) {
    final ids = {for (final f in all) if (f.friend != null) f.id};
    final seen = _dropsSeen;
    if (seen != null) {
      for (final f in all) {
        if (f.friend == null || seen.contains(f.id)) continue;
        _fallAge[f.id] = 0;
        _burst(gridToWorld(f.x + 0.5, f.y + 0.5) - const Offset(0, 14), resColors[f.res]!, 6);
      }
    }
    _dropsSeen = ids;
    _fallAge.removeWhere((id, _) => !ids.contains(id));
    finds = all;
  }

  void popAtCell(int x, int y, String text, Res res) => _popAt(gridToWorld(x + 0.5, y + 0.5) - const Offset(0, 20), text, res);

  void _popAt(Offset world, String text, Res res) {
    _pops.add(_Pop(world, text, res));
    _burst(world, resColors[res]!, 10);
  }

  /// How close the middle of the screen is to things that can be heard: 1 right
  /// on top of them, 0 out of reach. Looking down from far away is quieter.
  Map<String, double> soundscape() {
    final c = worldToGrid(cam);
    double near(double d, double reach) => math.pow((1 - d / reach).clamp(0.0, 1.0), 1.4).toDouble();
    var water = 0.0, garden = 0.0, cloud = 0.0;
    for (final p in grid.placements.values) {
      final d = catalog[p.defId];
      if (d == null || d.category != 'water' && d.category != 'garden') continue;
      final dx = c.$1 - (p.x + d.w / 2), dy = c.$2 - (p.y + d.h / 2);
      final v = near(math.sqrt(dx * dx + dy * dy), d.w >= 3 ? 9 : 7);
      if (d.category == 'water') {
        water = math.max(water, v);
      } else {
        garden = math.max(garden, v);
      }
    }
    for (var zy = -1; zy <= kZonesPerSide; zy++) {
      for (var zx = -1; zx <= kZonesPerSide; zx++) {
        final inside = zx >= 0 && zy >= 0 && zx < kZonesPerSide && zy < kZonesPerSide;
        if (inside && grid.unlocked.contains(zoneOfCell(zx * kZoneCells, zy * kZoneCells))) continue;
        double out(double v, int z) => math.max(0, math.max(z * kZoneCells - v, v - (z + 1) * kZoneCells));
        final dx = out(c.$1, zx), dy = out(c.$2, zy);
        cloud = math.max(cloud, near(math.sqrt(dx * dx + dy * dy), 6));
      }
    }
    final close = ((zoom - kMinZoom) / (1 - kMinZoom)).clamp(0.15, 1.0);
    return {'amb_water_fountain': water * close, 'amb_garden_windchime': garden * close, 'amb_cloud_mist': 0.8 * cloud * close};
  }

  String? lockedZoneAt(Offset screen) {
    final g = screenToGrid(screen);
    final x = g.$1.floor(), y = g.$2.floor();
    if (!IslandGrid.inBounds(x, y)) return null;
    final z = zoneOfCell(x, y);
    return grid.unlocked.contains(z) ? null : z;
  }

  // ------------------------------------------------------------ build mode

  void setGhost(BuildingDef? d, {int? x, int? y, int? moving}) {
    ghostDef = d;
    movingPlacement = moving;
    if (x != null) ghostX = x;
    if (y != null) ghostY = y;
    if (d != null && x == null) {
      final g = worldToGrid(cam);
      ghostX = (g.$1 - d.w / 2).round();
      ghostY = (g.$2 - d.h / 2).round();
    }
    _recheck();
  }

  void moveGhostTo(Offset screen) {
    final d = ghostDef;
    if (d == null) return;
    final g = screenToGrid(screen);
    ghostX = (g.$1 - d.w / 2 + 0.5).floor();
    ghostY = (g.$2 - d.h / 2 + 0.5).floor();
    _recheck();
  }

  void _recheck() {
    final d = ghostDef;
    ghostProblem = d == null ? PlaceProblem.none : grid.check(d, ghostX, ghostY, ignoreId: movingPlacement);
    changes.value++;
  }

  /// Called after the database accepted a placement / move.
  void applyPlacement(Placement p, {bool isMove = false}) {
    if (isMove) grid.remove(p.id);
    grid.add(p);
    _placePop[p.id] = 0;
    final d = catalog[p.defId]!;
    _burst(gridToWorld(p.x + d.w / 2, p.y + d.h / 2), const Color(0xFFFFF4E8), 14);
    // a building landing on a creature: the creature hops to the nearest free cell
    for (final a in actors) {
      final c = a.cell;
      if (grid.occupantAt(c.x, c.y) == p.id && !grid.standable(c.x, c.y)) {
        final spot = grid.nearestFree(c.x, c.y, reserved: _reserved(a));
        if (spot == null) continue;
        if (a.hasMoveFrames) {
          a.path = [spot];
          a.mode = CreatureMode.walk;
        } else {
          a.x = spot.x + 0.5;
          a.y = spot.y + 0.5;
          a.hop = 1;
          onCreatureMoved(a.id, spot.x, spot.y);
        }
        a.say('嘿咻，讓個位子～', 1.8);
      }
    }
    _recheck();
  }

  void removePlacement(int id) {
    final p = grid.placements[id];
    grid.remove(id);
    if (p != null) {
      final d = catalog[p.defId]!;
      _burst(gridToWorld(p.x + d.w / 2, p.y + d.h / 2), const Color(0xFFD9C9F2), 12);
    }
    _recheck();
  }

  /// Cloud sea parts (shader dissolve + puff particles), then the zone is land.
  void unlockZone(String zone) {
    grid.unlocked.add(zone);
    _dissolving[zone] = 0;
    final z = zoneXY(zone);
    final c = gridToWorld(z.zx * kZoneCells + 6.0, z.zy * kZoneCells + 6.0);
    for (var i = 0; i < 4; i++) {
      _burst(c + Offset((i - 1.5) * 60, (i % 2) * 30 - 15), const Color(0xFFFFFFFF), 14, cloud: true);
    }
    _recheck();
  }

  // ------------------------------------------------------------ particles (Flame, 60 fps)

  void _burst(Offset world, Color color, int n, {bool heart = false, bool cloud = false}) {
    n = (n * particleDensity * (saver ? 0.5 : 1)).round();
    for (var i = 0; i < n; i++) {
      final ang = _rng.nextDouble() * math.pi * 2;
      final sp = (cloud ? 50 : 30) + _rng.nextDouble() * (cloud ? 90 : 60);
      final r = cloud ? 10 + _rng.nextDouble() * 18 : 2.5 + _rng.nextDouble() * 3.5;
      final paint = Paint()..color = color.withValues(alpha: cloud ? 0.85 : 0.95);
      _particles.add(AcceleratedParticle(
        lifespan: cloud ? 1.6 : 1.1,
        position: Vector2(world.dx, world.dy),
        speed: Vector2(math.cos(ang) * sp, math.sin(ang) * sp * 0.5 - (cloud ? 10 : 40)),
        acceleration: Vector2(0, cloud ? -6 : 30),
        child: ComputedParticle(renderer: (canvas, particle) {
          final k = 1 - particle.progress;
          paint.color = color.withValues(alpha: (cloud ? 0.85 : 0.95) * k);
          if (heart) {
            _heart(canvas, r * 1.6 * (0.6 + 0.4 * k), paint);
          } else {
            canvas.drawCircle(Offset.zero, r * (cloud ? (1 + 0.6 * particle.progress) : k), paint);
          }
        }),
      ));
    }
  }

  static void _heart(Canvas c, double s, Paint p) {
    final path = Path()
      ..moveTo(0, s * 0.35)
      ..cubicTo(-s * 1.1, -s * 0.35, -s * 0.45, -s * 1.05, 0, -s * 0.45)
      ..cubicTo(s * 0.45, -s * 1.05, s * 1.1, -s * 0.35, 0, s * 0.35);
    c.drawPath(path, p);
  }

  // ------------------------------------------------------------ render

  @override
  void render(Canvas canvas) {
    textures.beginFrame();
    final l = light;
    final rect = Offset.zero & Size(size.x, size.y);
    canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [l.sky1, l.sky2]));
    _drawCloudSea(canvas, rect, null, 0.55);

    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);
    canvas.scale(zoom);
    canvas.translate(-cam.dx, -cam.dy);
    final vis = visibleCells();
    _drawGround(canvas, vis, l);
    if (!buildMode && !photoMode) _drawAuraRange(canvas);
    _drawEntities(canvas, vis, l);
    if (!photoMode) _drawFinds(canvas, vis);
    if (!buildMode && !photoMode) _drawReady(canvas, vis);
    _drawLockedZones(canvas);
    if (buildMode) _drawBuildOverlay(canvas, vis);
    for (final p in _particles) {
      canvas.save();
      p.render(canvas);
      canvas.restore();
    }
    canvas.restore();
    if (!photoMode) _drawBubbles(canvas);
    if (!photoMode) _drawPops(canvas);
    super.render(canvas);
  }

  // ------------------------------------------------------------ light management

  /// Soft light on the cells around the selected building.
  void _drawAuraRange(Canvas canvas) {
    final p = grid.placements[selectedPlacement];
    if (p == null) return;
    _drawRange(canvas, p.x, p.y, catalog[p.defId]!);
    _footprint(canvas, p.x, p.y, catalog[p.defId]!, const Color(0xFFFFE9A8));
  }

  void _drawRange(Canvas canvas, int x, int y, BuildingDef d) {
    final a = 0.16 + 0.05 * math.sin(_t * 2.2);
    final x0 = x - auraRange, y0 = y - auraRange, x1 = x + d.w + auraRange, y1 = y + d.h + auraRange;
    Offset g(num x, num y) => gridToWorld(x.clamp(0, kGrid).toDouble(), y.clamp(0, kGrid).toDouble());
    final area = Path()..addPolygon([g(x0, y0), g(x1, y0), g(x1, y1), g(x0, y1)], true);
    canvas.drawPath(area, Paint()..color = const Color(0xFFFFF1C4).withValues(alpha: a));
    canvas.drawPath(
        area,
        Paint()
          ..color = const Color(0xFFFFE9A8).withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / zoom);
  }

  void _drawFinds(Canvas canvas, ({int x0, int x1, int y0, int y1}) v) {
    for (final f in finds) {
      if (f.x < v.x0 || f.x > v.x1 || f.y < v.y0 || f.y > v.y1) continue;
      final ground = gridToWorld(f.x + 0.5, f.y + 0.5);
      // let go by a friend: it drops out of the air and bounces once
      final age = f.friend == null ? null : _fallAge[f.id];
      final air = age == null || calm ? 0.0 : (age < 0.45 ? 90 * (1 - math.pow(age / 0.45, 2)) : 16 * math.sin((age - 0.45) / 0.35 * math.pi).abs() * (1 - (age - 0.45) / 0.35));
      final up = 14 + 4 * math.sin(_t * 2.4 + f.id) + air;
      final c = ground - Offset(0, up);
      final col = resColors[f.res]!;
      canvas.drawOval(Rect.fromCenter(center: ground, width: 22, height: 9), Paint()..color = col.withValues(alpha: 0.28));
      final glow = 17 + 3 * math.sin(_t * 3 + f.id * 1.7) + (f.rare ? 6 : 0);
      canvas.drawCircle(c, glow, Paint()..shader = ui.Gradient.radial(c, glow, [col.withValues(alpha: 0.55), col.withValues(alpha: 0)]));
      if (f.friend != null) {
        // three slow motes that circle upwards, easy to notice from afar
        for (var i = 0; i < 3; i++) {
          final k = calm ? i / 3 : (_t * 0.45 + i / 3 + f.id * 0.13) % 1;
          final a = k * 5 + i * 2.1 + f.id;
          canvas.drawCircle(c + Offset(math.cos(a) * 15, 8 - 34 * k), 2.6 * (1 - k) + 0.6, Paint()..color = Color.lerp(col, const Color(0xFFFFFFFF), 0.5)!.withValues(alpha: 0.9 * math.sin(math.pi * k)));
        }
      }
      paintRes(canvas, f.res, c, f.rare ? 26 : 21);
    }
  }

  /// Lv.4 and 5: a soft ring of light on the ground.
  void _drawLevelRing(Canvas canvas, Placement p) {
    final d = catalog[p.defId]!;
    final c = gridToWorld(p.x + d.w / 2, p.y + d.h / 2);
    final k = 0.5 + 0.5 * math.sin(_t * 1.6 + p.id);
    for (final (grow, a) in [(1.02, 0.34), (1.16, 0.16 + 0.12 * k)]) {
      canvas.drawOval(
          Rect.fromCenter(center: c, width: d.w * kTileW * grow, height: d.h * kTileH * grow),
          Paint()
            ..color = const Color(0xFFFFE9A8).withValues(alpha: a)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    }
  }

  /// Twinkles that grow with the level; Lv.5 also gets a floating halo.
  void _drawLevelSparkle(Canvas canvas, Placement p) {
    final d = catalog[p.defId]!;
    final c = gridToWorld(p.x + d.w / 2, p.y + d.h / 2);
    final n = ((p.level + 1) * (saver ? 0.5 : 1) * math.max(0.4, particleDensity)).round();
    for (var i = 0; i < n; i++) {
      final a = time * 0.5 + p.id + i * 2 * math.pi / n;
      final k = math.pow(math.max(0.0, math.sin(_t * 2.1 + i * 1.9 + p.id)), 2).toDouble();
      if (k < 0.05) continue;
      final at = c + Offset(math.cos(a) * d.w * kTileW * 0.42, -26.0 * d.w * (0.35 + 0.55 * ((i * 0.37) % 1)) + math.sin(a) * d.h * kTileH * 0.30);
      _twinkle(canvas, at, (3.0 + 1.1 * p.level) * k, const Color(0xFFFFF3C4).withValues(alpha: 0.95 * k));
    }
    if (p.level >= kMaxLevelGlow) {
      final h = _aboveBuilding(p) + Offset(0, 22 + 2 * math.sin(_t * 1.8 + p.id));
      canvas.drawOval(
          Rect.fromCenter(center: h, width: 26.0 * d.w + 12, height: 9.0 * d.w + 4),
          Paint()
            ..color = const Color(0xFFFFE08A).withValues(alpha: 0.75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6);
    }
  }

  void _twinkle(Canvas canvas, Offset at, double s, Color color) {
    final q = s * 0.22;
    final star = Path()
      ..addPolygon([
        at + Offset(0, -s), at + Offset(q, -q), at + Offset(s, 0), at + Offset(q, q), //
        at + Offset(0, s), at + Offset(-q, q), at + Offset(-s, 0), at + Offset(-q, -q),
      ], true);
    canvas.drawPath(star, Paint()..color = color);
  }

  /// Bubble over every building that has something to pick up.
  void _drawReady(Canvas canvas, ({int x0, int x1, int y0, int y1}) v) {
    for (final e in harvests.entries) {
      final p = grid.placements[e.key];
      if (p == null || p.x > v.x1 + 1 || p.x + 3 < v.x0 || p.y > v.y1 + 1 || p.y + 3 < v.y0) continue;
      final res = Res.values.lastWhere((r) => e.value[r] > 0);
      final c = _aboveBuilding(p) - Offset(0, 3 * math.sin(_t * 2 + p.id));
      final s = 1 / math.max(zoom, 0.6);
      canvas.drawCircle(c, 17 * s, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.92));
      canvas.drawCircle(
          c,
          17 * s,
          Paint()
            ..color = resColors[res]!
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * s);
      paintRes(canvas, res, c, 21 * s);
    }
  }

  void _drawPops(Canvas canvas) {
    for (final p in _pops) {
      final t = p.age / _Pop.life;
      final at = worldToScreen(p.at) - Offset(0, 46 * t);
      final fade = t > 0.65 ? (1 - t) / 0.35 : 1.0;
      final tp = TextPainter(
        text: TextSpan(
            text: p.text,
            style: TextStyle(color: Lumi.ink.withValues(alpha: fade), fontSize: 14, fontWeight: FontWeight.w800)),
        textDirection: TextDirection.ltr,
      )..layout();
      final r = Rect.fromCenter(center: at, width: tp.width + 22, height: tp.height + 10);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(14)),
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.92 * fade));
      tp.paint(canvas, r.topLeft + const Offset(11, 5));
    }
  }

  Path _zonePath(int zx, int zy, {double grow = 0}) {
    final x0 = zx * kZoneCells - grow, y0 = zy * kZoneCells - grow;
    final x1 = (zx + 1) * kZoneCells + grow, y1 = (zy + 1) * kZoneCells + grow;
    return Path()
      ..addPolygon([gridToWorld(x0, y0), gridToWorld(x1, y0), gridToWorld(x1, y1), gridToWorld(x0, y1)], true);
  }

  void _drawGround(Canvas canvas, ({int x0, int x1, int y0, int y1}) v, Lighting l) {
    final grass = Paint()..colorFilter = l.filter;
    final side = Paint()..colorFilter = l.filter;
    for (var zy = 0; zy < kZonesPerSide; zy++) {
      for (var zx = 0; zx < kZonesPerSide; zx++) {
        final id = zoneId(zx, zy);
        if (!grid.unlocked.contains(id) && !_dissolving.containsKey(id)) continue;
        // cull whole zones outside the view
        if ((zx + 1) * kZoneCells < v.x0 || zx * kZoneCells > v.x1) continue;
        if ((zy + 1) * kZoneCells < v.y0 || zy * kZoneCells > v.y1) continue;
        // earthy cliff under the two front edges when nothing is in front
        final frontX = zx + 1 >= kZonesPerSide || !grid.unlocked.contains(zoneId(zx + 1, zy));
        final frontY = zy + 1 >= kZonesPerSide || !grid.unlocked.contains(zoneId(zx, zy + 1));
        final x1 = (zx + 1) * kZoneCells.toDouble(), y1 = (zy + 1) * kZoneCells.toDouble();
        final x0 = zx * kZoneCells.toDouble(), y0 = zy * kZoneCells.toDouble();
        const depth = 46.0;
        if (frontX) {
          final a = gridToWorld(x1, y0), b = gridToWorld(x1, y1);
          side.shader = ui.Gradient.linear(a, a + const Offset(0, depth), [const Color(0xFFC9A68F), const Color(0xFF8F7AA8)]);
          canvas.drawPath(Path()..addPolygon([a, b, b + const Offset(0, depth), a + const Offset(0, depth * 0.7)], true), side);
        }
        if (frontY) {
          final a = gridToWorld(x0, y1), b = gridToWorld(x1, y1);
          side.shader = ui.Gradient.linear(a, a + const Offset(0, depth), [const Color(0xFFB99784), const Color(0xFF7E6B99)]);
          canvas.drawPath(Path()..addPolygon([a, b, b + const Offset(0, depth), a + const Offset(0, depth * 0.7)], true), side);
        }
        final top = gridToWorld(x0, y0), bottom = gridToWorld(x1, y1);
        grass.shader = ui.Gradient.linear(top, bottom, [const Color(0xFFC6E6A0), const Color(0xFFA9D68A)]);
        canvas.drawPath(_zonePath(zx, zy), grass);
      }
    }
    // soft clover dots so the lawn is not flat (only visible cells, never widgets)
    if (zoom > 0.6) {
      final dot = Paint()..color = const Color(0xFF9ACB78).withValues(alpha: 0.55);
      for (var y = v.y0; y <= v.y1; y++) {
        for (var x = v.x0; x <= v.x1; x++) {
          if (!grid.isOpen(x, y) || grid.occupantAt(x, y) != null) continue;
          final h = (x * 73856093 ^ y * 19349663) & 1023;
          if (h % 5 != 0) continue;
          final c = gridToWorld(x + (h % 7) / 7, y + (h % 11) / 11);
          canvas.drawOval(Rect.fromCenter(center: c, width: 6, height: 3), dot);
        }
      }
    }
  }

  void _drawCloudSea(Canvas canvas, Rect screenRect, Path? clip, double opacity, {double dissolve = 0, Object? key}) {
    final prog = shaders.cloud;
    final paint = Paint();
    if (prog != null) {
      final sh = _shaders.of(key ?? 'sky', prog);
      final origin = clip == null ? cam - Offset(size.x / 2, size.y / 2) / zoom : Offset.zero;
      sh
        ..setFloat(0, screenRect.width)
        ..setFloat(1, screenRect.height)
        ..setFloat(2, _t)
        ..setFloat(3, origin.dx)
        ..setFloat(4, origin.dy)
        ..setFloat(5, clip == null ? zoom : 1.0)
        ..setFloat(6, light.night)
        ..setFloat(7, dissolve);
      paint.shader = sh;
    } else {
      final n = light.night;
      paint.color = Color.lerp(const Color(0xFFF7F0FA), const Color(0xFF4A4578), n)!
          .withValues(alpha: 1 - dissolve);
    }
    if (clip != null) {
      canvas.save();
      canvas.clipPath(clip);
      canvas.drawRect(clip.getBounds(), paint..color = paint.color.withValues(alpha: 1));
      canvas.restore();
    } else {
      canvas.saveLayer(screenRect, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
      canvas.drawRect(screenRect, paint);
      canvas.restore();
    }
  }

  void _drawLockedZones(Canvas canvas) {
    for (final id in allZones()) {
      final dis = _dissolving[id];
      if (grid.unlocked.contains(id) && dis == null) continue;
      final z = zoneXY(id);
      final path = _zonePath(z.zx, z.zy, grow: 0.6);
      _drawCloudSea(canvas, path.getBounds(), path, 1, dissolve: dis ?? 0, key: id);
      if (dis != null || photoMode) continue;
      final c = gridToWorld(z.zx * kZoneCells + 6.0, z.zy * kZoneCells + 6.0);
      final can = canUnlockZone(id, grid.unlocked);
      final label = can ? '${zoneNames[id]}\n${zoneCosts[id]} 星光' : '${zoneNames[id]}\n先解鎖旁邊的區域';
      _label(canvas, c, label, can ? const Color(0xFF9C84D6) : const Color(0xFFB8AFC6), big: zoneTier(id) == ZoneTier.corner);
    }
  }

  void _label(Canvas canvas, Offset c, String text, Color color, {bool big = false}) {
    final tp = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(color: color, fontSize: big ? 26 : 22, fontWeight: FontWeight.w800, height: 1.25)),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    final r = Rect.fromCenter(center: c, width: tp.width + 36, height: tp.height + 18);
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(22)),
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.82));
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  void _drawEntities(Canvas canvas, ({int x0, int x1, int y0, int y1}) v, Lighting l) {
    final items = <(double, int, Object)>[];
    for (final p in grid.placements.values) {
      final d = catalog[p.defId];
      if (d == null) continue;
      if (p.x + d.w < v.x0 || p.x > v.x1 || p.y + d.h < v.y0 || p.y > v.y1) continue;
      if (p.id == movingPlacement) continue;
      items.add(((p.x + d.w - 1 + p.y + d.h - 1).toDouble(), 0, p));
    }
    for (final a in actors) {
      if (a.mode == CreatureMode.held) continue;
      if (a.x < v.x0 - 1 || a.x > v.x1 + 1 || a.y < v.y0 - 1 || a.y > v.y1 + 1) continue;
      items.add((a.x.floor() + a.y.floor() + 0.5, 1, a));
    }
    // equal depth must not depend on the sorting method: neighbours would swap places
    int tie(Object o) => o is Placement ? o.id : actors.indexOf(o as CreatureActor);
    items.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : (a.$2 != b.$2 ? a.$2.compareTo(b.$2) : tie(a.$3).compareTo(tie(b.$3))));
    for (final it in items) {
      final o = it.$3;
      if (o is Placement) {
        if (o.level >= 4) _drawLevelRing(canvas, o);
        _drawBuilding(canvas, o, l);
        if (o.level > 1 && !lowDetail) _drawLevelSparkle(canvas, o);
      } else if (o is CreatureActor) {
        _drawCreature(canvas, o, l);
      }
    }
  }

  /// Decode size for the current zoom: half-size frames when zoomed out.
  int get _down => lowDetail || saver || zoom * pixelRatio < 1.35 ? 2 : 1;

  /// Picture and light of a kind of building for this moment. Both are switched
  /// together and only when both are ready; until then the pair shown last stays.
  @visibleForTesting
  ({ui.Image image, ui.Image? light, double glow})? loopFrame(BuildingDef d, SpriteMeta meta, bool lit) {
    loops.see(LoopNeed(d.id, meta.res, meta.frames, lit: lit), time);
    final plan = loops.planOf(d.id), n = meta.frames, s = _shownLoops[d.id] ??= LoopShown();
    // first of all one complete pair for every building, then the rest of the loops
    final first = s.base == null || (lit && s.light == null);
    final still = calm || first || plan.step >= n;
    final i = still ? 0 : ((time * meta.fps).floor() % n) ~/ plan.step * plan.step;
    String base(int k) => textureKey(d.framePath(k), plan.down);
    String light(int k) => textureKey(d.emitPath(k), plan.lightDown);
    final b = textures.get(base(i)), e = lit ? textures.get(light(i)) : null;
    if (!still) {
      // two frames ahead, so playback never waits for a decode
      for (var k = 1; k <= 2; k++) {
        final next = (i + k * plan.step) % n ~/ plan.step * plan.step;
        textures.request(base(next));
        if (lit) textures.request(light(next));
      }
    }
    if (b != null && (!lit || e != null)) {
      s.base = base(i);
      s.light = lit ? light(i) : null;
    }
    ui.Image? take(String? key) => key == null ? null : textures.get(key, request: false);
    var image = take(s.base);
    final lamp = lit ? take(s.light) : null;
    // nothing complete yet: the picture alone, the light fades in when it is there
    if (image == null) {
      image = b ?? textures.get(base(0));
      s.base = s.light = null;
    }
    if (s.at != time) {
      final dt = s.at < 0 ? 0.0 : math.min(0.1, time - s.at);
      s.glow = lamp == null ? 0 : math.min(1, s.glow + dt / 0.6);
      s.at = time;
    }
    return image == null ? null : (image: image, light: lamp, glow: s.glow);
  }

  void _drawBuilding(Canvas canvas, Placement p, Lighting l, {double alpha = 1, bool ghost = false}) {
    final d = catalog[p.defId]!;
    final centre = gridToWorld(p.x + d.w / 2, p.y + d.h / 2);
    final shadow = Paint()..color = const Color(0xFF6E5A8A).withValues(alpha: 0.16 * alpha);
    canvas.drawOval(Rect.fromCenter(center: centre + const Offset(0, 4), width: d.w * kTileW * 0.92, height: d.h * kTileH * 0.92),
        shadow);
    final meta = metaFor(d);
    final pop = _placePop[p.id];
    final popScale = pop == null ? 1.0 : 1 + 0.12 * math.sin(pop * math.pi);
    final frame = meta == null ? null : loopFrame(d, meta, d.hasEmissive && l.glow > 0);
    if (meta == null || frame == null) {
      _silhouette(canvas, d, centre, l, alpha);
      return;
    }
    // measured in pixels of the full picture, whatever size was decoded
    final scale = (kTileW / meta.tileW) * popScale;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(p.flipped ? -scale : scale, scale);
    canvas.translate(-meta.anchorX, -meta.anchorY);
    final side = meta.res.toDouble(), img = frame.image, lamp = frame.light;
    final whole = Rect.fromLTWH(0, 0, side, side);
    Rect all(ui.Image i) => Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());
    final prog = shaders.dayNight;
    if (prog != null && lamp != null && alpha >= 1) {
      final sh = _shaders.of(('light', p.id), prog)
        ..setFloat(0, side)
        ..setFloat(1, side)
        ..setFloat(2, l.r)
        ..setFloat(3, l.g)
        ..setFloat(4, l.b)
        ..setFloat(5, l.sat)
        ..setFloat(6, l.glow * frame.glow)
        ..setFloat(7, calm ? 0 : (time * 1.7 + p.id * 0.9) % (2 * math.pi))
        ..setFloat(8, 0.03)
        ..setImageSampler(0, img, filterQuality: _smooth)
        ..setImageSampler(1, lamp, filterQuality: FilterQuality.low);
      canvas.drawRect(whole, Paint()..shader = sh);
    } else {
      final paint = Paint()
        ..colorFilter = l.filter
        ..filterQuality = _smooth
        ..color = Color.fromRGBO(0, 0, 0, alpha);
      canvas.drawImageRect(img, all(img), whole, paint);
      if (lamp != null) {
        // fallback glow: additive emissive layer, still only where the mask is
        canvas.drawImageRect(
            lamp,
            all(lamp),
            whole,
            Paint()
              ..blendMode = BlendMode.plus
              ..filterQuality = FilterQuality.low
              ..color = Color.fromRGBO(0, 0, 0, math.min(1, l.glow * 0.7) * frame.glow * alpha));
      }
    }
    if (d.category == 'water' && shaders.water != null && !lowDetail && !saver && alpha >= 1) {
      final sh = _shaders.of(('water', p.id), shaders.water!)
        ..setFloat(0, side)
        ..setFloat(1, side)
        ..setFloat(2, _t)
        ..setFloat(3, 0.55)
        ..setImageSampler(0, img, filterQuality: _smooth);
      canvas.drawRect(whole, Paint()
        ..shader = sh
        ..blendMode = BlendMode.plus);
    }
    canvas.restore();
  }

  /// Thin bright windows shimmer when a picture is shrunk without smoothing.
  FilterQuality get _smooth => kIsWeb ? FilterQuality.low : FilterQuality.medium;

  /// Soft pastel silhouette for a building whose frames are missing or not
  /// decoded yet (or evicted by the texture budget): never a crash, never a hole.
  void _silhouette(Canvas canvas, BuildingDef d, Offset c, Lighting l, double alpha) {
    final pal = _palette[d.palette] ?? const Color(0xFFEDE6F6);
    final w = d.w * kTileW * 0.62, h = d.w * kTileH * 1.9;
    final pulse = 0.85 + 0.15 * math.sin(_t * 2 + d.id.length);
    final r = RRect.fromRectAndCorners(Rect.fromLTWH(c.dx - w / 2, c.dy - h, w, h),
        topLeft: Radius.circular(w * 0.45), topRight: Radius.circular(w * 0.45),
        bottomLeft: const Radius.circular(10), bottomRight: const Radius.circular(10));
    canvas.drawRRect(
        r,
        Paint()
          ..colorFilter = l.filter
          ..shader = ui.Gradient.linear(r.outerRect.topCenter, r.outerRect.bottomCenter,
              [Color.lerp(pal, const Color(0xFFFFFFFF), 0.5)!.withValues(alpha: 0.85 * alpha * pulse), pal.withValues(alpha: 0.7 * alpha)]));
  }

  static const _palette = <String, Color>{
    'cream': Color(0xFFF7E8D6), 'strawberry': Color(0xFFF4C1CF), 'mint': Color(0xFFCDE8D5),
    'lavender': Color(0xFFDCCFF4), 'sky': Color(0xFFCFE0F4), 'peach': Color(0xFFF4CDBB),
    'vanilla': Color(0xFFF8E4A8), 'moon': Color(0xFFD7D2F0),
  };

  /// Picture of a friend for this moment. When a device is too slow to have the
  /// exact frame ready, the frame drawn last stays, and before that the first
  /// frame of the idle loop; the coloured dot is only for the very first second.
  @visibleForTesting
  (ui.Image, SpriteMeta)? frameOf(CreatureActor a) {
    final dir = a.creature.dir;
    if (!a.creature.moving) {
      final img = textures.get(textureKey(a.creature.still, 1));
      final meta = a.idleMeta;
      return img == null || meta == null ? null : (img, meta);
    }
    String two(int i) => i.toString().padLeft(2, '0');
    final move = a.moveMeta, idle = a.idleMeta;
    String? stem;
    if (move != null && a.mode == CreatureMode.walk && a.hasMoveFrames) stem = '${a.moveKind}_${a.dir}';
    if (move != null && a.mode == CreatureMode.interact && a.hasInteractFrames) stem = 'interact';
    final (String, SpriteMeta)? want;
    if (stem != null) {
      want = (textureKey('$dir/island/${stem}_${two((a.animT * move!.fps).floor() % move.frames)}.webp', 1), move);
    } else if (idle != null) {
      final clip = a.mode == CreatureMode.sit ? 'sleep' : 'idle';
      final n = _clip(clip)?.frames ?? idle.frames;
      want = (textureKey('$dir/anim_${clip}_${two((a.animT * 10).floor() % n)}.webp', 1), idle);
    } else {
      want = null;
    }
    if (want != null) {
      final img = textures.get(want.$1);
      if (img != null) {
        a.shown = want;
        return (img, want.$2);
      }
    }
    final last = a.shown;
    if (last != null) {
      final img = textures.get(last.$1, request: false);
      if (img != null) return (img, last.$2);
    }
    if (idle == null) return null;
    final first = textures.get(textureKey('$dir/anim_idle_00.webp', 1));
    return first == null ? null : (first, idle);
  }

  void _drawCreature(Canvas canvas, CreatureActor a, Lighting l) {
    final c = a.creature;
    final light = l.forFriends.filter;
    final feet = gridToWorld(a.x, a.y);
    // a friend with one picture walks in little hops, never gliding, and breathes when calm
    final step = c.moving ? null : portraitStep(a.animT, walking: a.mode == CreatureMode.walk, still: c.stillAsleep);
    final hopY = math.sin(a.hop * math.pi) * 14 + (step?.up ?? 0);
    canvas.drawOval(Rect.fromCenter(center: feet, width: 30 - hopY * 0.6, height: 13 - hopY * 0.25),
        Paint()..color = const Color(0xFF6E5A8A).withValues(alpha: 0.22));
    final shown = frameOf(a);
    if (shown == null) {
      // silhouette: a soft puff in the creature's colour
      final p = Paint()
        ..colorFilter = light
        ..color = c.main.withValues(alpha: 0.85);
      canvas.drawCircle(feet - Offset(0, 18 + hopY), 16, p);
      return;
    }
    final (img, meta) = shown;
    final scale = (kTileW / math.sqrt2) * kCreatureScale / meta.ppu;
    canvas.save();
    canvas.translate(feet.dx, feet.dy - hopY);
    final squash = 1 + 0.06 * math.sin(a.hop * math.pi * 2);
    if (step != null) {
      canvas.rotate(step.tilt);
      final left = a.dir == 'fl' || a.dir == 'bl';
      canvas.scale((left == c.stillFacesLeft ? 1 : -1) * (2 - step.stretch), step.stretch);
    }
    canvas.scale(scale / squash, scale * squash);
    canvas.translate(-meta.anchorX, -meta.anchorY);
    canvas.drawImage(img, Offset.zero, Paint()
      ..colorFilter = light
      ..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  void _drawBuildOverlay(Canvas canvas, ({int x0, int x1, int y0, int y1}) v) {
    // faint grid on open cells (visible range only)
    final line = Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / zoom;
    for (var y = v.y0; y <= v.y1 + 1; y++) {
      canvas.drawLine(gridToWorld(v.x0.toDouble(), y.toDouble()), gridToWorld(v.x1 + 1.0, y.toDouble()), line);
    }
    for (var x = v.x0; x <= v.x1 + 1; x++) {
      canvas.drawLine(gridToWorld(x.toDouble(), v.y0.toDouble()), gridToWorld(x.toDouble(), v.y1 + 1.0), line);
    }
    if (selectedPlacement != null && grid.placements[selectedPlacement] != null && ghostDef == null) {
      final p = grid.placements[selectedPlacement]!;
      final d = catalog[p.defId]!;
      _footprint(canvas, p.x, p.y, d, const Color(0xFFFFE9A8));
    }
    final d = ghostDef;
    if (d == null) return;
    final ok = ghostProblem == PlaceProblem.none;
    _drawRange(canvas, ghostX, ghostY, d);
    // mint footprint when it fits, pink warning frame when it doesn't
    _footprint(canvas, ghostX, ghostY, d, ok ? const Color(0xFFA6E3C2) : const Color(0xFFF59AB5));
    final ghost = Placement(id: -1, defId: d.id, x: ghostX, y: ghostY, flipped: ghostFlip);
    _drawBuilding(canvas, ghost, light, alpha: 0.72, ghost: true);
  }

  void _footprint(Canvas canvas, int x, int y, BuildingDef d, Color color) {
    for (var dy = 0; dy < d.h; dy++) {
      for (var dx = 0; dx < d.w; dx++) {
        final cx = x + dx, cy = y + dy;
        final bad = !IslandGrid.inBounds(cx, cy) || !grid.isOpen(cx, cy) ||
            (grid.occupantAt(cx, cy) != null && grid.occupantAt(cx, cy) != movingPlacement && color != const Color(0xFFFFE9A8));
        final c = bad ? const Color(0xFFF59AB5) : color;
        final path = Path()
          ..addPolygon([
            gridToWorld(cx.toDouble(), cy.toDouble()),
            gridToWorld(cx + 1.0, cy.toDouble()),
            gridToWorld(cx + 1.0, cy + 1.0),
            gridToWorld(cx.toDouble(), cy + 1.0),
          ], true);
        canvas.drawPath(path, Paint()..color = c.withValues(alpha: 0.45));
        canvas.drawPath(
            path,
            Paint()
              ..color = c
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.2 / zoom);
      }
    }
  }

  void _drawBubbles(Canvas canvas) {
    for (final a in actors) {
      final feetScreen = a.mode == CreatureMode.held && a.heldAt != null
          ? a.heldAt!
          : worldToScreen(gridToWorld(a.x, a.y));
      if (a.mode == CreatureMode.held && a.heldAt != null) {
        // the picked-up creature is drawn in screen space, under the finger
        canvas.save();
        canvas.translate(a.heldAt!.dx, a.heldAt!.dy);
        canvas.scale(zoom);
        canvas.translate(-gridToWorld(a.x, a.y).dx, -gridToWorld(a.x, a.y).dy);
        _drawCreature(canvas, a, light);
        canvas.restore();
      }
      final b = a.bubble;
      if (b == null) continue;
      final tp = TextPainter(
        text: TextSpan(text: b, style: const TextStyle(color: Lumi.ink, fontSize: 13, height: 1.3)),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: 170);
      final top = feetScreen - Offset(0, 76 * zoom + 16 + tp.height);
      final r = Rect.fromCenter(center: top, width: tp.width + 20, height: tp.height + 12);
      final fade = a.bubbleT < 0.4 ? a.bubbleT / 0.4 : 1.0;
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(14)),
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.93 * fade));
      canvas.drawPath(
          Path()
            ..moveTo(r.center.dx - 6, r.bottom)
            ..lineTo(r.center.dx, r.bottom + 7)
            ..lineTo(r.center.dx + 6, r.bottom),
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.93 * fade));
      tp.paint(canvas, r.topLeft + const Offset(10, 6));
    }
  }

  @override
  void onRemove() {
    _shaders.clear();
    textures.dispose();
    super.onRemove();
  }
}
