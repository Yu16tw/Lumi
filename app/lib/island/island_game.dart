import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flame/particles.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../core/festival.dart';
import '../core/look.dart';
import '../core/noel.dart';
import '../core/economy/repo.dart' show FoundItem;
import '../core/economy/rules.dart' show Bundle, Res, kAuraRange;
import '../core/island.dart';
import '../core/texture_cache.dart';
import '../data.dart';
import '../core/themes.dart';
import '../core/theatre.dart';
import '../core/weather.dart';
import '../core/decor.dart';
import '../core/dev_sandbox.dart';
import 'decor_layer.dart';
import 'friend_brain.dart';
import 'keeper_acts.dart';
import '../widgets/res_ui.dart' show paintRes, resColors;
import 'day_phase.dart';
import '../core/ground_history.dart';
import 'ground_life.dart';
import 'ground_paint.dart';
import 'ground_tone.dart';
import 'terrain_edges.dart';
import 'hit.dart';
import 'iso.dart';
import 'loops.dart';
import 'festival_paint.dart';
import 'garland.dart';
import 'snow_fall.dart';
import 'text_cache.dart';
import 'moods.dart';
import 'roaming.dart';
import 'scenery.dart';
import 'camera_glide.dart';
import 'bloom.dart';
import 'cinema.dart';
import 'cloud_shadow.dart';
import 'contact_shadow.dart';
import 'weather_paint.dart';

export 'day_phase.dart';
export 'iso.dart';

/// 雲海空島 game. Nothing here is a Flutter widget: the 2,304 cells, the
/// buildings and the creatures are painted straight onto one canvas, culled
/// to the viewport (+2 cells), depth-sorted, and lit for the time of day.
/// Coordinates, heights and who covers whom: iso.dart.
/// Far enough away to see the whole island on a phone.
const kMinZoom = 0.10;
const kMaxZoom = 2.0;
const kLowDetailZoom = 0.55;
const kCullBuffer = 2;

/// One creature unit (the Blender model) in building units: a 1.8-unit
/// fluffball stands about door-high next to the cloud cottage.
const kCreatureScale = 0.34;

/// Cells that one cycle of steps covers.
const kStride = 1.5;
/// So many friends stroll at the same time at most.
const kMostWalking = 6;

/// Level at which a building gets its floating halo.
const kMaxLevelGlow = 5;

class Lighting {
  final Color sky1, sky2;
  final double r, g, b, sat, glow, night;

  /// Corrections of the ground per material (see ground_tone.dart).
  final GroundTone tone;
  /// The colour grade of the hour and the colour of its distant air.
  final Grade grade;
  final Color haze;
  /// Clouds, direction of the light and corners (cinema.dart).
  final HourMood mood;
  const Lighting(this.sky1, this.sky2, this.r, this.g, this.b, this.sat, this.glow, this.night,
      [this.tone = GroundTone.day, this.grade = Grade.none, this.haze = const Color(0xFFDCE9F5), this.mood = HourMood.day]);
  static const table = {
    DayPhase.dawn: Lighting(Color(0xFFF9D9E3), Color(0xFFFFF1DE), 1.02, 0.93, 0.95, 0.96, 0.45, 0.15, GroundTone.dawn,
        Grade(0.035, 0.015, 0.025, 0.915, 0.975, 0.955, 1.0), Color(0xFFF9DDE0), HourMood.dawn),
    DayPhase.day: Lighting(Color(0xFFCFE6F5), Color(0xFFFFF4E8), 1, 1, 1, 1, 0.0, 0.0, GroundTone.day,
        Grade(0.012, 0.012, 0.020, 1.0, 0.992, 0.968, 1.0)),
    DayPhase.dusk: Lighting(Color(0xFFF3BFA8), Color(0xFFD9C9F2), 1.04, 0.86, 0.82, 0.92, 0.85, 0.35, GroundTone.dusk,
        Grade(0.045, 0.022, 0.044, 0.895, 0.955, 0.965, 1.06), Color(0xFFF0CBBB), HourMood.dusk),
    DayPhase.night: Lighting(Color(0xFF1E1D3D), Color(0xFF4A3F78), 0.44, 0.47, 0.72, 0.78, 1.6, 1.0, GroundTone.night,
        Grade(0.018, 0.020, 0.050, 1.020, 1.040, 1.020, 0.95), Color(0xFF3A3768), HourMood.night),
  };

  /// The same hours under the 雪絨 look: snow is brighter than grass, so the
  /// light is a little softer, and the night turns lavender with warm lamps.
  static const snow = <DayPhase, Lighting>{
    DayPhase.dawn: Lighting(Color(0xFFF4D7E5), Color(0xFFFFF4E8), 0.96, 0.93, 0.95, 0.96, 0.45, 0.15, GroundTone.dawn,
        Grade(0.035, 0.015, 0.025, 0.915, 0.975, 0.955, 1.0), Color(0xFFF9DDE0), HourMood.dawn),
    DayPhase.day: Lighting(Color(0xFFD8E7F5), Color(0xFFFFF4E8), 1.00, 0.99, 0.98, 1, 0.0, 0.0, GroundTone.day,
        Grade(0.012, 0.012, 0.020, 1.0, 0.992, 0.968, 1.0)),
    DayPhase.dusk: Lighting(Color(0xFFF4CDBB), Color(0xFFD9C9F2), 0.97, 0.86, 0.84, 0.94, 0.85, 0.35, GroundTone.dusk,
        Grade(0.045, 0.022, 0.044, 0.895, 0.955, 0.965, 1.06), Color(0xFFF0CBBB), HourMood.dusk),
    DayPhase.night: Lighting(Color(0xFF2A2850), Color(0xFF6A5E9C), 0.50, 0.50, 0.73, 0.84, 1.6, 1.0, GroundTone.night,
        Grade(0.018, 0.020, 0.050, 1.020, 1.040, 1.020, 0.95), Color(0xFF3A3768), HourMood.night),
  };

  static Map<DayPhase, Lighting> of(IslandLook look) => look == IslandLook.snowyChristmas ? snow : table;

  static Lighting lerp(Lighting a, Lighting b, double t) {
    double n(double x, double y) => x + (y - x) * t;
    return Lighting(Color.lerp(a.sky1, b.sky1, t)!, Color.lerp(a.sky2, b.sky2, t)!, n(a.r, b.r), n(a.g, b.g), n(a.b, b.b), n(a.sat, b.sat), n(a.glow, b.glow), n(a.night, b.night), GroundTone.lerp(a.tone, b.tone, t),
        Grade.lerp(a.grade, b.grade, t), Color.lerp(a.haze, b.haze, t)!, HourMood.lerp(a.mood, b.mood, t));
  }

  /// Friends stay easier to see in the dark than the scenery: brown and navy fur
  /// would turn into a muddy grey under the full night tint.
  Lighting get forFriends {
    double up(double v) => v < 1 ? v + (1 - v) * 0.34 : v;
    return Lighting(sky1, sky2, up(r), up(g), up(b), up(sat), glow, night, tone, grade, haze, mood);
  }

  /// The light of the hour, then its grade, as one colour matrix.
  ColorFilter get filter => hazed(0);

  /// [filter], with [mist] of the air colour mixed in: things far away.
  ColorFilter hazed(double mist) {
    const lum = [0.2126, 0.7152, 0.0722];
    double saturate(int row, int col, double s) => lum[col] * (1 - s) + (row == col ? s : 0);
    final tint = [r, g, b], gain = [grade.gainR, grade.gainG, grade.gainB], lift = [grade.liftR, grade.liftG, grade.liftB];
    final air = [haze.r, haze.g, haze.b];
    final m = List<double>.filled(20, 0);
    for (var row = 0; row < 3; row++) {
      final scale = gain[row] * (1 - lift[row]) * (1 - mist);
      for (var col = 0; col < 3; col++) {
        var v = 0.0;
        for (var k = 0; k < 3; k++) {
          v += saturate(row, k, grade.sat) * tint[k] * saturate(k, col, sat);
        }
        m[row * 5 + col] = v * scale;
      }
      m[row * 5 + 4] = 255 * (lift[row] * (1 - mist) + air[row] * mist);
    }
    m[18] = 1;
    return ColorFilter.matrix(m);
  }
}

/// The snow that lies on a building (art/pipeline/snow_layers.py).
String snowAsset(String id) => 'assets/snow/$id.webp';

/// Grade of an hour: [liftR].. colours the shadows, [gainR].. holds the highlights
/// below white, [sat] is the saturation on top of the light.
class Grade {
  final double liftR, liftG, liftB, gainR, gainG, gainB, sat;
  const Grade(this.liftR, this.liftG, this.liftB, this.gainR, this.gainG, this.gainB, this.sat);
  static const none = Grade(0, 0, 0, 1, 1, 1, 1);

  static Grade lerp(Grade a, Grade b, double t) {
    double n(double x, double y) => x + (y - x) * t;
    return Grade(n(a.liftR, b.liftR), n(a.liftG, b.liftG), n(a.liftB, b.liftB), n(a.gainR, b.gainR), n(a.gainG, b.gainG), n(a.gainB, b.gainB), n(a.sat, b.sat));
  }

  (double, double, double, double, double, double, double) get _all => (liftR, liftG, liftB, gainR, gainG, gainB, sat);
  @override
  bool operator ==(Object other) => other is Grade && other._all == _all;
  @override
  int get hashCode => _all.hashCode;
}

// ---------------------------------------------------------------- sprite meta

class SpriteMeta {
  final double anchorX, anchorY, tileW, ppu;
  final int frames, fps, res;
  const SpriteMeta({this.anchorX = 0, this.anchorY = 0, this.tileW = 0, this.ppu = 0, this.frames = 12,
      this.fps = 12, this.res = 512});
}

class Shaders {
  ui.FragmentProgram? cloud, dayNight, water, fall, terrace;
  bool failed = false;

  static Future<Shaders> load() async {
    final s = Shaders();
    try {
      s.cloud = await ui.FragmentProgram.fromAsset('shaders/cloud_sea.frag');
      s.dayNight = await ui.FragmentProgram.fromAsset('shaders/day_night_emissive.frag');
      s.water = await ui.FragmentProgram.fromAsset('shaders/water_shimmer.frag');
      s.fall = await ui.FragmentProgram.fromAsset('shaders/waterfall.frag');
      s.terrace = await ui.FragmentProgram.fromAsset('shaders/terrace_fall.frag');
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
/// Floating friends never touch the ground and drift in slow waves.
({double up, double stretch, double tilt}) portraitStep(double t, {required bool walking, bool still = false, bool floats = false}) {
  if (floats) {
    final up = 9 + 3.5 * math.sin(t * 1.7);
    return (up: up, stretch: 1 + 0.014 * math.sin(t * 1.7 + 1), tilt: (walking ? 0.05 : 0.02) * math.sin(t * 0.85));
  }
  if (!walking || still) return (up: 0, stretch: 1 + 0.016 * math.sin(t * (still ? 1.4 : 2.1)), tilt: 0);
  final p = (t % 0.44) / 0.44;
  final air = math.sin(math.pi * p);
  final side = (t / 0.44).floor().isEven ? 1 : -1;
  return (up: 6.5 * air, stretch: 0.95 + 0.09 * air, tilt: side * 0.055 * air);
}

/// Little signs above the head: drawn, not typed.
enum Sign { heart, note, spark, sleep }

class FriendShown {
  final String stem, base;
  final String? light;
  final SpriteMeta meta;
  const FriendShown(this.stem, this.base, this.light, this.meta);
}

class CreatureActor {
  CreatureActor(this.creature, this.x, this.y);
  final Creature creature;
  String get id => creature.id;
  double x, y; // continuous grid coordinates of the feet (cell centre = +0.5)
  CreatureMode mode = CreatureMode.idle;
  String dir = 'fl';
  List<math.Point<int>> path = [];

  /// What was drawn last; kept until the next picture has arrived.
  FriendShown? shown;

  /// Waiting for the first picture of a walk; nobody slides on a standing picture.
  double waitsForWalk = 0;
  double animT = 0, hop = 0, bubbleT = 0, nextWander = 3, interactT = 0;

  /// What it does at the end of its walk, for how long, and at which building.
  Stroll? stroll;
  Stop? stop;
  double stopT = 0;
  int? visiting;
  Sign? sign;
  double signT = 0, sinceStep = 0;
  bool leftFoot = false;
  String? bubble;
  String? pendingFriend; // walking over to play with this creature
  int strollsFirst = 0; // after the daily place, a couple of strolls
  int? sittingOn;
  Offset? heldAt; // screen position while picked up
  String moveKind = 'walk';
  bool hasMoveFrames = false;
  bool hasInteractFrames = false;
  SpriteMeta? moveMeta;
  SpriteMeta? idleMeta;

  math.Point<int> get cell => math.Point(x.floor(), y.floor());
  FriendHabit get habit => friendHabits[id] ?? const FriendHabit();
  bool get floats => habit.floats;
  void show(Sign s, [double seconds = 1.6]) {
    sign = s;
    signT = seconds;
  }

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

  /// Where the bubble that was just taken floated; it melts away there.
  final Offset? bubble;
  double age = 0;
  _Pop(this.at, this.text, this.res, {this.bubble});
}

/// Half of the 48 dp a bubble takes a finger, and the wood line around it.
const kBubbleReach = 24.0;
const _bubbleWood = Color(0xFFB98D66);

/// The browser gets 96 MB of pictures in all; the scenery around the island keeps
/// about 13 MB of them outside this cache.
const kWebPictureBytes = 80 << 20;

/// What a page over the island may use of them: a friend's room needs 4 MB for
/// its sixteen pictures, and the faces and buildings of a list a little more.
const kWebPageBytes = 8 << 20;

const kOpeningZoom = 0.8, kOpeningSeconds = 5.0;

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
    this.ownLines,
    TextureCache<ui.Image>? textures,
    Future<ui.Image?> Function(String asset)? loadGround,
  }) : groundArt = GroundPainter(loadGround ?? loadAssetImage),
       _loadPicture = loadGround ?? loadAssetImage,
       textures = textures ?? (kIsWeb ? imageTextureCache(budgetBytes: kWebPictureBytes) : imageTextureCache()) {
    // Everything the Flutter overlay reads is ready before the first frame;
    // onLoad only adds the async parts (shaders, sprite metadata).
    grid = IslandGrid(catalog: catalog, unlocked: snapshot.unlocked, placements: snapshot.placements, ground: snapshot.ground);
    zoom = snapshot.zoom.clamp(kMinZoom, kMaxZoom);
    cam = gridToWorld(snapshot.camX, snapshot.camY);
    companionId = snapshot.companion;
    for (final c in creatures) {
      final st = snapshot.creatures[c.id];
      actors.add(CreatureActor(c, (st?.x ?? kGrid ~/ 2) + 0.5, (st?.y ?? kGrid ~/ 2) + 0.5));
    }
  }

  final Future<ui.Image?> Function(String asset) _loadPicture;
  late final Scenery scenery = Scenery(_loadPicture, groundArt);

  final BuildingCatalog catalog;
  IslandSnapshot snapshot;
  final void Function(double x, double y, double zoom) onPersistCamera;
  final void Function(String id, int x, int y) onCreatureMoved;
  final Future<bool> Function(String id, String kind) onInteract;
  List<String> contextLines;
  IslandToast? toast;
  final Future<String?> Function(String asset)? loadMeta;

  /// The friends' own words (core/lore.dart).
  final List<String> Function(String id, String group, [String? key])? ownLines;
  final GroundPainter groundArt;
  late final BubbleDirector bubbles = BubbleDirector(_rng);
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

  // weather: the screen says what the sky does, the game eases into it
  Weather Function(DayPhase? forced)? weatherOf;
  bool weatherShown = true;
  Weather weather = Weather.none;
  Weather? _sky;
  double _skyAge = 0;
  DayPhase? _skyPhase;
  final WeatherPainter weatherPaint = WeatherPainter();
  WeatherBudget get weatherBudget => WeatherBudget.of(saver: saver, far: lowDetail, calm: calm, density: particleDensity);
  final Map<String, List<Offset>> _roofs = {};
  int _leaves = 0;

  void _turnTheWeather(double dt) {
    _skyAge += dt;
    if (_sky == null || _skyAge >= 1 || _skyPhase != forcedPhase) {
      _skyAge = 0;
      _skyPhase = forcedPhase;
      final first = _sky == null;
      _sky = _fitting(weatherOf?.call(forcedPhase) ?? Weather.none);
      // walking in, the rain is already there
      if (first) weather = _sky!;
    }
    weather = weather.toward(_sky!, dt / kWeatherRamp);
  }

  bool get _raining => weatherShown && weather.rain > 0.3;

  /// Every other friend looks for a roof; the rest walk about under a leaf.
  bool sheltersFromRain(CreatureActor a) => actors.indexOf(a).isOdd;

  /// Walks to a cell along the front of the nearest house.
  bool _seekShelter(CreatureActor a) {
    if (!_canMove(a)) return false;
    final taken = _reserved(a);
    final spots = <(int, math.Point<int>, int)>[];
    for (final p in grid.placements.values) {
      final d = catalog[p.defId];
      if (d == null || d.w < 2 || d.category == 'paths' || d.category == 'water' || d.category == 'garden') continue;
      for (final (x, y) in [for (var i = 0; i < d.w; i++) (p.x + i, p.y + d.h), for (var i = 0; i < d.h; i++) (p.x + d.w, p.y + i)]) {
        final far = (x - a.cell.x).abs() + (y - a.cell.y).abs();
        if (far <= 18 && grid.standable(x, y, floating: a.floats) && !taken.contains(IslandGrid.cellIndex(x, y))) {
          spots.add((far, math.Point(x, y), p.id));
        }
      }
    }
    spots.sort((x, y) => x.$1.compareTo(y.$1));
    for (final (_, cell, id) in spots.take(4)) {
      final way = cell == a.cell ? [cell] : grid.path(a.cell, cell, floating: a.floats);
      if (way.isEmpty || way.length > 45) continue;
      a
        ..stroll = Stroll(way, Stop.shelter, double.infinity, id)
        ..path = way.sublist(1)
        ..mode = CreatureMode.walk
        ..waitsForWalk = 0
        ..sittingOn = null;
      return true;
    }
    return false;
  }

  // ---- the look (core/look.dart): pictures only
  IslandLook _look = IslandLook.none;
  IslandLook get look => _look;
  bool get snowy => _look == IslandLook.snowyChristmas;
  set look(IslandLook v) {
    if (v == _look) return;
    _look = groundArt.look = v;
    _litFrom = null;
    _turn = 1;
    _spotsOf = null;
    _sky = null; // the rain stops, or comes back, at once
  }

  final SnowFall snowFall = SnowFall();
  final Lights _strings = Lights();

  /// Decoded size of the snow layers drawn in this frame, by building.
  final Map<String, int> _snowBytes = {};

  /// Nothing rains on snow; mist and sunlight stay. Weather never changes what
  /// the player gets, so nothing is won or lost.
  Weather _fitting(Weather w) => snowy ? Weather(beams: w.beams, mist: w.mist) : w;

  /// The festival whose decorations are up, and the season whose faint air
  /// drifts on ordinary days. Both null when the player turned seasons off.
  Festival? festival, season;
  Set<Object> _decorated = const {};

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

  /// Keepsakes and souvenirs; a covered one is kept but not drawn.
  List<DecorItem> decor = const [];
  Map<int, Bundle> harvests = const {};

  /// Cells around the selected building that count for the resonance.
  int auraRange = kAuraRange;
  final List<_Pop> _pops = [];

  DayPhase get phase => forcedPhase ?? phaseForHour(DateTime.now().hour);

  /// The time of day turns over [kDuskSeconds] instead of jumping. In a few
  /// steps, because the picture of the ground is painted anew for each of them.
  static const kDuskSeconds = 1.6, _duskSteps = 8;
  DayPhase? _litAs;
  Lighting? _litFrom;
  double _turn = 1;

  Lighting get light {
    final to = Lighting.of(look)[_litAs ?? phase]!, from = _litFrom;
    return from == null || _turn >= 1 ? to : Lighting.lerp(from, to, (_turn * _duskSteps).floor() / _duskSteps);
  }

  void _turnTheSky(double dt) {
    final now = phase;
    if (_litAs == null) {
      _litAs = now;
    } else if (_litAs != now) {
      _litFrom = light;
      _litAs = now;
      _turn = 0;
    } else if (_turn < 1) {
      _turn = math.min(1, _turn + dt / kDuskSeconds);
    }
  }
  bool get lowDetail => zoom < kLowDetailZoom;

  /// The loop is stopped: another page covers the island or the app is away
  /// (resting_game.dart).
  bool resting = false;

  /// Something moves that needs every frame; without it, and without a finger,
  /// the island plays at half the rate.
  bool get busy =>
      buildMode || following || _glide != null || _turn < 1 || weather.rain > 0.01 ||
      _particles.isNotEmpty || _pops.isNotEmpty || _dissolving.isNotEmpty || _placePop.isNotEmpty ||
      actors.any((a) => a.mode == CreatureMode.held || a.mode == CreatureMode.interact || a.hop > 0);

  /// In the browser a page that covers the island shares its picture memory.
  void makeWay(bool covered) {
    if (kIsWeb) textures.lend(covered ? kWebPageBytes : 0);
  }

  /// Back from a rest: pictures that were on screen have not aged meanwhile.
  void wake() => textures.wake();
  bool get _slow => saver || (lowDetail && farLowFps);

  @override
  Color backgroundColor() => const Color(0xFFCFE6F5);

  @override
  Future<void> onLoad() async {
    for (final a in actors) {
      unawaited(_loadCreatureMeta(a));
    }
    shaders = await Shaders.load();
    _cloudNoise = await _loadPicture('assets/fx/cloud_noise.png');
    groundArt.water
      ..program = shaders.terrace
      ..shaders = _shaders;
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
    if (!c.moving) {
      // one portrait of 512 px
      a.idleMeta = SpriteMeta(anchorX: 512 * c.anchorX, anchorY: 512 * c.groundFromTop, ppu: 512 / c.frameSize, frames: 1, fps: 10, res: 512);
      return;
    }
    final j = await _text('${c.dir}/island/island.json');
    if (j == null) return;
    try {
      final m = jsonDecode(j) as Map<String, dynamic>;
      final stage = m['stage'] as Map<String, dynamic>, at = (stage['anchor_px'] as List).cast<num>();
      a.idleMeta = SpriteMeta(anchorX: at[0].toDouble(), anchorY: at[1].toDouble(),
          ppu: (stage['res'] as num) / (stage['size'] as num), frames: m['frames'] as int, fps: 10, res: stage['res'] as int);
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

  /// The ground under the finger, on whichever level it is.
  (double, double) screenToGround(Offset s) => worldToGround(grid, screenToWorld(s));
  math.Point<int>? cellAt(Offset s) {
    final g = screenToGround(s), c = math.Point(g.$1.floor(), g.$2.floor());
    return IslandGrid.inBounds(c.x, c.y) ? c : null;
  }

  /// Where a friend's feet are on the picture. Floating friends keep their height
  /// over water, but rise with a terrace.
  Offset feetOf(CreatureActor a) => groundToWorld(grid, a.x, a.y);

  double _liftOf(int x, int y) => kRise * grid.ground.heightAt(x, y);
  Offset _middleOf(Placement p, BuildingDef d) => gridToWorld(p.x + d.w / 2, p.y + d.h / 2) - Offset(0, _liftOf(p.x, p.y));

  CameraGlide? _glide;
  double _glideT = 0;

  /// The app's font size, for the words drawn on the island itself.
  double textScale = 1;

  void _glideTo(Offset to, {double? toZoom}) {
    _glide = CameraGlide(from: cam, to: to, fromZoom: zoom, toZoom: toZoom ?? zoom);
    _glideT = 0;
  }

  /// A finger on the island takes over from wherever the camera is now.
  void stopGlide() {
    _glide = null;
    _opening = false;
  }

  bool _opening = false;

  /// The first look at the island is still under way; a tap ends it.
  bool get inOpening => _opening;

  /// Very first visit: from high above the whole island, gently down to the
  /// square at (gx, gy) with the south cliffs below it. With fewer moving
  /// things the camera simply starts there.
  void openingShot(double gx, double gy, {double toZoom = kOpeningZoom, double lower = 0}) {
    final to = gridToWorld(gx, gy) + Offset(0, lower / toZoom);
    final z = toZoom.clamp(kMinZoom, kMaxZoom);
    if (calm) {
      cam = to;
      zoom = z;
      return;
    }
    cam = coastBounds.center; // the whole island in the clouds
    zoom = kMinZoom;
    _glide = CameraGlide(from: cam, to: to, fromZoom: zoom, toZoom: z, seconds: kOpeningSeconds);
    _glideT = 0;
    _opening = true;
  }

  void skipOpening() {
    final g = _glide;
    if (!_opening || g == null) return;
    cam = g.to;
    zoom = g.toZoom;
    stopGlide();
    changes.value++;
  }

  /// Walking in: from a little further out to where the player left off.
  void arrive() {
    if (calm) return;
    final z = zoom;
    zoom = (z * 0.9).clamp(kMinZoom, kMaxZoom);
    _glide = CameraGlide(from: cam, to: cam, fromZoom: zoom, toZoom: z, seconds: 0.6);
    _glideT = 0;
  }

  /// The whole floating island, clouds and falls around it, inside [frame] of
  /// the screen. Set at once, so a picture taken right away already has it.
  void frameIsland(Rect frame) {
    stopGlide();
    following = false;
    final b = coastBounds;
    // the rim of cloud, and the falls hanging under the coast
    final all = Rect.fromLTRB(b.left - b.width * 0.04, b.top - b.height * 0.08, b.right + b.width * 0.04, b.bottom + b.height * 0.14);
    // a narrow phone needs to stand further back than pinching goes
    zoom = math.min(frame.width / all.width, frame.height / all.height).clamp(kMinZoom * 0.3, kMaxZoom);
    cam = all.center - (frame.center - Offset(size.x / 2, size.y / 2)) / zoom;
  }

  /// Glides until a building stands in the upper part of the screen, so the
  /// drawer below never hides it. Any drag of the player takes over.
  void showBuilding(int id) {
    final p = grid.placements[id];
    if (p == null || size.y <= 0) return;
    final d = catalog[p.defId]!;
    _glideTo(_middleOf(p, d) + Offset(0, size.y * 0.20 / zoom));
  }

  /// Glides to a place on the island (map, guide).
  void flyTo(double gx, double gy) => _glideTo(gridToWorld(gx, gy));

  // ---- postcard camera
  /// Only the island itself: no bubbles, labels, finds or ranges.
  bool photoMode = false;

  /// Looking at somebody else's island: no price signs on the clouds.
  bool sightseeing = false;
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

  // ---- shopkeepers (小店長)

  /// Friend id to the placement it minds. A placement that is not on the island
  /// is simply ignored: that friend strolls like the others.
  Map<String, int> get keepers => _keepers;
  Map<String, int> _keepers = const {};
  set keepers(Map<String, int> v) {
    for (final a in actors) {
      final now = v[a.id];
      if (now == _keepers[a.id]) continue;
      // off to the new shop soon, or free again
      if (a.stroll?.doing == kKeeping) a.stroll = null;
      a
        ..stop = null
        ..visiting = null
        ..strollsFirst = 0
        ..nextWander = math.min(a.nextWander, 0.5);
    }
    _keepers = Map.of(v);
  }

  /// Whether [a] stands at its shop right now, minding it.
  bool atShop(CreatureActor a) {
    final id = _keepers[a.id];
    if (id == null || a.visiting != id || a.mode != CreatureMode.idle || a.stop == null || a.stop == Stop.shelter) return false;
    final p = grid.placements[id], d = p == null ? null : catalog[p.defId];
    return d != null && besideBuilding(a.cell, p!, d);
  }

  /// The whole layout has changed (blueprint): new buildings, and friends that
  /// would stand inside one hop to the nearest free spot.
  void rebuild(List<Placement> all, {IslandGround? ground, bool quietly = false}) {
    grid = IslandGrid(catalog: catalog, unlocked: grid.unlocked, placements: all, ground: ground ?? grid.ground);
    selectedPlacement = null;
    setGhost(null);
    // steps taken on the old island must not be laid onto the new one
    history.clear();
    zonePlan = null;
    for (final p in all) {
      if (!quietly) _placePop[p.id] = 0;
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
    stopGlide();
    cam -= screenDelta / zoom;
    _keepInSight();
  }

  /// The island never leaves the screen: the middle of the view stays above it.
  void _keepInSight() {
    final b = coastBounds;
    cam = Offset(cam.dx.clamp(b.left, b.right), cam.dy.clamp(b.top, b.bottom + 120));
  }

  void zoomAt(double newZoom, Offset focal) {
    stopGlide();
    final before = screenToWorld(focal);
    zoom = newZoom.clamp(kMinZoom, kMaxZoom);
    final after = screenToWorld(focal);
    cam += before - after;
    _keepInSight();
  }

  void persistCamera() {
    final g = worldToGrid(cam);
    // leaving while still gliding in keeps the zoom the player chose
    onPersistCamera(g.$1, g.$2, _glide?.toZoom ?? zoom);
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
    time += dt;
    _turnTheSky(dt);
    _turnTheWeather(dt);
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
    final answer = bubbles.update(dt);
    if (answer != null) {
      final a = actor(answer.$1);
      if (a != null) _bubble(a, answer.$2, answer.$3);
    }
    _groupCheck(dt);
    for (final p in _particles) {
      p.update(dt);
    }
    _particles.removeWhere((p) => p.shouldRemove);
    final glide = _glide;
    if (glide != null) {
      _glideT += dt;
      final (at, z) = glide.at(calm ? glide.seconds : _glideT);
      cam = at;
      zoom = z;
      if (calm || _glideT >= glide.seconds) {
        _glide = null;
        if (_opening) {
          _opening = false;
          changes.value++;
        }
      }
    }
    for (final p in _pops) {
      p.age += dt;
    }
    _pops.removeWhere((p) => p.age > _Pop.life);
    textures.sweep();
    _shaders.sweep();
    // the web's 96 MB hold the ground too; 80 are for the cache, 13 for the scenery
    if (kIsWeb) textures.reserved = math.max(0, groundArt.bytes - (3 << 20));
    loops.sharp = !saver;
    loops.update(time, down: _down, step: _slow ? 2 : 1, still: calm, reserved: (actors.where((a) => !a.creature.moving).length << 20) + textures.reserved + _bloom.bytes + _snowBytes.values.fold(0, (s, b) => s + b));
  }


  void _updateActor(CreatureActor a, double dt) {
    a.animT += dt;
    if (a.bubbleT > 0) {
      a.bubbleT -= dt;
      if (a.bubbleT <= 0) a.bubble = null;
    }
    if (a.signT > 0) a.signT -= dt;
    if (a.hop > 0) a.hop = math.max(0, a.hop - dt * 1.6);
    if (a.mode == CreatureMode.interact) {
      a.interactT -= dt;
      if (a.interactT <= 0) a.mode = a.sittingOn != null ? CreatureMode.sit : CreatureMode.idle;
      return;
    }
    if (a.mode == CreatureMode.walk) {
      if (a.path.isEmpty) {
        _arrive(a);
        return;
      }
      if (a.creature.moving && a.waitsForWalk < 1 && !(a.shown?.stem.startsWith('${a.moveKind}_') ?? false)) {
        a.waitsForWalk += dt; // a moment for the pictures of the walk
        return;
      }
      final target = a.path.first;
      final tx = target.x + 0.5, ty = target.y + 0.5;
      final dx = tx - a.x, dy = ty - a.y;
      final dist = math.sqrt(dx * dx + dy * dy);
      // steps are climbed a little slower
      final climbing = a.floats ? 1.0 : (grid.heightUnder(a.x, a.y) % 1 == 0 ? 1.0 : 0.62);
      final step = a.habit.speed * climbing * dt;
      if (dx.abs() > 0.01 || dy.abs() > 0.01) _face(a, dx, dy);
      if (dist <= step) {
        a.x = tx;
        a.y = ty;
        a.path.removeAt(0);
      } else {
        a.x += dx / dist * step;
        a.y += dy / dist * step;
      }
      _leavePrint(a, dt);
      return;
    }
    if (a.mode == CreatureMode.sit) {
      // comfortable, but not for ever
      a.stopT -= dt;
      if (a.stopT <= 0) {
        a.mode = CreatureMode.idle;
        a.sittingOn = null;
      }
      return;
    }
    if (a.mode != CreatureMode.idle) return;
    // rain comes first: the shop waits
    if (_raining && a.stop != Stop.shelter && atShop(a)) a.stopT = 0;
    if (a.stop == Stop.shelter && !_raining) {
      a
        ..stop = null
        ..visiting = null;
    }
    if (a.stop != null) {
      a.stopT -= dt;
      switch (a.stop!) {
        case Stop.nap:
          if (a.signT <= 0) a.show(Sign.sleep, 2.4);
        case Stop.look:
          // left, right, and left again
          a.dir = (a.stopT / 0.9).floor().isEven ? 'fl' : 'fr';
        case Stop.gaze || Stop.rest || Stop.shelter:
          break;
      }
      if (a.stopT <= 0) {
        a.stop = null;
        a.visiting = null;
      }
      return;
    }
    a.nextWander -= dt;
    if (a.nextWander > 0) return;
    a.nextWander = 2.5 + _rng.nextDouble() * 6;
    if (following && a.id == companionId) return;
    // never everybody at once: a calm island, not a parade
    if (actors.where((o) => o.mode == CreatureMode.walk).length >= kMostWalking) return;
    if (_raining && sheltersFromRain(a) && _seekShelter(a)) return;
    if (_canMove(a)) {
      final s = _shift(a) ?? _routine(a) ?? nextStroll(id: a.id, from: a.cell, phase: phase, grid: grid, rng: _rng, reserved: _reserved(a));
      if (s != null) {
        a
          ..stroll = s
          ..path = s.way.sublist(1)
          ..mode = CreatureMode.walk
          ..waitsForWalk = 0
          ..sittingOn = null;
        if (_rng.nextDouble() < 0.25) _chat(a, walking: true);
        return;
      }
    }
    _chat(a);
  }

  /// A shopkeeper goes back to its building after a couple of strolls.
  Stroll? _shift(CreatureActor a) {
    final id = _keepers[a.id];
    if (id == null || _raining || a.strollsFirst > 0) return null;
    final walk = nextShift(id: a.id, from: a.cell, placement: id, grid: grid, rng: _rng, reserved: _reserved(a));
    if (walk != null) a.strollsFirst = kStrollsOffShift;
    return walk;
  }

  /// A friend goes to the place of its day, stays a while, and takes a couple of
  /// ordinary strolls before it goes there again.
  Stroll? _routine(CreatureActor a) {
    if (a.strollsFirst > 0) {
      a.strollsFirst--;
      return null;
    }
    final others = [for (final o in actors) if (o != a) o];
    final walk = nextRoutine(
      id: a.id,
      from: a.cell,
      slot: slotOf(phase, rain: weatherShown ? weather.rain : 0, mist: weatherShown ? weather.mist : 0),
      grid: grid,
      rng: _rng,
      reserved: _reserved(a),
      crowd: [for (final o in others) o.path.isEmpty ? o.cell : o.path.last],
      at: [for (final o in others) if (o.stroll?.placement ?? o.visiting case final int p) p],
    );
    if (walk != null) a.strollsFirst = 2;
    return walk;
  }

  void _face(CreatureActor a, double dx, double dy) =>
      a.dir = dx.abs() >= dy.abs() ? (dx > 0 ? 'fr' : 'bl') : (dy > 0 ? 'fl' : 'br');

  void _arrive(CreatureActor a) {
    a.mode = CreatureMode.idle;
    onCreatureMoved(a.id, a.cell.x, a.cell.y);
    final f = a.pendingFriend == null ? null : actor(a.pendingFriend!);
    a.pendingFriend = null;
    if (f != null && f.mode != CreatureMode.held) {
      groupMoment(a, f);
      return;
    }
    final s = a.stroll;
    a.stroll = null;
    if (s == null) return;
    a
      ..stop = s.stop
      ..stopT = s.seconds
      ..visiting = s.placement;
    final p = grid.placements[s.placement];
    if (s.stop == Stop.shelter) {
      a.dir = 'fl'; // looking out at the rain
    } else if (p != null && s.stop != Stop.look) {
      final d = catalog[p.defId]!;
      _face(a, p.x + d.w / 2 - a.x, p.y + d.h / 2 - a.y);
    }
    if (s.stop == Stop.gaze && _rng.nextDouble() < 0.4) a.show(_rng.nextBool() ? Sign.note : Sign.spark);
    if (s.stop == Stop.nap) a.dir = 'fl';
    if (_rng.nextDouble() >= 0.6) return;
    final daily = s.doing == null || s.doing == kKeeping || photoMode ? const <String>[] : ownLines?.call(a.id, 'routine', s.doing) ?? const <String>[];
    final line = daily.isEmpty ? null : bubbles.offer(a.id, daily);
    if (line != null) {
      _bubble(a, line, bubbles.left);
    } else {
      _chat(a);
    }
  }

  /// Friends with a portrait hop or drift, the others have their own pictures.
  bool _canMove(CreatureActor a) => a.hasMoveFrames || !a.creature.moving;

  final math.Random _rng = math.Random(7);

  /// Somebody says something that fits what it is doing, if it is quiet right now.
  void _chat(CreatureActor a, {bool walking = false}) {
    if (photoMode) return;
    final shop = !walking && atShop(a) ? keeperActs[a.id]?.lines : null;
    final line = bubbles.offer(
        a.id,
        shop ??
            linesFor(
              id: a.id, phase: phase, grid: grid, at: a.cell, stop: a.stop, walking: walking, placement: a.visiting, own: ownLines,
              letters: [...contextLines, if (snowy) ?noelSolo[a.id]], snowy: snowy,
            ));
    if (line != null) _bubble(a, line, bubbles.left);
  }

  /// An answer to the player: at once, instead of whatever is being said.
  /// [lines] are different ways to say it; the one that was just said is left out.
  void _reply(CreatureActor a, List<String> lines, [double seconds = 3.2]) {
    final line = bubbles.offer(a.id, lines, seconds: seconds, reply: true);
    if (line != null) _bubble(a, line, seconds);
  }

  void _bubble(CreatureActor a, String text, double seconds) {
    for (final o in actors) {
      o.bubble = null;
      o.bubbleT = 0;
    }
    a.say(text, seconds);
  }

  // footprints in the snow
  final GroundLife ground = GroundLife();
  void _leavePrint(CreatureActor a, double dt) {
    if (a.floats || saver || calm || a.sinceStep < 0.30) {
      a.sinceStep += dt;
      return;
    }
    a.sinceStep = 0;
    final c = a.cell;
    if (groundArt.shown(grid.ground.terrainAt(c.x, c.y)) != Terrain.snow || grid.ground.pathAt(c.x, c.y) != null) return;
    a.leftFoot = !a.leftFoot;
    // toes point the way of the walk
    final next = a.path.isEmpty ? Offset.zero : gridToWorld(a.path.first.x + 0.5, a.path.first.y + 0.5) - gridToWorld(a.x, a.y);
    final angle = next == Offset.zero ? 0.0 : math.atan2(next.dy / 0.55, next.dx);
    final side = Offset(-math.sin(angle), math.cos(angle) * 0.55) * (a.leftFoot ? -3.0 : 3.0);
    ground.step(feetOf(a) + side, time, angle, IslandGrid.cellIndex(c.x, c.y), grid.ground.heightAt(c.x, c.y));
  }

  double _groupCooldown = 4;

  /// Two creatures standing next to each other turn to each other and share
  /// a little moment (雙寵互動).
  // ------------------------------------------------------------ little scenes

  static const kSkitBeat = 2.4, kSkitPause = 45.0, kPairPause = 180.0, kSkitReach = 1.6;
  ({CreatureActor a, CreatureActor b, List<SkitLine> beats})? _skit;
  double _skitClock = 0;
  int _skitStep = 0;
  final Map<String, double> _pairAfter = {};

  /// Set by the screen: true while something more important is going on, such
  /// as a reminder that is about to ring.
  bool Function()? holdTheatre;

  /// A little scene begins; only the friend who speaks first is named.
  void Function(String id)? onSkit;

  bool get inSkit => _skit != null;

  bool _free(CreatureActor a) => a.mode == CreatureMode.idle && a.stop != Stop.nap && !(following && a.id == companionId);

  bool get _stageClosed => buildMode || photoMode || (holdTheatre?.call() ?? false);

  /// Starts a scene between two friends who are standing close. One at a time.
  bool startSkit(CreatureActor a, CreatureActor b) {
    final pair = ([a.id, b.id]..sort()).join('+');
    if (_skit != null || _stageClosed || !_free(a) || !_free(b)) return false;
    if ((a.x - b.x).abs() + (a.y - b.y).abs() > kSkitReach || (_pairAfter[pair] ?? 0) > time) return false;
    final noel = snowy ? noelSkit(a.id, b.id, _rng) : const <SkitLine>[];
    final beats = noel.isEmpty ? skitFor(a.id, b.id, _rng) : noel;
    if (beats.isEmpty) return false;
    _pairAfter[pair] = time + kPairPause;
    _skit = (a: a, b: b, beats: beats);
    _skitStep = 0;
    _skitClock = 0;
    for (final (x, y) in [(a, b), (b, a)]) {
      _face(x, y.x - x.x, y.y - x.y);
      x
        ..stop = null
        ..mode = CreatureMode.interact
        ..interactT = kSkitBeat * beats.length;
    }
    onSkit?.call(beats.first.who == 0 ? a.id : b.id);
    _beat();
    return true;
  }

  void _beat() {
    final s = _skit!, beat = s.beats[_skitStep], who = beat.who == 0 ? s.a : s.b;
    _reply(who, [beat.line], kSkitBeat + 0.1); // a talk, without gaps between the turns
    who
      ..hop = 1
      ..show(const [Sign.note, Sign.spark, Sign.heart][_skitStep % 3], 1.6);
  }

  /// Ends a running scene at once; both go back to what they were doing. Called
  /// whenever the player touches the island.
  void stopSkit() {
    final s = _skit;
    if (s == null) return;
    _skit = null;
    for (final a in [s.a, s.b]) {
      if (a.mode == CreatureMode.interact) {
        a
          ..mode = CreatureMode.idle
          ..interactT = 0;
      }
      a
        ..bubble = null
        ..bubbleT = 0
        ..signT = 0
        ..nextWander = math.max(a.nextWander, 1.5);
    }
    bubbles.hush();
    _groupCooldown = math.max(_groupCooldown, 8);
  }

  void _playSkit(double dt) {
    final s = _skit;
    if (s == null) return;
    // somebody was picked up, petted or sent away: the scene is over for both
    if (_stageClosed || s.a.mode == CreatureMode.held || s.b.mode == CreatureMode.held || s.a.path.isNotEmpty || s.b.path.isNotEmpty) {
      stopSkit();
      return;
    }
    _skitClock += dt;
    if (_skitClock < kSkitBeat) return;
    _skitClock = 0;
    if (++_skitStep < s.beats.length) {
      _beat();
      return;
    }
    _skit = null;
    _groupCooldown = kSkitPause;
    unawaited(onInteract(s.a.id, 'group'));
    unawaited(onInteract(s.b.id, 'group'));
  }

  void _groupCheck(double dt) {
    _playSkit(dt);
    if (_skit != null) return;
    _groupCooldown -= dt;
    if (_groupCooldown > 0) return;
    _groupCooldown = 3;
    for (var i = 0; i < actors.length; i++) {
      for (var j = i + 1; j < actors.length; j++) {
        final a = actors[i], b = actors[j];
        if (a.mode != CreatureMode.idle || b.mode != CreatureMode.idle || a.stop == Stop.nap || b.stop == Stop.nap) continue;
        if (bubbles.speaker != null || bubbles.quiet > 0) return; // they wait until it is quiet
        if ((a.x - b.x).abs() + (a.y - b.y).abs() > 1.6) continue;
        if (_rng.nextDouble() > 0.5) continue;
        if (startSkit(a, b)) return;
      }
    }
  }

  void groupMoment(CreatureActor a, CreatureActor b) {
    final lines = [
      ('${b.creature.zh}，一起看雲！', '好呀～'),
      ('我們來玩鬼抓人！', '等等我～'),
      ('你看你看，那朵雲！', '哇，像不像一塊蛋糕？'),
      ('借我靠一下', '靠久一點也可以'),
      ('${b.creature.zh}的毛好軟', '你的也是！'),
      ('剛剛那陣風你有聞到嗎？', '有！是烤餅乾的味道'),
      ('等一下要去哪裡呀？', '還沒想好，先一起發呆'),
      ('分你一半的雲', '那我分你一半的星星'),
    ];
    final fresh = lines.where((l) => bubbles.isNews(a.id, l.$1) && bubbles.isNews(b.id, l.$2)).toList();
    if (fresh.isNotEmpty) {
      final l = fresh[_rng.nextInt(fresh.length)];
      _reply(a, [l.$1], 2.2);
      bubbles.answer(b.id, l.$2);
    }
    _face(a, b.x - a.x, b.y - a.y);
    _face(b, a.x - b.x, a.y - b.y);
    a.show(Sign.heart);
    b.show(Sign.note, 2.4);
    a.stop = b.stop = null;
    a.hop = b.hop = 1;
    a.mode = b.mode = CreatureMode.interact;
    a.interactT = b.interactT = 2.4;
    final mid = Offset.lerp(feetOf(a), feetOf(b), 0.5)!;
    _burst(mid - const Offset(0, 40), const Color(0xFFF6A9BC), 8, heart: true);
    unawaited(onInteract(a.id, 'group'));
    unawaited(onInteract(b.id, 'group'));
  }

  // ------------------------------------------------------------ ornaments

  bool shows(DecorItem d) => d.placed && decorFits(grid, d.x!, d.y!);

  /// The ornament in the cell under the finger.
  DecorItem? decorAt(Offset screen) {
    final (gx, gy) = screenToGround(screen);
    final x = gx.floor(), y = gy.floor();
    return decor.where((d) => d.x == x && d.y == y && shows(d)).firstOrNull;
  }

  // ------------------------------------------------------------ interactions

  CreatureActor? actor(String id) => actors.where((a) => a.id == id).firstOrNull;

  bool walkTo(CreatureActor a, int x, int y) {
    // never slide on idle pictures: friends with a portrait hop or drift instead
    if (!_canMove(a)) return false;
    final from = a.cell;
    final p = grid.path(from, math.Point(x, y), floating: a.floats);
    if (p.length < 2) return false;
    a.path = p.sublist(1);
    a.mode = CreatureMode.walk;
    a.waitsForWalk = 0;
    a.sittingOn = null;
    a.stroll = null;
    a.stop = null;
    return true;
  }

  /// 撫摸: tap a creature.
  Future<void> pet(CreatureActor a) async {
    stopSkit();
    a
      ..hop = 1
      ..path = []
      ..stroll = null
      ..stop = null
      ..pendingFriend = null
      ..dir = 'fl'
      ..mode = CreatureMode.interact
      ..interactT = 1.9;
    a.show(const [Sign.heart, Sign.note, Sign.spark][_rng.nextInt(3)], 1.9);
    _burst(feetOf(a) - const Offset(0, 70), const Color(0xFFF6A9BC), 7, heart: true);
    final bonded = await onInteract(a.id, 'pet');
    final own = ownLines?.call(a.id, 'touch') ?? const <String>[];
    const soft = ['最喜歡你摸摸了～', '嘿嘿，好舒服～', '再一下下就好', '你來啦！我正想著你'];
    // its own words first, then the ones everybody knows
    _reply(a, bonded ? [for (final l in [...own, ...soft]) '$l（好感 +1）'] : [...own, ...soft]);
  }

  /// 餵點心: a strawberry-cloud snack.
  Future<void> feed(CreatureActor a) async {
    stopSkit();
    a.hop = 1;
    a.mode = CreatureMode.interact;
    a.interactT = 1.8;
    a.path = [];
    a.stop = null;
    a.show(Sign.heart);
    _burst(feetOf(a) - const Offset(0, 60), const Color(0xFFFFD58A), 10);
    final bonded = await onInteract(a.id, 'snack');
    _reply(a, bonded ? const ['草莓雲點心！謝謝你～', '哇，是我最喜歡的口味！', '分你一口要不要？'] : const ['吃飽飽了，等等再吃～', '肚子圓滾滾的，先收著', '留到晚上當消夜好了']);
  }

  /// Dozing: at a nap spot, asleep by nature, or put down where one sleeps.
  bool napping(String id) => actors.any((a) =>
      a.id == id &&
      (a.stop == Stop.nap ||
          a.creature.stillAsleep ||
          a.mode == CreatureMode.interact && catalog[grid.placements[a.sittingOn]?.defId ?? '']?.pose == 'sleep'));

  /// 拿起: long-press picks a creature up; [drop] puts it on a cell or a
  /// building (it then plays the building's interaction pose).
  void pickUp(CreatureActor a, Offset screen) {
    stopSkit();
    a.mode = CreatureMode.held;
    a.heldAt = screen;
    a.path = [];
    a.sittingOn = null;
    a.stroll = null;
    a.stop = null;
    _reply(a, const ['哇～飛起來了！', '好高好高！', '抱緊一點喔'], 1.6);
  }

  void drag(CreatureActor a, Offset screen) => a.heldAt = screen;

  Future<void> drop(CreatureActor a, Offset screen) async {
    final g = screenToGround(screen + const Offset(0, 24));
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
      a.stopT = 25;
      _reply(a, [_poseLine(def), '${def.nameZh}，我來了！', '這裡是我的特等席']);
      _burst(feetOf(a) - const Offset(0, 50), const Color(0xFFFFF1C4), 8);
      unawaited(onInteract(a.id, 'building'));
    } else {
      final spot = grid.standable(cx, cy, floating: a.floats) ? math.Point(cx, cy) : grid.nearestFree(cx, cy, reserved: _reserved(a), floating: a.floats);
      if (spot != null) {
        a.x = spot.x + 0.5;
        a.y = spot.y + 0.5;
      }
      a.mode = CreatureMode.idle;
      a.hop = 0.6;
      _reply(a, const ['安全降落！', '這裡的風景不錯耶', '謝謝你載我一程'], 1.6);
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
    final walker = _canMove(a) ? a : (_canMove(b) ? b : null);
    if (walker == null) {
      groupMoment(a, b); // both wave from where they are; nobody slides
      return;
    }
    final target = walker == a ? b : a;
    final reserved = _reserved(walker)..add(IslandGrid.cellIndex(target.cell.x, target.cell.y));
    final spot = grid.nearestFree(target.cell.x + 1, target.cell.y, reserved: reserved);
    if (spot != null && walkTo(walker, spot.x, spot.y)) {
      walker.pendingFriend = target.id;
      _reply(walker, ['${target.creature.zh}，我來找你玩！', '${target.creature.zh}～等等我！', '去找${target.creature.zh}聊天囉'], 2);
    } else {
      groupMoment(a, b);
    }
  }

  /// 跟隨散步: the companion walks to a tapped cell.
  bool followTo(int x, int y) {
    final a = companionId == null ? null : actor(companionId!);
    if (a == null) return false;
    final ok = walkTo(a, x, y);
    if (ok) unawaited(onInteract(a.id, 'walk'));
    return ok;
  }

  // ------------------------------------------------------------ hit testing

  /// The friend under the finger. One that is hidden behind a house or a terrace
  /// does not take the tap away from what is seen there.
  CreatureActor? creatureAt(Offset screen) {
    final order = _inDepth(_everywhere), w = screenToWorld(screen), g = cellAt(screen);
    CreatureActor? best;
    var bestD = double.infinity;
    for (var i = order.length - 1; i >= 0; i--) {
      final a = order[i].item;
      if (a is! CreatureActor) continue;
      final s = worldToScreen(feetOf(a) - Offset(0, a.floats ? 9 : 0));
      final h = 70 * zoom;
      // zoomed far out the friend is tiny, the finger is not
      final wide = math.max(h * 0.9, 36.0), tall = math.max(h * 1.1, 40.0);
      final r = Rect.fromCenter(center: s - Offset(0, h * 0.5), width: wide, height: tall);
      if (!r.contains(screen) || _behindTerrace(order[i], g)) continue;
      if (order.skip(i + 1).any((b) => b.item is Placement && _seenAt(b.item as Placement, w))) continue;
      final d = (r.center - screen).distance;
      if (d < bestD) {
        bestD = d;
        best = a;
      }
    }
    return best;
  }

  /// The building under the finger: first what is seen there, front to back, then
  /// whatever stands on that piece of ground.
  int? placementAt(Offset screen) {
    final w = screenToWorld(screen), c = cellAt(screen);
    for (final b in _inDepth(_everywhere).reversed) {
      final p = b.item;
      if (p is Placement && _seenAt(p, w) && !_behindTerrace(b, c)) return p.id;
    }
    return c == null ? null : grid.occupantAt(c.x, c.y);
  }

  static const _everywhere = (x0: 0, x1: kGrid - 1, y0: 0, y1: kGrid - 1);

  /// Whether the picture of this building covers the point [w] of the world.
  /// Flat things belong to the ground and are only tapped there.
  bool _seenAt(Placement p, Offset w) {
    final d = catalog[p.defId]!;
    if (d.category == 'paths' || d.id == 'picnic_blanket') return false;
    final meta = _buildingMeta[d.id], mask = _masks[d.id], m = _middleOf(p, d);
    if (meta == null || mask == null) {
      // picture not there yet: a narrow box above the footprint
      final wide = d.w * kTileW * 0.30, tall = 26 + 26.0 * d.w;
      return (w.dx - m.dx).abs() < wide && w.dy < m.dy && w.dy > m.dy - tall;
    }
    final local = (w - m) / (kTileW / meta.tileW);
    final x = (p.flipped ? -local.dx : local.dx) + meta.anchorX, y = local.dy + meta.anchorY;
    return mask.at(x / meta.res, y / meta.res);
  }

  /// True when the tapped ground [c] is a terrace that stands in front of [b].
  bool _behindTerrace(DepthBox b, math.Point<int>? c) {
    if (c == null || grid.ground.heightAt(c.x, c.y) == 0) return false;
    if (grid.ground.heightAt(b.x0.floor(), b.y0.floor()) != 0) return false;
    final terrace = DepthBox(c, -1, c.x.toDouble(), c.y.toDouble(), c.x + 1.0, c.y + 1.0, layer: 0);
    return paintedFirst(b, terrace) ?? false;
  }

  final Map<String, SpriteMask> _masks = {};
  final Set<String> _masking = {};

  @visibleForTesting
  void setMask(BuildingDef d, SpriteMeta meta, SpriteMask mask) {
    _buildingMeta[d.id] = meta;
    _masks[d.id] = mask;
  }

  @visibleForTesting
  bool hasMask(String id) => _masks.containsKey(id);

  /// Once per kind of building, from the first picture that was drawn of it.
  void _readMask(String id, ui.Image shown) {
    if (!_masking.add(id)) return;
    final image = shown.clone(), w = image.width, h = image.height;
    image.toByteData().then((data) {
      if (data != null) _masks[id] = SpriteMask.fromRgba(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), w, h);
    }).catchError((Object _) {
      _masking.remove(id);
    }).whenComplete(image.dispose);
  }

  Offset _aboveBuilding(Placement p) {
    final d = catalog[p.defId]!;
    return _middleOf(p, d) - Offset(0, 52 + 34.0 * d.w);
  }

  /// "+3 星露" floating up from a building or a find, with a burst of light.
  void popAtPlacement(int id, String text, Res res) {
    final p = grid.placements[id];
    if (p == null) return;
    final keeper = _keeperOver(id);
    if (keeper != null) {
      keeper.show(Sign.note);
      _popAt(feetOf(keeper) - const Offset(0, 70), text, res, bubble: _overKeeper(keeper));
    } else {
      final at = _aboveBuilding(p);
      _popAt(at, text, res, bubble: at);
    }
  }

  // ---- bubbles over buildings

  /// The shopkeeper that holds the bubble of this building: only while it is at
  /// the shop, and never while it has a little light of its own.
  CreatureActor? _keeperOver(int placement) =>
      actors.where((a) => _keepers[a.id] == placement && keptBy(a.id) == 0 && atShop(a)).firstOrNull;

  /// World point of a bubble above a friend's head.
  Offset _overKeeper(CreatureActor a) => feetOf(a) - Offset(0, (a.floats ? 101 : 92));

  double get _bubbleRadius => math.max(11, 17 * math.min(1.0, zoom / 0.6));

  /// A bubble over every building that has something to pick up, in screen
  /// space. None while a postcard is taken, while building or on somebody
  /// else's island.
  List<({int id, Res res, Offset at})> get readyBubbles {
    if (photoMode || buildMode || sightseeing) return const [];
    final seen = (Offset.zero & Size(size.x, size.y)).inflate(kBubbleReach);
    final out = <({int id, Res res, Offset at})>[];
    for (final e in harvests.entries) {
      final p = grid.placements[e.key];
      if (p == null || e.value.isEmpty || p.id == movingPlacement) continue;
      final keeper = _keeperOver(p.id);
      final at = worldToScreen(keeper == null ? _aboveBuilding(p) : _overKeeper(keeper));
      if (!seen.contains(at)) continue;
      out.add((id: p.id, res: Res.values.lastWhere((r) => e.value[r] > 0), at: at));
    }
    return out;
  }

  /// The building whose bubble is under the finger; the nearest one wins. Ask
  /// after [keeperAt] and before friends, ornaments and buildings.
  int? readyAt(Offset screen) {
    int? best;
    var bestD = kBubbleReach;
    for (final b in readyBubbles) {
      final d = (b.at - screen).distance;
      if (d <= bestD) {
        bestD = d;
        best = b.id;
      }
    }
    return best;
  }

  /// Cream, round, with a thin wood line: the same for friends and buildings.
  void _bubbleFace(Canvas canvas, Offset c, double r, Res res) {
    _bubblePlate(canvas, c, r);
    paintRes(canvas, res, c, r * 1.25);
  }

  void _bubblePlate(Canvas canvas, Offset c, double r) {
    canvas
      ..drawCircle(c, r, Paint()..color = const Color(0xFFFFF4E8).withValues(alpha: 0.92))
      ..drawCircle(
          c,
          r,
          Paint()
            ..color = _bubbleWood
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.11);
  }

  /// What each friend is keeping for the player. Nothing lies on the ground:
  /// finds wait in the star basket, friends' drops stay with the friend.
  Map<String, int> _keeping = const {};
  Map<String, Res> _keptRes = const {};
  final Map<String, double> _keptSince = {};

  void showFinds(List<FoundItem> all) {
    final n = <String, int>{}, res = <String, Res>{};
    for (final f in all) {
      final who = f.friend;
      if (who == null) continue;
      n.update(who, (v) => v + 1, ifAbsent: () => 1);
      res[who] = f.res;
    }
    _keptSince.removeWhere((id, _) => !n.containsKey(id));
    for (final id in n.keys) {
      _keptSince.putIfAbsent(id, () => _t);
    }
    _keeping = n;
    _keptRes = res;
    finds = all;
  }

  int keptBy(String friend) => _keeping[friend] ?? 0;

  /// The little lights beside the friends, in screen space. None while a
  /// postcard is taken, while building or on somebody else's island.
  List<({CreatureActor actor, int count, Offset at})> get keepBubbles {
    if (photoMode || buildMode || sightseeing) return const [];
    return [
      for (final a in actors)
        if (keptBy(a.id) > 0 && a.mode != CreatureMode.held)
          (actor: a, count: keptBy(a.id), at: worldToScreen(feetOf(a)) + Offset(26 * zoom + 8, -54 * zoom - 8)),
    ];
  }

  /// The friend whose little light is under the finger.
  CreatureActor? keeperAt(Offset screen) {
    CreatureActor? best;
    var bestD = kBubbleReach;
    for (final b in keepBubbles) {
      final d = (b.at - screen).distance;
      if (d < bestD) {
        bestD = d;
        best = b.actor;
      }
    }
    return best;
  }

  /// Friends who dropped by with a small wish.
  Set<String> wishers = const {};

  /// A heart on the other side of the head than the little light, so that both
  /// and a shopkeeper's bubble can be told apart.
  List<({CreatureActor actor, Offset at})> get wishBubbles {
    if (photoMode || buildMode || sightseeing) return const [];
    return [
      for (final a in actors)
        if (wishers.contains(a.id) && a.mode != CreatureMode.held)
          (actor: a, at: worldToScreen(feetOf(a)) + Offset(-26 * zoom - 8, -54 * zoom - 8)),
    ];
  }

  /// The friend whose heart is under the finger, unless a building's bubble is
  /// closer to it. Ask after [keeperAt] and before [readyAt].
  CreatureActor? wisherAt(Offset screen) {
    CreatureActor? best;
    var bestD = kBubbleReach;
    for (final b in readyBubbles) {
      bestD = math.min(bestD, (b.at - screen).distance);
    }
    for (final b in wishBubbles) {
      final d = (b.at - screen).distance;
      if (d < bestD) {
        bestD = d;
        best = b.actor;
      }
    }
    return best;
  }

  /// Walks a friend to a free cell beside a building.
  void walkToBuilding(CreatureActor a, int placement) {
    final p = grid.placements[placement];
    if (p == null) return;
    final d = catalog[p.defId]!;
    final spot = grid.nearestFree(p.x, p.y + d.h, reserved: _reserved(a));
    if (spot != null) walkTo(a, spot.x, spot.y);
  }

  void _drawWishBubbles(Canvas canvas) {
    for (final b in wishBubbles) {
      _bubblePlate(canvas, b.at, 11);
      canvas
        ..save()
        ..translate(b.at.dx, b.at.dy);
      _heart(canvas, 6.5, Paint()..color = const Color(0xFFE58FA6));
      canvas.restore();
    }
  }

  /// "+3 星露" rising from the friend who handed it over.
  void popAtFriend(CreatureActor a, String text, Res res) => _popAt(feetOf(a) - const Offset(0, 70), text, res);

  void _drawKeepBubbles(Canvas canvas) {
    for (final b in keepBubbles) {
      final res = _keptRes[b.actor.id]!, col = resColors[res]!;
      final age = _t - (_keptSince[b.actor.id] ?? _t);
      final pop = calm ? 1.0 : Curves.easeOutBack.transform((age / 0.35).clamp(0.0, 1.0));
      final breath = calm ? 0.0 : math.sin(_t * 1.8 + b.actor.id.hashCode % 7);
      final c = b.at + Offset(0, 2 * breath), r = 11.0 * pop;
      if (r <= 0) continue;
      final glow = r * (1.75 + 0.1 * breath);
      canvas.drawCircle(c, glow, Paint()..shader = ui.Gradient.radial(c, glow, [col.withValues(alpha: 0.45), col.withValues(alpha: 0)]));
      _bubbleFace(canvas, c, r, res);
      if (b.count < 2) continue;
      final tp = _words.of(('×', b.count, textScale), () => TextPainter(
            text: TextSpan(text: '×${b.count}', style: const TextStyle(color: Lumi.ink, fontSize: 10, fontWeight: FontWeight.w800)),
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.linear(textScale),
          )..layout());
      final at = c + Offset(r * 0.55, r * 0.15);
      canvas.drawRRect(RRect.fromRectAndRadius((at & tp.size).inflate(2.5), const Radius.circular(7)), Paint()..color = const Color(0xFFFFF4E8).withValues(alpha: 0.94));
      tp.paint(canvas, at);
    }
  }

  void _popAt(Offset world, String text, Res res, {Offset? bubble}) {
    _pops.add(_Pop(world, text, res, bubble: bubble));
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
    final shown = shownZones;
    for (var zy = -1; zy <= kZonesPerSide; zy++) {
      for (var zx = -1; zx <= kZonesPerSide; zx++) {
        final inside = zx >= 0 && zy >= 0 && zx < kZonesPerSide && zy < kZonesPerSide;
        if (inside && shown.contains(zoneOfCell(zx * kZoneCells, zy * kZoneCells))) continue;
        double out(double v, int z) => math.max(0, math.max(z * kZoneCells - v, v - (z + 1) * kZoneCells));
        final dx = out(c.$1, zx), dy = out(c.$2, zy);
        cloud = math.max(cloud, near(math.sqrt(dx * dx + dy * dy), 6));
      }
    }
    final close = ((zoom - kMinZoom) / (1 - kMinZoom)).clamp(0.15, 1.0);
    return {'amb_water_fountain': water * close, 'amb_garden_windchime': garden * close, 'amb_cloud_mist': 0.8 * cloud * close};
  }

  /// The squares shown without clouds: the opened ones, or all of them in the
  /// tester's preview.
  Set<String> get shownZones => DevSandbox.cloudsOpen ? {...allZones()} : grid.unlocked;

  String? lockedZoneAt(Offset screen) {
    final g = screenToGrid(screen);
    final x = g.$1.floor(), y = g.$2.floor();
    if (!IslandGrid.inBounds(x, y)) return null;
    final z = zoneOfCell(x, y);
    return shownZones.contains(z) || !zoneNames.containsKey(z) ? null : z;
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
    final g = screenToGround(screen);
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
    _burst(_middleOf(p, d), const Color(0xFFFFF4E8), 14);
    // a building landing on a creature: the creature hops to the nearest free cell
    for (final a in actors) {
      final c = a.cell;
      if (grid.occupantAt(c.x, c.y) == p.id && !grid.standable(c.x, c.y)) {
        final spot = grid.nearestFree(c.x, c.y, reserved: _reserved(a));
        if (spot == null) continue;
        a.stroll = null;
        a.stop = null;
        if (_canMove(a)) {
          a.path = [spot];
          a.mode = CreatureMode.walk;
          a.waitsForWalk = 0;
        } else {
          a.x = spot.x + 0.5;
          a.y = spot.y + 0.5;
          a.hop = 1;
          onCreatureMoved(a.id, spot.x, spot.y);
        }
        _reply(a, const ['嘿咻，讓個位子～', '好的好的，這裡給你', '哇，新房子！'], 1.8);
      }
    }
    _recheck();
  }

  void removePlacement(int id) {
    final p = grid.placements[id];
    grid.remove(id);
    if (p != null) {
      final d = catalog[p.defId]!;
      _burst(_middleOf(p, d), const Color(0xFFD9C9F2), 12);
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
    // Close up the whole screen is land: the sky, its clouds, the mountains and
    // the cliffs would all be painted over, so they are not painted at all.
    final inland = skipHidden && coversView(Rect.fromCenter(center: cam, width: size.x / zoom, height: size.y / zoom));
    if (!inland) {
      canvas.drawRect(
          rect,
          Paint()
            ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [l.sky1, l.sky2]));
      _drawCloudSea(canvas, rect, null, 0.9);
    } else if (shaders.cloud case final sky?) {
      // kept for when the sky shows again: the web never frees a replaced one
      _shaders.of('sky', sky);
    }

    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);
    canvas.scale(zoom);
    canvas.translate(-cam.dx, -cam.dy);
    final budget = weatherBudget;
    weatherPaint.beginFrame(budget);
    _leaves = 0;
    _snowBytes.clear();
    final vis = visibleCells(), view = Rect.fromCenter(center: cam, width: size.x / zoom, height: size.y / zoom);
    final air = SceneLight(l.r * l.grade.gainR, l.g * l.grade.gainG, l.b * l.grade.gainB, l.night, l.filter, (l.r, l.g, l.b, l.sat, l.grade),
            shade: l.tone.shadow, shadeStrength: 1 - 0.3 * l.night, hazed: l.hazed, snow: snowy ? creamed(l) : null),
        rich = !saver && !lowDetail;
    scenery.behind(canvas, view, cam, air, time, rich: rich, calm: calm, water: saver ? null : shaders.fall, shaders: _shaders, inland: inland);
    _drawGround(canvas, vis, l);
    _chooseSpots();
    _drawPathOrnaments(canvas, vis, l);
    // sorted once, for the shadows and for what stands on them
    final standing = _inDepth(vis);
    _drawBuildingShadows(canvas, standing, l);
    if (!buildMode && !photoMode) _drawAuraRange(canvas);
    _drawEntities(canvas, standing, l);
    _drawDistricts(canvas, vis, l);
    if (!saver && !buildMode) {
      _cloudShadows.paint(canvas, coast: _coast, view: view, time: _t, color: l.tone.shadow, alpha: l.mood.cloudShadow);
    }
    _drawLockedZones(canvas, view, l);
    if (!saver && !buildMode) _drawHaze(canvas, view, l);
    // what can be tapped or read is always above the haze, and above falling snow
    if (snowy) {
      scenery.before(canvas, view, air, time, rich: rich, calm: calm);
      _drawSnowfall(canvas);
    }
    _drawReady(canvas);
    _drawZoneLabels(canvas, view);
    if (!snowy) scenery.before(canvas, view, air, time, rich: rich, calm: calm);
    if (buildMode) _drawBuildOverlay(canvas, vis);
    for (final p in _particles) {
      canvas.save();
      p.render(canvas);
      canvas.restore();
    }
    canvas.restore();
    if (weatherShown && weather != Weather.none) {
      weatherPaint.overlay(canvas, Size(size.x, size.y), weather, budget, _t);
    }
    _drawSeasonAir(canvas, l);
    // over the world, under everything that is read or tapped
    if (cinema && !saver && !buildMode) paintCinema(canvas, Size(size.x, size.y), l.mood);
    if (!photoMode) _drawBubbles(canvas);
    _drawKeepBubbles(canvas);
    _drawWishBubbles(canvas);
    if (!photoMode) _drawPops(canvas);
    if (!photoMode) _drawLoupe(canvas);
    super.render(canvas);
  }

  /// Falling snow in screen space, painted from inside the world's transform.
  /// Buttons, pages and bubbles all come later and stay in front of it.
  void _drawSnowfall(Canvas canvas) {
    canvas.save();
    canvas.translate(cam.dx, cam.dy);
    canvas.scale(1 / zoom);
    canvas.translate(-size.x / 2, -size.y / 2);
    snowFall.paint(canvas, Size(size.x, size.y), _t, light: saver || lowDetail, density: particleDensity, pan: calm ? Offset.zero : cam);
    canvas.restore();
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

  /// Lv.4 and 5: a soft ring of light on the ground.
  void _drawLevelRing(Canvas canvas, Placement p) {
    final d = catalog[p.defId]!;
    final c = _middleOf(p, d);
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
    final c = _middleOf(p, d);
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

  /// Draws [readyBubbles] from inside the world's transform.
  void _drawReady(Canvas canvas) {
    final r = _bubbleRadius / zoom;
    for (final b in readyBubbles) {
      final bob = calm ? 0.0 : 3 * math.sin(_t * 2 + b.id);
      _bubbleFace(canvas, screenToWorld(b.at) - Offset(0, bob), r, b.res);
    }
  }

  void _drawPops(Canvas canvas) {
    for (final p in _pops) {
      // the bubble melts: a ring that grows a little and fades
      final from = p.bubble;
      if (from != null && p.age < 0.4) {
        final k = p.age / 0.4;
        canvas.drawCircle(
            worldToScreen(from),
            _bubbleRadius * (calm ? 1 : 1 + 0.6 * k),
            Paint()..color = const Color(0xFFFFF4E8).withValues(alpha: 0.8 * (1 - k)));
      }
      final t = p.age / _Pop.life;
      final at = worldToScreen(p.at) - Offset(0, 46 * t);
      final fade = t > 0.65 ? (1 - t) / 0.35 : 1.0;
      final tp = TextPainter(
        text: TextSpan(
            text: p.text,
            style: TextStyle(color: Lumi.ink.withValues(alpha: fade), fontSize: 14, fontWeight: FontWeight.w800)),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.linear(textScale),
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
    final rich = !saver && !lowDetail, still = calm || saver || lowDetail;
    final zonesInView = <(int, int)>[];
    final shown = shownZones;
    for (var d = 0; d <= 2 * (kZonesPerSide - 1); d++) {
      for (var zx = math.max(0, d - kZonesPerSide + 1); zx <= math.min(d, kZonesPerSide - 1); zx++) {
        final zy = d - zx, id = zoneId(zx, zy);
        if (!shown.contains(id) && !_dissolving.containsKey(id)) continue;
        // cull whole zones outside the view
        if ((zx + 1) * kZoneCells < v.x0 || zx * kZoneCells > v.x1) continue;
        if ((zy + 1) * kZoneCells < v.y0 || zy * kZoneCells > v.y1) continue;
        zonesInView.add((zx, zy));
      }
    }
    final items = <GroundItem>[];
    List<GroundItem> zone(Canvas c, int zx, int zy, bool high) => groundArt.zone(c, grid, zx, zy,
        high: high, light: l, buildings: grid.changes, rich: rich, far: lowDetail, under: (c) => _zoneBase(c, zx, zy, toned(l, GroundMat.plant)));

    for (final (zx, zy) in zonesInView) {
      items.addAll(zone(canvas, zx, zy, false));
    }
    groundArt.ripples(canvas, grid, zonesInView, _t, l, calm: calm || saver, rich: rich);
    ground.prune(time);
    ground.drawPrints(canvas, time, 0, toned(l, GroundMat.snow));
    final view = Rect.fromCenter(center: cam, width: size.x / zoom, height: size.y / zoom);
    ground.draw(canvas, items, view, time, groundArt.image, (k) => toned(l, k == GroundItemKind.puff ? GroundMat.snow : GroundMat.plant), move: !still);
    for (final (zx, zy) in zonesInView) {
      zone(canvas, zx, zy, true);
    }
    ground.drawPrints(canvas, time, 1, toned(l, GroundMat.snow));
    groundArt.falls(canvas, grid, v, _t, l, calm: calm, rich: rich, far: lowDetail);
    if (l.glow > 0) _drawLampLight(canvas, v, l);
  }

  /// Lamps throw a round pool of light on the ground at night.
  void _drawLampLight(Canvas canvas, ({int x0, int x1, int y0, int y1}) v, Lighting l) {
    for (final p in grid.placements.values) {
      if (p.x < v.x0 - 3 || p.x > v.x1 + 3 || p.y < v.y0 - 3 || p.y > v.y1 + 3 || p.id == movingPlacement) continue;
      final d = catalog[p.defId];
      if (d == null || d.category != 'lighting') continue;
      // snow throws the light back: a wider, a little fainter pool
      final c = _middleOf(p, d), r = kTileW * (1.25 + 0.35 * d.w) * (snowy ? 1.15 : 1), k = l.glow * (snowy ? 0.9 : 1);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, 0.5);
      canvas.drawCircle(Offset.zero, r, Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(Offset.zero, r, [
          const Color(0xFFFFB95E).withValues(alpha: 0.36 * k),
          const Color(0xFFFFA060).withValues(alpha: 0.13 * k),
          const Color(0x00FFA060),
        ], const [0, 0.5, 1]));
      canvas.restore();
    }
  }

  /// Lawn of a zone.
  void _zoneBase(Canvas canvas, int zx, int zy, ColorFilter filter) {
    final x0 = zx * kZoneCells, y0 = zy * kZoneCells;
    final lawn = _zonePath(zx, zy, grow: 0.012);
    canvas.drawPath(lawn, snowy ? groundArt.lawnPaint(light) : groundArt.terrainPaint(Terrain.grass, filter));
    if (snowy) canvas.drawPath(lawn, groundArt.snowVeil(light));
    // large soft patches of light and shade, so that the lawn does not look like wallpaper.
    // They belong to places on the whole island, so they cross from zone to zone
    // without a line (the zone's picture is clipped to the zone).
    const every = 4;
    for (var gy = (y0 - 4) ~/ every; gy <= (y0 + kZoneCells + 4) ~/ every; gy++) {
      for (var gx = (x0 - 4) ~/ every; gx <= (x0 + kZoneCells + 4) ~/ every; gx++) {
        final h = ((gx * 7919) ^ (gy * 104729)) & 0xFFFFF;
        final c = gridToWorld(gx * every + (h % 40) / 10, gy * every + (h ~/ 64 % 40) / 10), r = 60.0 + h % 70;
        // on snow: soft drifts of cream and lilac shade
        final col = snowy
            ? ((gx + gy).isEven ? const Color(0xFFFFF4E8) : const Color(0xFFC3BBE6))
            : ((gx + gy).isEven ? const Color(0xFFE6F6B8) : const Color(0xFF7FB56A));
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.scale(1, 0.5);
        final deep = snowy ? 0.18 : 0.30;
        canvas.drawCircle(Offset.zero, r, Paint()..colorFilter = filter..shader = ui.Gradient.radial(Offset.zero, r, [col.withValues(alpha: deep), col.withValues(alpha: 0)]));
        canvas.restore();
      }
    }
  }

  ui.Image? _cloudNoise;

  /// Off only where a test measures how the lamps change from frame to frame.
  @visibleForTesting
  bool cinema = true;
  final CloudShadows _cloudShadows = CloudShadows();
  late final Path _coast = Path()..addPolygon(Scenery.shore.line, true);

  /// Off only where a test paints the hidden layers to compare.
  @visibleForTesting
  bool skipHidden = true;

  /// How often words were laid out.
  @visibleForTesting
  int get textLayouts => _words.layouts;

  /// Whether land fills all of [view] (world): its middle is on the island and
  /// no piece of the coast comes near it.
  @visibleForTesting
  bool coversView(Rect view) {
    final near = view.inflate(8), line = Scenery.shore.line;
    if (!_coast.contains(view.center)) return false;
    for (var i = 0; i < line.length; i++) {
      if (near.overlaps(Rect.fromPoints(line[i], line[(i + 1) % line.length]))) return false;
    }
    return true;
  }

  /// [clip] null: the open sky below the island. Otherwise the cloud that lies on
  /// the island and hides what is under it.
  void _drawCloudSea(Canvas canvas, Rect screenRect, Path? clip, double opacity, {double dissolve = 0, Object? key}) {
    final prog = shaders.cloud, noise = _cloudNoise, m = light.mood, sky = clip == null;
    final paint = Paint();
    if (prog != null && noise != null) {
      final sh = _shaders.of(key ?? 'sky', prog);
      // the sky is far away: it follows the camera and the zoom only half
      final centre = sky ? Offset(size.x / 2, size.y / 2) : Offset.zero;
      sh
        ..setFloat(0, centre.dx)
        ..setFloat(1, centre.dy)
        ..setFloat(2, _t)
        ..setFloat(3, sky ? cam.dx : 0)
        ..setFloat(4, sky ? cam.dy : 0)
        ..setFloat(5, sky ? math.sqrt(zoom) : 1.0)
        ..setFloat(6, light.night)
        ..setFloat(7, dissolve)
        ..setFloat(8, opacity)
        ..setFloat(9, sky ? 0 : 1)
        ..setFloat(10, m.cloudLit.r)
        ..setFloat(11, m.cloudLit.g)
        ..setFloat(12, m.cloudLit.b)
        ..setFloat(13, m.cloudShade.r)
        ..setFloat(14, m.cloudShade.g)
        ..setFloat(15, m.cloudShade.b)
        ..setImageSampler(0, noise, filterQuality: FilterQuality.low);
      paint.shader = sh;
    } else {
      paint.color = Color.lerp(m.cloudShade, m.cloudLit, 0.6)!.withValues(alpha: opacity * (1 - dissolve));
    }
    if (clip == null) {
      canvas.drawRect(screenRect, paint);
    } else {
      canvas.save();
      canvas.clipPath(clip);
      canvas.drawRect(clip.getBounds(), paint);
      canvas.restore();
    }
  }

  Path? _blanket;
  List<(Offset, double, bool)> _tufts = const [];
  int _blanketOf = -1;

  /// Squares that have not been opened lie under one blanket of clouds; its border
  /// is made of puffs, so that no straight line is seen. The coast stays free.
  void _drawLockedZones(Canvas canvas, Rect view, Lighting l) {
    final shown = shownZones, open = shown.length;
    if (_blanketOf != open) {
      _blanketOf = open;
      Path? all;
      final tufts = <(Offset, double, bool)>[];
      for (final id in allZones()) {
        if (shown.contains(id)) continue;
        final z = zoneXY(id), p = _zonePath(z.zx, z.zy, grow: 0.02);
        all = all == null ? p : Path.combine(PathOperation.union, all, p);
        for (final (dx, dy) in const [(1, 0), (0, 1), (-1, 0), (0, -1)]) {
          if (isLand(z.zx + dx, z.zy + dy) && !shown.contains(zoneId(z.zx + dx, z.zy + dy))) continue;
          for (var k = 0; k < 7; k++) {
            final along = (k + 0.5) / 7 * kZoneCells, h = (z.zx * 71 + z.zy * 131 + dx * 17 + dy * 29 + k * 53) % 97 / 97;
            final x = z.zx * kZoneCells + (dx == 0 ? along : (dx > 0 ? kZoneCells - 0.5 : 0.5)), y = z.zy * kZoneCells + (dy == 0 ? along : (dy > 0 ? kZoneCells - 0.5 : 0.5));
            tufts.add((gridToWorld(x + (h - 0.5) * 0.8, y + (0.5 - h) * 0.8), 118 + 46 * h, h > 0.5));
          }
        }
      }
      tufts.sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
      _blanket = all;
      _tufts = tufts;
    }
    final blanket = _blanket;
    if (blanket != null && blanket.getBounds().overlaps(view)) _drawCloudSea(canvas, blanket.getBounds(), blanket, 1, key: 'blanket');
    final puff = scenery.image('cloud_b');
    if (puff != null) {
      final src = Rect.fromLTWH(0, 0, puff.width.toDouble(), puff.height.toDouble());
      final p = Paint()
        ..colorFilter = l.filter
        ..filterQuality = FilterQuality.medium;
      for (final (i, (at, w, flip)) in _tufts.indexed) {
        final r = Rect.fromCenter(center: at + Offset(calm ? 0 : 4 * math.sin(time * 0.3 + i), 0), width: flip ? -w : w, height: w * puff.height / puff.width);
        if (!Rect.fromCenter(center: at, width: w * 1.2, height: w).overlaps(view)) continue;
        if (flip) {
          canvas
            ..save()
            ..translate(at.dx * 2, 0)
            ..scale(-1, 1)
            ..drawImageRect(puff, src, Rect.fromCenter(center: at, width: w, height: r.height), p)
            ..restore();
        } else {
          canvas.drawImageRect(puff, src, r, p);
        }
      }
    }
    for (final e in _dissolving.entries) {
      final z = zoneXY(e.key), path = _zonePath(z.zx, z.zy, grow: 0.6);
      _drawCloudSea(canvas, path.getBounds(), path, 1, dissolve: e.value, key: e.key);
    }
  }

  /// Air between the eye and the far (upper) end of the picture: barely there
  /// close up, more when the whole island is in view.
  void _drawHaze(Canvas canvas, Rect view, Lighting l) {
    final k = ((1 - zoom) / 0.6).clamp(0.0, 1.0), a = 0.05 + 0.17 * k * k * (3 - 2 * k);
    final area = Rect.fromLTRB(view.left, view.top, view.right, view.top + view.height * 0.45);
    canvas.drawRect(area, Paint()..shader = ui.Gradient.linear(area.topCenter, area.bottomCenter, [l.haze.withValues(alpha: a), l.haze.withValues(alpha: 0)]));
  }

  void _drawZoneLabels(Canvas canvas, Rect view) {
    if (photoMode || sightseeing) return;
    final shown = shownZones;
    for (final id in allZones()) {
      if (shown.contains(id)) continue;
      final z = zoneXY(id);
      final c = gridToWorld(z.zx * kZoneCells + 6.0, z.zy * kZoneCells + 6.0);
      if (!view.inflate(160).contains(c)) continue;
      final can = canUnlockZone(id, grid.unlocked);
      final label = can ? '${zoneNames[id]}\n${zoneCost(id, grid.unlocked)} 星光' : '${zoneNames[id]}\n先解鎖旁邊的區域';
      _label(canvas, c, label, can ? const Color(0xFF9C84D6) : const Color(0xFFB8AFC6), big: zoneTier(id) == ZoneTier.secret);
    }
  }

  final TextCache _words = TextCache();

  void _label(Canvas canvas, Offset c, String text, Color color, {bool big = false}) {
    final tp = _words.of((text, color, big, textScale), () => TextPainter(
          text: TextSpan(
              text: text,
              style: TextStyle(color: color, fontSize: big ? 26 : 22, fontWeight: FontWeight.w800, height: 1.25)),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(textScale),
        )..layout());
    final r = Rect.fromCenter(center: c, width: tp.width + 36, height: tp.height + 18);
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(22)),
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.82));
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  List<DepthBox> _standing = const [];
  Object? _standingOf;
  List<ThemeDistrict> _districts = const [];

  /// Buildings, and the cells of terraces that can cover what stands behind them,
  /// from back to front. Sorted only when the island has changed.
  void _sortStanding() {
    final now = (identityHashCode(grid), grid.changes, grid.ground.revision, movingPlacement);
    if (_standingOf == now) return;
    _standingOf = now;
    final g = grid.ground, boxes = <DepthBox>[];
    for (final p in grid.placements.values) {
      final d = catalog[p.defId];
      if (d == null || p.id == movingPlacement) continue;
      boxes.add(DepthBox(p, p.id, p.x.toDouble(), p.y.toDouble(), p.x + d.w.toDouble(), p.y + d.h.toDouble()));
    }
    for (final e in g.cells.entries) {
      if (e.value.elevation == 0) continue;
      final x = e.key % kGrid, y = e.key ~/ kGrid;
      if (g.heightAt(x - 1, y) == 1 && g.heightAt(x, y - 1) == 1 && g.heightAt(x - 1, y - 1) == 1) continue;
      boxes.add(DepthBox(math.Point(x, y), e.key, x.toDouble(), y.toDouble(), x + 1.0, y + 1.0, layer: 0));
    }
    _standing = depthSorted(boxes);
    _districts = districtsOf(grid.placements.values, catalog);
  }

  @visibleForTesting
  List<Object> drawingOrder() => [for (final b in _inDepth((x0: 0, x1: kGrid - 1, y0: 0, y1: kGrid - 1))) b.item];

  List<DepthBox> _inDepth(({int x0, int x1, int y0, int y1}) v) {
    _sortStanding();
    final seen = [
      for (final b in _standing)
        if (b.x1 >= v.x0 && b.x0 <= v.x1 && b.y1 >= v.y0 && b.y0 <= v.y1) b,
    ];
    final walkers = <DepthBox>[
      for (final (i, a) in actors.indexed)
        if (a.mode != CreatureMode.held && a.x >= v.x0 - 1 && a.x <= v.x1 + 1 && a.y >= v.y0 - 1 && a.y <= v.y1 + 1) DepthBox(a, i, a.x - 0.28, a.y - 0.28, a.x + 0.28, a.y + 0.28, layer: 2),
      for (final (i, d) in decor.indexed)
        if (shows(d) && d.x! >= v.x0 && d.x! <= v.x1 && d.y! >= v.y0 && d.y! <= v.y1)
          DepthBox(d, 2000 + i, d.x! + 0.2, d.y! + 0.2, d.x! + 0.8, d.y! + 0.8, layer: 2),
    ]..sort((a, b) => a.depth != b.depth ? a.depth.compareTo(b.depth) : a.id - b.id);
    // walkers among themselves are already in order; each goes behind the last thing it hides
    final slots = List.generate(seen.length + 1, (_) => <DepthBox>[]);
    for (final w in walkers) {
      slots[depthIndex(seen, w)].add(w);
    }
    return [
      for (var i = 0; i <= seen.length; i++) ...[...slots[i], if (i < seen.length) seen[i]],
    ];
  }

  /// Everything that stands on the ground and is painted there, in order.
  @visibleForTesting
  List<Object> get paintedForTest => [for (final b in _inDepth(_everywhere)) b.item];

  void _drawEntities(Canvas canvas, List<DepthBox> all, Lighting l) {
    final g = grid.ground;
    // edges of terraces are only drawn again where somebody lower stands right behind
    final low = <int>{};
    for (final b in all) {
      if (b.layer == 0 || g.heightAt(b.x0.floor(), b.y0.floor()) == 1) continue;
      for (var y = b.y0.floor(); y <= b.y1.floor() + 1; y++) {
        for (var x = b.x0.floor(); x <= b.x1.floor() + 1; x++) {
          low.add(IslandGrid.cellIndex(x, y));
        }
      }
    }
    for (final b in all) {
      switch (b.item) {
        case final Placement p:
          if (p.level >= 4) _drawLevelRing(canvas, p);
          _drawBuilding(canvas, p, l);
          if (weatherShown && weather.wet > 0) _drawRoofShine(canvas, p);
          if (p.level > 1 && !lowDetail) _drawLevelSparkle(canvas, p);
          if (festival != null && _decorated.contains(p.id)) {
            final d = catalog[p.defId]!, at = _middleOf(p, d) + Offset(d.w * kTileW * 0.3, 4);
            paintOrnament(canvas, festival!, at, time, p.id, calm: calm || saver || lowDetail, night: l.night);
          }
          if (snowy && !buildMode && _decorated.contains(p.id)) {
            // along the two front edges of its ground
            final d = catalog[p.defId]!, at = _middleOf(p, d), w = d.w * kTileW / 2, h = d.h * kTileH / 2;
            hangString(canvas, _strings, at + Offset(-w * 0.78, h * 0.10), at + Offset(-w * 0.10, h * 0.78), p.id, time, calm: calm);
            _strings.draw(canvas, l.night);
          }
        case final DecorItem d:
          paintDecor(canvas, d, groundToWorld(grid, d.x! + 0.5, d.y! + 0.5));
        case final CreatureActor a:
          _drawCreature(canvas, a, l);
        case math.Point(:final x, :final y):
          final cell = IslandGrid.cellIndex(x.toInt(), y.toInt());
          if (low.contains(cell)) {
            groundArt.redrawHigh(canvas, grid, x.toInt(), y.toInt(), l, rich: !saver && !lowDetail, far: lowDetail, time: _t, calm: calm);
            ground.drawPrints(canvas, time, 1, toned(l, GroundMat.snow), cell: cell);
          }
      }
    }
  }

  /// Where a building meets the ground. Buildings on the lawn get theirs in one
  /// pass before anything stands, so no shadow lies on a neighbour; those on a
  /// terrace get it just before they are drawn, after the terrace itself.
  void _buildingShadow(Canvas canvas, Placement p, Lighting l, {double alpha = 1}) {
    final d = catalog[p.defId]!;
    if (d.category == 'paths' || d.id == 'picnic_blanket') return;
    ContactShadow.building(canvas, _middleOf(p, d), d.w * kTileW, d.h * kTileH, l, alpha: alpha);
  }

  void _drawBuildingShadows(Canvas canvas, List<DepthBox> standing, Lighting l) {
    for (final b in standing) {
      final p = b.item;
      if (p is Placement && grid.ground.heightAt(p.x, p.y) == 0) _buildingShadow(canvas, p, l);
    }
  }

  void _drawRoofShine(Canvas canvas, Placement p) {
    final d = catalog[p.defId]!, meta = metaFor(d), mask = _masks[d.id];
    if (meta == null || mask == null || d.category == 'paths' || d.category == 'water') return;
    final shape = _roofs[d.id] ??= roofPoints(mask.at);
    final centre = _middleOf(p, d), scale = kTileW / meta.tileW, side = meta.res.toDouble();
    weatherPaint.roof(canvas, [
      for (final u in shape) centre + Offset((u.dx * side - meta.anchorX) * (p.flipped ? -scale : scale), (u.dy * side - meta.anchorY) * scale),
    ], weather.wet, calm ? 0 : weather.rain, _t, p.id);
  }

  (Object, int, int, Festival?, bool, IslandLook)? _spotsOf;

  /// Lamps first, then every few cells of path; chosen once per change of the island.
  void _chooseSpots() {
    final fewer = saver || lowDetail;
    final now = (identityHashCode(grid), grid.changes, grid.ground.revision, festival, fewer, look);
    if (_spotsOf == now) return;
    _spotsOf = now;
    if (festival == null && !snowy) {
      _decorated = const {};
      return;
    }
    final all = <Object>[
      for (final p in grid.placements.values)
        if (catalog[p.defId]?.category == 'lighting') p.id,
      for (final e in grid.ground.cells.entries)
        if (e.value.path != null && (e.key % kGrid + e.key ~/ kGrid * 2) % 5 == 0) math.Point(e.key % kGrid, e.key ~/ kGrid),
    ];
    final most = festivalSpots(fewer), step = math.max(1.0, all.length / most);
    _decorated = {for (var i = 0.0; i < all.length; i += step) all[i.floor()]};
  }

  /// Under everything that stands, so no friend or house is ever covered.
  void _drawPathOrnaments(Canvas canvas, ({int x0, int x1, int y0, int y1}) v, Lighting l) {
    final f = festival;
    if (f == null && !snowy || buildMode) return;
    for (final c in _decorated.whereType<math.Point<int>>()) {
      if (c.x < v.x0 || c.x > v.x1 || c.y < v.y0 || c.y > v.y1) continue;
      if (f != null) paintOrnament(canvas, f, groundToWorld(grid, c.x + 0.12, c.y + 0.5), time, c.x * 7 + c.y, calm: calm || saver || lowDetail, night: l.night);
      // a string along the far edge of the cell
      if (snowy) {
        hangString(canvas, _strings, groundToWorld(grid, c.x + 0.15, c.y + 0.08), groundToWorld(grid, c.x + 0.92, c.y + 0.08), c.x * 7 + c.y, time, calm: calm);
      }
    }
    _strings.draw(canvas, l.night);
  }

  /// A festival day: 24 pieces (8 when saving); any other day of the season a quarter.
  void _drawSeasonAir(Canvas canvas, Lighting l) {
    final f = festival ?? season;
    // leaves and petals rest while it rains
    // under the 雪絨 look the only thing in the air is snow
    if (f == null || snowy || calm || _raining || photoMode && lowDetail) return;
    final full = festivalParticles(saver || lowDetail) * particleDensity;
    paintSeasonAir(canvas, f, Size(size.x, size.y), time, count: (festival != null ? full : full / 4).round(), night: l.night);
  }

  /// Three or more buildings of a series close together: their own quiet weather.
  void _drawDistricts(Canvas canvas, ({int x0, int x1, int y0, int y1}) v, Lighting l) {
    if (calm || photoMode && lowDetail) return;
    final n = (saver ? 5 : 16) * particleDensity * (lowDetail ? 0.6 : 1);
    for (final d in _districts) {
      if (d.x + d.radius < v.x0 || d.x - d.radius > v.x1 || d.y + d.radius < v.y0 || d.y - d.radius > v.y1) continue;
      // no petals or autumn leaves over snow
      final shown = snowy && (d.series == ThemeSeries.spring || d.series == ThemeSeries.autumn)
          ? ThemeDistrict(ThemeSeries.winter, d.x, d.y, d.radius, d.count)
          : d;
      paintMood(canvas, shown, gridToWorld(d.x, d.y), time, count: math.min(26, (n * (0.7 + d.count * 0.1)).round()), night: l.night, lift: kRise * grid.heightUnder(d.x, d.y));
    }
  }

  /// Decode size for the current zoom: half-size frames when zoomed out.
  int get _down => lowDetail || saver || zoom * pixelRatio < 1.35 ? 2 : 1;

  final Map<String, int> _need = {};
  final GlowStamps _bloom = GlowStamps();

  @visibleForTesting
  int get glowStamps => _bloom.length;

  /// Picture and light of a kind of building for this moment. Both are switched
  /// together and only when both are ready; until then the pair shown last stays.
  @visibleForTesting
  ({ui.Image image, ui.Image? light, double glow})? loopFrame(BuildingDef d, SpriteMeta meta, bool lit) {
    final need = saver ? null : (_need[d.id] = needDown(meta.tileW / kTileW, zoom, pixelRatio, was: _need[d.id] ?? 1));
    loops.see(LoopNeed(d.id, meta.res, meta.frames, lit: lit, down: need), time);
    final plan = loops.planOf(d.id, down: need), n = meta.frames, s = _shownLoops[d.id] ??= LoopShown();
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
    final centre = _middleOf(p, d);
    if (ghost || grid.ground.heightAt(p.x, p.y) > 0) _buildingShadow(canvas, p, l, alpha: alpha);
    final meta = metaFor(d);
    final pop = _placePop[p.id];
    final popScale = pop == null ? 1.0 : 1 + 0.12 * math.sin(pop * math.pi);
    final frame = meta == null ? null : loopFrame(d, meta, d.hasEmissive && l.glow > 0);
    if (meta == null || frame == null) {
      _silhouette(canvas, d, centre, l, alpha);
      return;
    }
    if (!_masks.containsKey(d.id)) _readMask(d.id, frame.image);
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
        // the light does not pulse: the pictures breathe already, and nothing flickers
        ..setFloat(7, 0)
        ..setFloat(8, 0)
        ..setFloat(9, l.grade.liftR)
        ..setFloat(10, l.grade.liftG)
        ..setFloat(11, l.grade.liftB)
        ..setFloat(12, l.grade.gainR)
        ..setFloat(13, l.grade.gainG)
        ..setFloat(14, l.grade.gainB)
        ..setFloat(15, l.grade.sat)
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
    if (snowy) {
      // one still picture over the moving one, under the same light
      final snow = textures.get(snowAsset(d.id));
      if (snow != null) {
        _snowBytes[d.id] = snow.width * snow.height * 4;
        canvas.drawImageRect(snow, all(snow), whole, Paint()
          ..colorFilter = l.filter
          ..filterQuality = _smooth
          ..color = Color.fromRGBO(0, 0, 0, alpha));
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
    // a soft halo around windows and lamps
    if (lamp != null && !saver && !lowDetail) {
      _bloom.paint(canvas, d.id, lamp, whole, (d.category == 'lighting' ? 0.45 : 0.35) * math.min(1.0, l.glow / 1.6) * frame.glow * alpha);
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
  ({ui.Image image, ui.Image? light, SpriteMeta meta, String stem})? frameOf(CreatureActor a, {bool lit = false}) {
    if (!a.creature.moving) {
      final img = textures.get(textureKey(a.creature.still, 1));
      final meta = a.idleMeta;
      return img == null || meta == null ? null : (image: img, light: null, meta: meta, stem: '');
    }
    final move = a.moveMeta, idle = a.idleMeta, dir = a.creature.dir;
    if (idle == null) return null;
    final String stem;
    final SpriteMeta meta;
    var fps = 10.0;
    if (move != null && a.mode == CreatureMode.walk && a.hasMoveFrames) {
      stem = '${a.moveKind}_${a.dir}';
      meta = move;
      fps = move.frames * a.habit.speed / kStride; // the feet keep up with the ground
    } else if (move != null && a.mode == CreatureMode.interact && a.hasInteractFrames) {
      stem = 'interact';
      meta = move;
      fps = move.fps.toDouble();
    } else {
      stem = a.mode == CreatureMode.sit || a.stop == Stop.nap || a.creature.stillAsleep ? 'anim_sleep' : 'anim_idle';
      meta = idle;
    }
    final folder = stem.startsWith('anim_') ? dir : '$dir/island', n = meta.frames, id = 'friend:${a.id}';
    // friends are small on the island: never decode more than the screen can show
    final shrunk = meta.ppu / (kTileW / math.sqrt2 * kCreatureScale * zoom * pixelRatio) / (saver ? 0.5 : 1);
    final down = shrunk >= 3.9 ? 4 : (shrunk >= 1.9 ? 2 : 1), walking = a.mode == CreatureMode.walk;
    loops.see(LoopNeed(id, meta.res, n, lit: lit, down: down, moving: walking), time);
    final plan = loops.planOf(id, down: down);
    final still = plan.step >= n || (calm && !walking);
    final i = still ? 0 : ((a.animT * fps).floor() % n) ~/ plan.step * plan.step;
    String two(int k) => k.toString().padLeft(2, '0');
    String base(int k) => textureKey('$folder/${stem}_${two(k)}.webp', plan.down);
    // the light layer is stored at half the size already
    String light(int k) => textureKey('$folder/emit_${stem}_${two(k)}.webp', math.max(1, plan.lightDown ~/ 2));
    final b = textures.get(base(i)), e = lit ? textures.get(light(i)) : null;
    if (!still) {
      for (var k = 1; k <= 2; k++) {
        final next = (i + k * plan.step) % n ~/ plan.step * plan.step;
        textures.request(base(next));
        if (lit) textures.request(light(next));
      }
    }
    if (b != null && (!lit || e != null || a.shown?.light == null)) a.shown = FriendShown(stem, base(i), e == null ? null : light(i), meta);
    final s = a.shown;
    final img = s == null ? null : textures.get(s.base, request: false);
    if (img != null) return (image: img, light: lit && s!.light != null ? textures.get(s.light!, request: false) : null, meta: s!.meta, stem: s.stem);
    // the very first moment, or thrown out: whatever is there
    final first = b ?? textures.get(textureKey('$dir/anim_idle_00.webp', down));
    return first == null ? null : (image: first, light: null, meta: b == null ? idle : meta, stem: b == null ? 'anim_idle' : stem);
  }

  void _drawCreature(Canvas canvas, CreatureActor a, Lighting l) {
    final c = a.creature;
    final light = l.forFriends.filter;
    final feet = feetOf(a);
    final shown = frameOf(a, lit: l.glow > 0 && !saver);
    final walking = a.mode == CreatureMode.walk, own = c.moving && (!walking || (shown?.stem.startsWith('${a.moveKind}_') ?? false));
    // without a picture of the walk a friend moves in little hops, never gliding, and breathes when calm
    final step = own ? null : portraitStep(a.animT, walking: walking, still: c.stillAsleep || a.stop == Stop.nap, floats: a.floats);
    final drift = own && a.floats ? 9 + 3.5 * math.sin(a.animT * 1.7) : 0.0;
    final hopY = math.sin(a.hop * math.pi) * 14 + (step?.up ?? drift);
    ContactShadow.friend(canvas, feet, l, lift: hopY);
    if (shown == null) {
      // silhouette: a soft puff in the creature's colour
      final p = Paint()
        ..colorFilter = light
        ..color = c.main.withValues(alpha: 0.85);
      canvas.drawCircle(feet - Offset(0, 18 + hopY), 16, p);
      return;
    }
    final meta = shown.meta, img = shown.image, lamp = shown.light;
    final scale = (kTileW / math.sqrt2) * kCreatureScale / meta.ppu;
    canvas.save();
    canvas.translate(feet.dx, feet.dy - hopY);
    final squash = 1 + 0.06 * math.sin(a.hop * math.pi * 2);
    if (step != null) canvas.rotate(step.tilt);
    if (shown.stem.isEmpty || shown.stem.startsWith('anim_')) {
      // pictures at rest look to one side: mirrored for the other one
      final left = a.dir == 'fl' || a.dir == 'bl';
      if (left != c.stillFacesLeft) canvas.scale(-1, 1);
    }
    if (step != null) canvas.scale(2 - step.stretch, step.stretch);
    canvas.scale(scale / squash, scale * squash);
    canvas.translate(-meta.anchorX, -meta.anchorY);
    final side = meta.res.toDouble(), whole = Rect.fromLTWH(0, 0, side, side);
    Rect all(ui.Image i) => Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());
    canvas.drawImageRect(img, all(img), whole, Paint()
      ..colorFilter = light
      ..filterQuality = _smooth);
    if (lamp != null) {
      // lanterns, pearls and wands shine at night
      canvas.drawImageRect(lamp, all(lamp), whole, Paint()
        ..blendMode = BlendMode.plus
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(0, 0, 0, (l.glow * 0.8).clamp(0, 1)));
    }
    canvas.restore();
    if (!lowDetail && atShop(a)) {
      // on the side it looks to
      final right = a.dir == 'fr' || a.dir == 'br';
      paintKeeperProp(canvas, a.id, feet + Offset(right ? 24 : -24, 4), _t);
    }
    if (weatherShown && weather.rain > 0.15 && a.stop != Stop.shelter && a.mode != CreatureMode.held && _leaves < weatherBudget.leaves) {
      _leaves++;
      WeatherPainter.leaf(canvas, feet - Offset(-4, 58 + hopY), ((weather.rain - 0.15) / 0.3).clamp(0.0, 1.0), step?.tilt ?? 0, light);
    }
    if (!photoMode) _drawSign(canvas, a);
  }

  /// Little signs above the head: a heart, a note, a spark, a sleepy z.
  void _drawSign(Canvas canvas, CreatureActor a) {
    final s = a.sign;
    if (s == null || a.signT <= 0) return;
    final k = math.min(1.0, a.signT / 0.5), bob = calm ? 0.0 : 3 * math.sin(time * 4);
    final at = feetOf(a) - Offset(-20, 84 + bob + (a.floats ? 9 : 0));
    canvas.save();
    canvas.translate(at.dx, at.dy);
    final p = Paint();
    switch (s) {
      case Sign.heart:
        _heart(canvas, 9 * k, p..color = const Color(0xFFF07FA0).withValues(alpha: k));
      case Sign.spark:
        _twinkle(canvas, Offset.zero, 9 * k, const Color(0xFFFFD66B).withValues(alpha: k));
      case Sign.note:
        p.color = const Color(0xFF8E7CC3).withValues(alpha: k);
        canvas.drawOval(Rect.fromCenter(center: const Offset(-3, 4), width: 7, height: 5.4), p);
        canvas.drawLine(const Offset(0.2, 4), const Offset(0.2, -8), p..strokeWidth = 1.8..strokeCap = StrokeCap.round);
        canvas.drawLine(const Offset(0.2, -8), const Offset(5, -5.5), p);
      case Sign.sleep:
        final z = Paint()
          ..color = const Color(0xFF7D86C9).withValues(alpha: k)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round;
        for (final (o, r) in const [(Offset(0, 0), 5.0), (Offset(9, -9), 3.6)]) {
          canvas.drawPath(Path()..addPolygon([o + Offset(-r, -r), o + Offset(r, -r), o + Offset(-r, r), o + Offset(r, r)], false), z);
        }
    }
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
    // terraces show their own lines on top
    for (final e in grid.ground.cells.entries) {
      if (e.value.elevation == 0) continue;
      final x = e.key % kGrid, y = e.key ~/ kGrid;
      if (x < v.x0 || x > v.x1 || y < v.y0 || y > v.y1) continue;
      canvas.drawPath(_cellPath(x, y), line);
    }
    _drawBrush(canvas);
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

  Path _cellPath(int x, int y) {
    final up = Offset(0, _liftOf(x, y));
    return Path()..addPolygon([gridToWorld(x, y) - up, gridToWorld(x + 1, y) - up, gridToWorld(x + 1, y + 1) - up, gridToWorld(x, y + 1) - up], true);
  }

  // ---------------------------------------------------------------- ground editor

  /// The tool in the player's hand, or null.
  GroundBrush? _brush;
  GroundBrush? get brush => _brush;
  set brush(GroundBrush? b) {
    _brush = b;
    _hover = null;
    zonePlan = null;
  }

  /// 1: one cell, 3: a square of nine.
  int brushSize = 1;
  math.Point<int>? _brushAt, _hover;
  final Map<int, GroundCell> _strokeWas = {};
  final GroundHistory history = GroundHistory();
  GroundProblem strokeProblem = GroundProblem.none;
  bool get canUndo => history.canUndo;
  bool get canRedo => history.canRedo;

  void beginStroke() {
    _strokeWas.clear();
    _brushAt = null;
    strokeProblem = GroundProblem.none;
  }

  Iterable<math.Point<int>> _under(math.Point<int> c) => brushSize == 1
      ? [c]
      : [
          for (var dy = -1; dy <= 1; dy++)
            for (var dx = -1; dx <= 1; dx++) math.Point(c.x + dx, c.y + dy),
        ];

  void _paintCell(int x, int y, GroundBrush b) {
    final was = grid.ground.at(x, y), next = b.on(was);
    if (next == was) return;
    final pb = grid.checkGround(x, y, next);
    if (pb != GroundProblem.none) {
      strokeProblem = pb;
      return;
    }
    _strokeWas.putIfAbsent(IslandGrid.cellIndex(x, y), () => was);
    grid.setGround(x, y, next);
  }

  /// Paints the cells between the last point and this one; shown at once.
  void strokeTo(Offset screen) {
    final b = brush, c = cellAt(screen);
    if (b == null || c == null) return;
    final from = _brushAt ?? c;
    _brushAt = c;
    _hover = c;
    final n = math.max((c.x - from.x).abs(), (c.y - from.y).abs());
    for (var i = 0; i <= n; i++) {
      final x = n == 0 ? c.x : (from.x + (c.x - from.x) * i / n).round(), y = n == 0 ? c.y : (from.y + (c.y - from.y) * i / n).round();
      for (final p in _under(math.Point(x, y))) {
        if (IslandGround.inside(p.x, p.y)) _paintCell(p.x, p.y, b);
      }
    }
    changes.value++;
  }

  /// What the stroke has changed, for the database.
  Map<int, GroundCell> endStroke() {
    _brushAt = null;
    _hover = null;
    final done = {for (final k in _strokeWas.keys) k: grid.ground.at(k % kGrid, k ~/ kGrid)};
    done.removeWhere((k, v) => v == _strokeWas[k]);
    if (done.isNotEmpty) {
      history.push({for (final k in done.keys) k: _strokeWas[k]!}, done);
      _makeRoom();
    }
    _strokeWas.clear();
    changes.value++;
    return done;
  }

  // ---- a whole zone at once: shown first, painted on confirmation

  /// The zone under the finger and what the brush would do to it.
  ({int zx, int zy, int change, int skip})? zonePlan;

  void planZone(Offset screen) {
    final b = brush, c = cellAt(screen);
    zonePlan = null;
    if (b != null && c != null) {
      if (!grid.isOpen(c.x, c.y)) {
        strokeProblem = GroundProblem.outside;
      } else {
        final zx = c.x ~/ kZoneCells, zy = c.y ~/ kZoneCells;
        var change = 0, skip = 0;
        for (final p in _cellsOfZone(zx, zy)) {
          final was = grid.ground.at(p.x, p.y), next = b.on(was);
          if (next == was) continue;
          grid.checkGround(p.x, p.y, next) == GroundProblem.none ? change++ : skip++;
        }
        zonePlan = (zx: zx, zy: zy, change: change, skip: skip);
      }
    }
    changes.value++;
  }

  Iterable<math.Point<int>> _cellsOfZone(int zx, int zy) => [
        for (var y = zy * kZoneCells; y < (zy + 1) * kZoneCells; y++)
          for (var x = zx * kZoneCells; x < (zx + 1) * kZoneCells; x++) math.Point(x, y),
      ];

  /// Paints the planned zone, leaving out what the rules forbid. One step back
  /// takes all of it back.
  Map<int, GroundCell> applyZone() {
    final plan = zonePlan, b = brush;
    zonePlan = null;
    if (plan == null || b == null) return const {};
    beginStroke();
    for (final p in _cellsOfZone(plan.zx, plan.zy)) {
      _paintCell(p.x, p.y, b);
    }
    return endStroke();
  }

  Map<int, GroundCell> _restore(Map<int, GroundCell> cells) {
    final back = <int, GroundCell>{};
    for (final e in cells.entries) {
      final x = e.key % kGrid, y = e.key ~/ kGrid;
      if (grid.checkGround(x, y, e.value) != GroundProblem.none) {
        strokeProblem = grid.checkGround(x, y, e.value); // a building has been put there since
        continue;
      }
      grid.setGround(x, y, e.value);
      back[e.key] = e.value;
    }
    _makeRoom();
    changes.value++;
    return back;
  }

  /// One step back; returns the cells for the database.
  Map<int, GroundCell> undoStroke() {
    final step = history.takeUndo();
    if (step == null) return const {};
    strokeProblem = GroundProblem.none;
    history.undone(step);
    return _restore(step.before);
  }

  Map<int, GroundCell> redoStroke() {
    final step = history.takeRedo();
    if (step == null) return const {};
    strokeProblem = GroundProblem.none;
    history.redone(step);
    return _restore(step.after);
  }

  /// Something could not be stored: show what the database really holds.
  void reloadGround(IslandGround stored) => rebuild(grid.placements.values.toList(), ground: stored.copy(), quietly: true);

  /// Nobody is left standing in new water.
  void _makeRoom() {
    for (final a in actors) {
      a.path = [];
      if (a.mode == CreatureMode.walk) a.mode = CreatureMode.idle;
      final c = a.cell;
      if (grid.standable(c.x, c.y, floating: a.floats)) continue;
      final spot = grid.nearestFree(c.x, c.y, reserved: _reserved(a), floating: a.floats);
      if (spot == null) continue;
      a
        ..x = spot.x + 0.5
        ..y = spot.y + 0.5
        ..hop = 1;
      onCreatureMoved(a.id, spot.x, spot.y);
    }
  }

  /// Where the finger rests, to show what the brush would do there.
  void previewAt(Offset? screen) {
    final c = screen == null || brush == null ? null : cellAt(screen);
    if (c == _hover) return;
    _hover = c;
    changes.value++;
  }

  math.Point<int>? get previewCell => _hover;

  void _drawBrush(Canvas canvas) {
    final b = brush;
    if (b == null) return;
    final plan = zonePlan;
    if (plan != null) {
      final cells = {
        for (final p in _cellsOfZone(plan.zx, plan.zy))
          if (b.on(grid.ground.at(p.x, p.y)) != grid.ground.at(p.x, p.y)) p,
      };
      _drawPreview(canvas, b, cells);
      canvas.drawPath(_zonePath(plan.zx, plan.zy), Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 / zoom);
      return;
    }
    final c = _hover;
    if (c == null) return;
    _drawPreview(canvas, b, {
      for (final p in _under(c))
        if (IslandGround.inside(p.x, p.y)) p,
    });
  }

  /// The soft outline of the brush filled with its ground: mint where it may be
  /// used, pink with slanted lines where it may not (not told by colour alone).
  void _drawPreview(Canvas canvas, GroundBrush b, Set<math.Point<int>> cells) {
    final good = <math.Point<int>>{}, bad = <math.Point<int>>{};
    for (final p in cells) {
      final next = b.on(grid.ground.at(p.x, p.y));
      (next == grid.ground.at(p.x, p.y) || grid.checkGround(p.x, p.y, next) == GroundProblem.none ? good : bad).add(p);
    }
    final up = Offset(0, cells.isEmpty ? 0 : (b.height != null ? kRise * b.height! : _liftOf(cells.first.x, cells.first.y)));
    if (good.isNotEmpty) {
      final shape = TerrainEdges.path(good).shift(-up);
      final first = good.first;
      final fill = b.path != null
          ? (Paint()..color = GroundPainter.pathColor[b.path]!.withValues(alpha: 0.6))
          : groundArt.terrainPaint(b.terrain ?? grid.ground.terrainAt(first.x, first.y), toned(light, GroundMat.plant));
      if (b.path == null) fill.color = fill.shader == null ? fill.color.withValues(alpha: 0.6) : const Color(0x99000000);
      canvas.drawPath(shape, fill);
      if (b.erasePath) canvas.drawPath(shape, Paint()..color = const Color(0x55FFFFFF));
      // raising: the walls it would get
      if (b.height == 1) {
        final wall = Paint()
          ..color = const Color(0xCCFFFFFF)
          ..strokeWidth = 1.5 / zoom;
        for (final p in good) {
          for (final (x, y) in [(p.x + 1, p.y + 1), (p.x + 1, p.y), (p.x, p.y + 1)]) {
            canvas.drawLine(gridToWorld(x.toDouble(), y.toDouble()), gridToWorld(x.toDouble(), y.toDouble()) - up, wall);
          }
        }
      }
      canvas.drawPath(shape, Paint()
        ..color = const Color(0xFFA6E3C2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 / zoom);
    }
    if (bad.isNotEmpty) {
      final shape = TerrainEdges.path(bad);
      canvas.drawPath(shape, Paint()..color = const Color(0x66F59AB5));
      canvas
        ..save()
        ..clipPath(shape);
      final box = shape.getBounds(), line = Paint()
        ..color = const Color(0xFFD9708F)
        ..strokeWidth = 2 / zoom;
      for (var x = box.left - box.height; x < box.right; x += 9) {
        canvas.drawLine(Offset(x, box.bottom), Offset(x + box.height, box.top), line);
      }
      canvas.restore();
      canvas.drawPath(shape, Paint()
        ..color = const Color(0xFFF59AB5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 / zoom);
    }
  }

  /// A small map of the cells around the finger, away from under it.
  void _drawLoupe(Canvas canvas) {
    final c = _hover;
    if (brush == null || c == null || !buildMode) return;
    final centre = Offset(52, size.y * 0.22);
    const r = 40.0, cw = 16.0, ch = 8.0;
    canvas.drawCircle(centre, r + 3, Paint()..color = const Color(0xF2FFF4E8));
    canvas
      ..save()
      ..clipPath(Path()..addOval(Rect.fromCircle(center: centre, radius: r)));
    for (var dy = -3; dy <= 3; dy++) {
      for (var dx = -3; dx <= 3; dx++) {
        final x = c.x + dx, y = c.y + dy, cell = grid.ground.at(x, y);
        final at = centre + Offset((dx - dy) * cw / 2, (dx + dy) * ch / 2 - ch * 0.5 * cell.elevation);
        final diamond = Path()..addPolygon([at + const Offset(0, -ch / 2), at + const Offset(cw / 2, 0), at + const Offset(0, ch / 2), at + const Offset(-cw / 2, 0)], true);
        canvas.drawPath(diamond, Paint()..color = !grid.isOpen(x, y) ? const Color(0xFFD9D4E8) : cell.path != null ? GroundPainter.pathColor[cell.path]! : GroundPainter.terrainColor[cell.terrain]!);
        if (dx.abs() <= brushSize ~/ 2 && dy.abs() <= brushSize ~/ 2) {
          canvas.drawPath(diamond, Paint()
            ..color = const Color(0xFF6E5C78)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4);
        }
      }
    }
    canvas.restore();
  }

  void _footprint(Canvas canvas, int x, int y, BuildingDef d, Color color) {
    for (var dy = 0; dy < d.h; dy++) {
      for (var dx = 0; dx < d.w; dx++) {
        final cx = x + dx, cy = y + dy;
        final bad = !IslandGrid.inBounds(cx, cy) || !grid.isOpen(cx, cy) ||
            (grid.occupantAt(cx, cy) != null && grid.occupantAt(cx, cy) != movingPlacement && color != const Color(0xFFFFE9A8)) ||
            (grid.ground.isOpenWater(cx, cy) && !d.onWater) ||
            grid.ground.heightAt(cx, cy) != grid.ground.heightAt(x, y);
        final c = bad ? const Color(0xFFF59AB5) : color;
        final path = _cellPath(cx, cy);
        canvas.drawPath(path, Paint()..color = c.withValues(alpha: 0.45));
        canvas.drawPath(
            path,
            Paint()
              ..color = c
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.2 / zoom);
        if (bad && color != const Color(0xFFFFE9A8)) _cross(canvas, cx, cy);
      }
    }
  }

  /// "Not here" as a shape too, not only as pink: a dark cross on the cell.
  void _cross(Canvas canvas, int x, int y) {
    final at = _cellPath(x, y).getBounds();
    final r = Rect.fromCenter(center: at.center, width: at.width * 0.36, height: at.height * 0.36);
    final line = Paint()
      ..color = const Color(0xFF5B2A44)
      ..strokeWidth = 3 / zoom
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(r.topLeft, r.bottomRight, line)
      ..drawLine(r.topRight, r.bottomLeft, line);
  }

  void _drawBubbles(Canvas canvas) {
    for (final a in actors) {
      final feetScreen = a.mode == CreatureMode.held && a.heldAt != null
          ? a.heldAt!
          : worldToScreen(feetOf(a));
      if (a.mode == CreatureMode.held && a.heldAt != null) {
        // the picked-up creature is drawn in screen space, under the finger
        canvas.save();
        canvas.translate(a.heldAt!.dx, a.heldAt!.dy);
        canvas.scale(zoom);
        canvas.translate(-feetOf(a).dx, -feetOf(a).dy);
        _drawCreature(canvas, a, light);
        canvas.restore();
      }
      final b = a.bubble;
      if (b == null) continue;
      final widest = math.min(170 * textScale, size.x - 36);
      final tp = _words.of((b, widest, textScale), () => TextPainter(
            text: TextSpan(text: b, style: const TextStyle(color: Lumi.ink, fontSize: 13, height: 1.3)),
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.linear(textScale),
            maxLines: 2,
            ellipsis: '…',
          )..layout(maxWidth: widest));
      final top = feetScreen - Offset(0, 76 * zoom + 16 + tp.height);
      // the whole bubble stays on the screen, the tail points at the friend
      final wide = tp.width + 20;
      final cx = top.dx.clamp(math.min(wide / 2 + 8, size.x / 2), math.max(size.x - wide / 2 - 8, size.x / 2)).toDouble();
      final r = Rect.fromCenter(center: Offset(cx, top.dy), width: wide, height: tp.height + 12);
      final tail = feetScreen.dx.clamp(r.left + 14, r.right - 14).toDouble();
      final fade = a.bubbleT < 0.4 ? a.bubbleT / 0.4 : 1.0;
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(14)),
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.93 * fade));
      canvas.drawPath(
          Path()
            ..moveTo(tail - 6, r.bottom)
            ..lineTo(tail, r.bottom + 7)
            ..lineTo(tail + 6, r.bottom),
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.93 * fade));
      tp.paint(canvas, r.topLeft + const Offset(10, 6));
    }
  }

  @override
  void onRemove() {
    _shaders.clear();
    _words.dispose();
    _bloom.clear();
    snowFall.dispose();
    _strings.dispose();
    _cloudShadows.dispose();
    _cloudNoise?.dispose();
    groundArt.dispose();
    scenery.dispose();
    textures.dispose();
    super.onRemove();
  }
}
