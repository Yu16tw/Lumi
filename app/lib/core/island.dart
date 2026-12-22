import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:sqflite/sqflite.dart';

import 'db.dart';
import 'economy/rules.dart' show bandOf, bandOpen, PriceBand, rebalancedPrice;
import 'ground.dart';

export 'ground.dart';

/// 雲海空島: a 48 x 48 isometric grid split into 4 x 4 zones of 12 x 12.
/// The centre 2 x 2 zones are open from the start; the outer ring and the
/// four secret corners are bought with starlight, one adjacent zone at a time.
const kGrid = kIslandSize;
const kZoneCells = 12;
const kZonesPerSide = 4;

enum ZoneTier { start, outer, corner }

String zoneId(int zx, int zy) => 'zone_${zx}_$zy';
String zoneOfCell(int x, int y) => zoneId(x ~/ kZoneCells, y ~/ kZoneCells);

({int zx, int zy}) zoneXY(String id) {
  final p = id.split('_');
  return (zx: int.parse(p[1]), zy: int.parse(p[2]));
}

ZoneTier zoneTier(String id) {
  final z = zoneXY(id);
  final edgeX = z.zx == 0 || z.zx == kZonesPerSide - 1;
  final edgeY = z.zy == 0 || z.zy == kZonesPerSide - 1;
  if (edgeX && edgeY) return ZoneTier.corner;
  if (edgeX || edgeY) return ZoneTier.outer;
  return ZoneTier.start;
}

/// Starlight price per zone since v1.4.0 (the island earns starlight now):
/// outer ring 300-650, secret corners 1000-1600. Open zones stay open.
const zoneCosts = <String, int>{
  'zone_0_1': 300, 'zone_0_2': 360, 'zone_1_0': 420, 'zone_2_0': 520,
  'zone_3_1': 650, 'zone_3_2': 460, 'zone_1_3': 380, 'zone_2_3': 560,
  'zone_0_0': 1000, 'zone_0_3': 1200, 'zone_3_0': 1400, 'zone_3_3': 1600,
};

const zoneNames = <String, String>{
  'zone_1_1': '學院中庭', 'zone_1_2': '星光廣場', 'zone_2_1': '花園小徑', 'zone_2_2': '毛球草地',
  'zone_0_1': '花語坡', 'zone_0_2': '睡蓮灣', 'zone_1_0': '鐘聲步道', 'zone_2_0': '櫻雲小丘',
  'zone_3_1': '望星崖', 'zone_3_2': '雲泉谷', 'zone_1_3': '樂音草原', 'zone_2_3': '風車原野',
  'zone_0_0': '晨霧林間', 'zone_0_3': '晨露秘境', 'zone_3_0': '星願高台', 'zone_3_3': '極光花園',
};

Iterable<String> allZones() sync* {
  for (var zy = 0; zy < kZonesPerSide; zy++) {
    for (var zx = 0; zx < kZonesPerSide; zx++) {
      yield zoneId(zx, zy);
    }
  }
}

/// Edge-sharing neighbours (a corner touches two outer zones).
List<String> zoneNeighbours(String id) {
  final z = zoneXY(id);
  return [
    for (final d in const [(1, 0), (-1, 0), (0, 1), (0, -1)])
      if (z.zx + d.$1 >= 0 && z.zx + d.$1 < kZonesPerSide && z.zy + d.$2 >= 0 && z.zy + d.$2 < kZonesPerSide)
        zoneId(z.zx + d.$1, z.zy + d.$2),
  ];
}

bool canUnlockZone(String id, Set<String> unlocked) =>
    !unlocked.contains(id) && zoneCosts.containsKey(id) && zoneNeighbours(id).any(unlocked.contains);

// ---------------------------------------------------------------- buildings

/// Size of the whole collection.
const kBuildingCount = 100;

class BuildingDef {
  final String id, nameZh, category, categoryZh, baseMesh, unlockZone, palette, accent;

  /// One of the twelve theme series (core/themes.dart).
  final String series;
  final int w, h, res, cost, frames, fps;
  final bool hasEmissive, walkable, interactive;
  final String? emissiveColor, pose;
  final List<String> fx;

  const BuildingDef({
    required this.id,
    required this.nameZh,
    required this.category,
    this.categoryZh = '',
    this.series = 'academy',
    this.baseMesh = '',
    this.unlockZone = 'starter',
    this.palette = 'cream',
    this.accent = '',
    this.w = 1,
    this.h = 1,
    this.res = 512,
    this.cost = 20,
    this.frames = 12,
    this.fps = 12,
    this.hasEmissive = false,
    this.walkable = false,
    this.interactive = false,
    this.emissiveColor,
    this.pose,
    this.fx = const [],
  });

  factory BuildingDef.fromJson(Map<String, dynamic> j) => BuildingDef(
        id: j['id'] as String,
        nameZh: j['name_zh'] as String,
        category: j['category'] as String,
        categoryZh: (j['category_zh'] as String?) ?? '',
        series: (j['theme_series'] as String?) ?? 'academy',
        baseMesh: (j['base_mesh'] as String?) ?? '',
        unlockZone: (j['unlock_zone'] as String?) ?? 'starter',
        palette: (j['palette_variant'] as String?) ?? 'cream',
        accent: (j['accent_prop'] as String?) ?? '',
        w: (j['footprint_w'] as num).toInt(),
        h: (j['footprint_h'] as num).toInt(),
        res: (j['resolution_px'] as num).toInt(),
        cost: rebalancedPrice(j['id'] as String, (j['footprint_w'] as num).toInt(), (j['starlight_cost'] as num).toInt()),
        frames: (j['frame_count'] as num).toInt(),
        fps: (j['fps'] as num).toInt(),
        hasEmissive: j['has_emissive'] == true,
        walkable: j['is_walkable'] == true,
        interactive: j['supports_interaction'] == true,
        emissiveColor: j['emissive_color'] as String?,
        pose: j['interaction_pose'] as String?,
        fx: ((j['fx_layers'] as List?) ?? const []).cast<String>(),
      );

  /// Water features and bridges may stand in shallow water, houses may not.
  bool get onWater => category == 'water' || const {'cloud_bridge', 'wooden_boardwalk', 'stepping_stones', 'mini_lighthouse'}.contains(id);

  /// Granted by unlocking a zone rather than bought in the shop.
  bool get isZoneReward => unlockZone != 'starter';
  String framePath(int i) => 'assets/world/buildings/$id/base_${i.toString().padLeft(2, '0')}.webp';
  String emitPath(int i) => 'assets/world/buildings/$id/emit_${i.toString().padLeft(2, '0')}.webp';
}

class BuildingCatalog {
  BuildingCatalog(this.defs) : byId = {for (final d in defs) d.id: d};
  final List<BuildingDef> defs;
  final Map<String, BuildingDef> byId;
  Map<String, String> zoneGrants = const {};

  static BuildingCatalog parse(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    final defs = (m['buildings'] as List).cast<Map<String, dynamic>>().map(BuildingDef.fromJson).toList();
    return BuildingCatalog(defs)..zoneGrants = ((m['zone_grants'] as Map?) ?? const {}).cast<String, String>();
  }

  BuildingDef? operator [](String id) => byId[id];
}

class Placement {
  final int id;
  final String defId;
  final int x, y;
  final bool flipped;
  final int placedAt;

  /// Lv.1-5, and when it was last harvested (v1.4.0).
  final int level;
  final int? collectedAt;
  const Placement({required this.id, required this.defId, required this.x, required this.y,
      this.flipped = false, this.placedAt = 0, this.level = 1, this.collectedAt});

  factory Placement.fromRow(Map<String, Object?> r) => Placement(
        id: r['id'] as int,
        defId: r['building_def_id'] as String,
        x: r['grid_x'] as int,
        y: r['grid_y'] as int,
        flipped: (r['is_flipped'] as int? ?? 0) == 1,
        placedAt: (r['placed_at'] as int?) ?? 0,
        level: (r['level'] as int?) ?? 1,
        collectedAt: r['last_collected_at'] as int?,
      );

  Placement withLevel(int l) =>
      Placement(id: id, defId: defId, x: x, y: y, flipped: flipped, placedAt: placedAt, level: l, collectedAt: collectedAt);

  Placement moved(int nx, int ny, {bool? flip}) =>
      Placement(id: id, defId: defId, x: nx, y: ny, flipped: flip ?? flipped, placedAt: placedAt, level: level, collectedAt: collectedAt);
}

enum PlaceProblem { none, outOfBounds, cloud, overlap, notOwned, water, uneven }

const placeProblemText = <PlaceProblem, String>{
  PlaceProblem.none: '',
  PlaceProblem.outOfBounds: '超出空島範圍了',
  PlaceProblem.cloud: '這裡還被雲海覆蓋，先解鎖區域吧',
  PlaceProblem.overlap: '和其他建築重疊了',
  PlaceProblem.notOwned: '收藏裡沒有可以擺的這棟建築',
  PlaceProblem.water: '這棟建築不能放在水上',
  PlaceProblem.uneven: '這裡高低不平，要放在同一個高度上',
};

/// How much of the low cell the steps to a terrace take up.
const kStairDepth = 0.55;

/// Pure occupancy model of the island; no Flutter, no database. The game and
/// the repository both use it, and island_grid_test covers it.
class IslandGrid {
  IslandGrid({required this.catalog, required Set<String> unlocked, List<Placement> placements = const [], IslandGround? ground})
      : unlocked = {...unlocked}, ground = ground ?? IslandGround() {
    for (final p in placements) {
      add(p);
    }
  }

  final BuildingCatalog catalog;
  final Set<String> unlocked;
  final IslandGround ground;
  final Map<int, Placement> placements = {};
  final Map<int, int> _cells = {}; // cell index -> placement id

  /// Counts every building that comes, goes or moves.
  int changes = 0;

  static int cellIndex(int x, int y) => y * kGrid + x;
  static bool inBounds(int x, int y) => x >= 0 && y >= 0 && x < kGrid && y < kGrid;

  bool isOpen(int x, int y) => inBounds(x, y) && unlocked.contains(zoneOfCell(x, y));
  int? occupantAt(int x, int y) => _cells[cellIndex(x, y)];

  Iterable<math.Point<int>> footprint(BuildingDef d, int x, int y) sync* {
    for (var dy = 0; dy < d.h; dy++) {
      for (var dx = 0; dx < d.w; dx++) {
        yield math.Point(x + dx, y + dy);
      }
    }
  }

  /// Checks a placement: inside 0..47, on open (unlocked) ground, not on top of
  /// another building. Walkable pieces (paths, arches) still can't overlap.
  PlaceProblem check(BuildingDef d, int x, int y, {int? ignoreId}) {
    for (final c in footprint(d, x, y)) {
      if (!inBounds(c.x, c.y)) return PlaceProblem.outOfBounds;
    }
    for (final c in footprint(d, x, y)) {
      if (!isOpen(c.x, c.y)) return PlaceProblem.cloud;
    }
    for (final c in footprint(d, x, y)) {
      final o = occupantAt(c.x, c.y);
      if (o != null && o != ignoreId) return PlaceProblem.overlap;
    }
    final level = ground.heightAt(x, y);
    for (final c in footprint(d, x, y)) {
      if (ground.isOpenWater(c.x, c.y) && !d.onWater) return PlaceProblem.water;
      if (ground.heightAt(c.x, c.y) != level) return PlaceProblem.uneven;
    }
    return PlaceProblem.none;
  }

  void add(Placement p) {
    final d = catalog[p.defId];
    if (d == null) return;
    placements[p.id] = p;
    changes++;
    for (final c in footprint(d, p.x, p.y)) {
      _cells[cellIndex(c.x, c.y)] = p.id;
    }
    _stairs = null;
  }

  void remove(int id) {
    final p = placements.remove(id);
    if (p == null) return;
    changes++;
    _cells.removeWhere((_, v) => v == id);
    _stairs = null;
  }

  int placedCount(String defId) => placements.values.where((p) => p.defId == defId).length;

  // ---------------------------------------------------------------- stairs

  Set<int>? _stairs;
  int _stairsOf = -1;

  static int _edge(int x, int y, int side) => cellIndex(x, y) * 4 + side;

  /// Steps that lead from the low cell (x, y) up to its neighbour on [side].
  bool stairAt(int x, int y, int side) => stairs.contains(_edge(x, y, side));

  /// All stairs, as `low cell * 4 + side of the high neighbour`. Where a path
  /// crosses the edge of a terrace there are stairs; every other straight stretch
  /// of the edge gets one flight in its middle, so no terrace is out of reach.
  Set<int> get stairs {
    final done = _stairs;
    if (done != null && _stairsOf == ground.revision) return done;
    bool free(int x, int y) {
      if (!isOpen(x, y) || ground.isWater(x, y)) return false;
      final o = occupantAt(x, y);
      return o == null || (catalog[placements[o]!.defId]?.walkable ?? false);
    }

    final edges = <int, List<math.Point<int>>>{for (var s = 0; s < 4; s++) s: []};
    for (final e in ground.cells.entries) {
      if (e.value.elevation == 0) continue;
      final hx = e.key % kGrid, hy = e.key ~/ kGrid;
      for (var s = 0; s < 4; s++) {
        // side s of the low cell faces the high one
        final lx = hx - kSides[s].$1, ly = hy - kSides[s].$2;
        if (!inBounds(lx, ly) || ground.heightAt(lx, ly) != 0 || !free(lx, ly) || !free(hx, hy)) continue;
        edges[s]!.add(math.Point(lx, ly));
      }
    }
    final out = <int>{};
    for (var s = 0; s < 4; s++) {
      final alongX = s.isOdd; // edges towards +y / -y run along x
      final cells = edges[s]!..sort((a, b) => alongX ? (a.y != b.y ? a.y - b.y : a.x - b.x) : (a.x != b.x ? a.x - b.x : a.y - b.y));
      var i = 0;
      while (i < cells.length) {
        var j = i;
        while (j + 1 < cells.length &&
            (alongX ? cells[j + 1].y == cells[i].y && cells[j + 1].x == cells[j].x + 1 : cells[j + 1].x == cells[i].x && cells[j + 1].y == cells[j].y + 1)) {
          j++;
        }
        final run = cells.sublist(i, j + 1);
        final paths = run.where((c) => ground.pathAt(c.x, c.y) != null && ground.pathAt(c.x + kSides[s].$1, c.y + kSides[s].$2) != null);
        for (final c in paths.isNotEmpty ? paths : [run[run.length ~/ 2]]) {
          out.add(_edge(c.x, c.y, s));
        }
        i = j + 1;
      }
    }
    _stairsOf = ground.revision;
    return _stairs = out;
  }

  /// One step of a walking friend; floating friends do not care about edges.
  bool canStep(math.Point<int> a, math.Point<int> b, {bool floating = false}) {
    if (floating) return true;
    final ha = ground.heightAt(a.x, a.y), hb = ground.heightAt(b.x, b.y);
    if (ha == hb) return true;
    final low = ha < hb ? a : b, high = ha < hb ? b : a;
    for (var s = 0; s < 4; s++) {
      if (low.x + kSides[s].$1 == high.x && low.y + kSides[s].$2 == high.y) return stairAt(low.x, low.y, s);
    }
    return false;
  }

  /// Height of the ground (0-1) under a point: on stairs it rises gradually over
  /// the half of the low cell next to the terrace.
  double heightUnder(double x, double y) {
    final cx = x.floor(), cy = y.floor();
    if (ground.heightAt(cx, cy) == 1) return 1;
    var h = 0.0;
    for (var s = 0; s < 4; s++) {
      if (!stairAt(cx, cy, s)) continue;
      final gap = switch (s) { 0 => cx + 1 - x, 1 => cy + 1 - y, 2 => x - cx, _ => y - cy };
      final off = s.isEven ? (y - cy - 0.5).abs() : (x - cx - 0.5).abs();
      if (gap < kStairDepth && off < 0.45) h = math.max(h, 1 - gap / kStairDepth);
    }
    return h;
  }

  /// Whether the editor may change a cell like this, and why not.
  GroundProblem checkGround(int x, int y, GroundCell next) {
    if (!isOpen(x, y)) return GroundProblem.outside;
    final was = ground.at(x, y);
    final o = occupantAt(x, y), d = o == null ? null : catalog[placements[o]!.defId];
    if (d != null && next.elevation != was.elevation) return GroundProblem.building;
    if (next.terrain == Terrain.water) {
      if (next.elevation != 0) return GroundProblem.waterHigh;
      if (next.path != null && !next.path!.bridge) return GroundProblem.waterPath;
      if (next.path == null && d != null && !d.onWater) return GroundProblem.waterBuilding;
    }
    return GroundProblem.none;
  }

  void setGround(int x, int y, GroundCell c) => ground.set(x, y, c);

  // ---------------------------------------------------------------- walking

  /// Cells a creature may stand on: open, dry, and empty or walkable.
  bool standable(int x, int y, {bool floating = false}) {
    if (!isOpen(x, y)) return false;
    if (!floating && ground.isOpenWater(x, y) && !(occupantAt(x, y) != null && catalog[placements[occupantAt(x, y)]!.defId]!.walkable)) return false;
    final o = occupantAt(x, y);
    if (o == null) return true;
    final d = catalog[placements[o]!.defId];
    return d?.walkable ?? false;
  }

  /// Nearest standable cell (breadth-first), used when a building lands on a
  /// creature: it hops aside instead of being buried.
  math.Point<int>? nearestFree(int x, int y, {Set<int> reserved = const {}, bool floating = false}) {
    final seen = <int>{cellIndex(x, y)};
    final q = Queue<math.Point<int>>()..add(math.Point(x, y));
    while (q.isNotEmpty) {
      final c = q.removeFirst();
      if (standable(c.x, c.y, floating: floating) && !reserved.contains(cellIndex(c.x, c.y))) return c;
      for (final d in const [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)]) {
        final n = math.Point(c.x + d.$1, c.y + d.$2);
        if (!inBounds(n.x, n.y) || !seen.add(cellIndex(n.x, n.y))) continue;
        q.add(n);
      }
    }
    return null;
  }

  /// Like strolling on it: paths are pleasant, steps are a little work.
  int stepCost(math.Point<int> a, math.Point<int> b, {bool floating = false}) {
    if (floating) return 4;
    final o = occupantAt(b.x, b.y);
    final onPath = ground.pathAt(b.x, b.y) != null || (o != null && catalog[placements[o]!.defId]?.category == 'paths');
    final up = ground.heightAt(a.x, a.y) != ground.heightAt(b.x, b.y);
    return (onPath ? 2 : 5) + (up ? 3 : 0);
  }

  /// Way of a walking creature: 4 neighbours, standable cells, terraces only over
  /// their stairs, and along paths where there are any.
  List<math.Point<int>> path(math.Point<int> from, math.Point<int> to, {int limit = 4000, bool floating = false}) {
    if (!standable(to.x, to.y, floating: floating)) return const [];
    int h(math.Point<int> p) => ((p.x - to.x).abs() + (p.y - to.y).abs()) * 2;
    final open = PriorityQueue<(int, math.Point<int>)>((a, b) => a.$1.compareTo(b.$1))..add((h(from), from));
    final came = <int, math.Point<int>>{};
    final g = <int, int>{cellIndex(from.x, from.y): 0};
    var steps = 0;
    while (open.isNotEmpty && steps++ < limit) {
      final cur = open.removeFirst().$2;
      if (cur == to) {
        final out = <math.Point<int>>[cur];
        var k = cellIndex(cur.x, cur.y);
        while (came.containsKey(k)) {
          final p = came[k]!;
          out.add(p);
          k = cellIndex(p.x, p.y);
        }
        return out.reversed.toList();
      }
      for (final d in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final n = math.Point(cur.x + d.$1, cur.y + d.$2);
        if (!standable(n.x, n.y, floating: floating) || !canStep(cur, n, floating: floating)) continue;
        final ng = g[cellIndex(cur.x, cur.y)]! + stepCost(cur, n, floating: floating);
        final key = cellIndex(n.x, n.y);
        if (ng < (g[key] ?? 1 << 30)) {
          g[key] = ng;
          came[key] = cur;
          open.add((ng + h(n), n));
        }
      }
    }
    return const [];
  }
}

// ---------------------------------------------------------------- persistence

class InsufficientStarlight implements Exception {
  final int needed, balance;
  InsufficientStarlight(this.needed, this.balance);
  int get shortfall => needed - balance;
  @override
  String toString() => '還差 $shortfall 星光';
}

class IslandError implements Exception {
  final String message;
  IslandError(this.message);
  @override
  String toString() => message;
}

class CreatureState {
  final String id;
  final int x, y;
  final String state;
  final int interactCountToday;
  final int? lastInteractedAt;
  const CreatureState(this.id, this.x, this.y, this.state, this.interactCountToday, this.lastInteractedAt);
  factory CreatureState.fromRow(Map<String, Object?> r) => CreatureState(r['creature_id'] as String,
      r['grid_x'] as int, r['grid_y'] as int, r['state'] as String, r['interact_count_today'] as int,
      r['last_interacted_at'] as int?);
}

class IslandSnapshot {
  final Set<String> unlocked;
  final String companion;
  final double camX, camY, zoom;
  final Map<String, int> inventory;
  final List<Placement> placements;
  final Map<String, CreatureState> creatures;
  final int starlight;
  final IslandGround? ground;

  /// Path styles that may be laid.
  final Set<PathStyle> styles;

  /// The opening square: waiting for a new game, done, or only offered.
  final int starter;
  const IslandSnapshot(this.unlocked, this.companion, this.camX, this.camY, this.zoom, this.inventory,
      this.placements, this.creatures, this.starlight, {this.ground, this.styles = const {PathStyle.stone}, this.starter = kStarterNever});
}

/// Pet / snack / play: a little friendship each, at most this many times per
/// creature per day. Nothing is ever lost by not playing.
const kDailyBondFromPlay = 3;

/// All island writes. Starlight is never stored as a balance that could go
/// negative: balance = earned stardust - spent, and spending checks first
/// inside the same transaction.
class IslandRepo {
  IslandRepo(this.db, this.catalog, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final Database db;
  final BuildingCatalog catalog;
  final DateTime Function() clock;

  static Future<int> starlightOf(DatabaseExecutor db) async {
    final earned =
        Sqflite.firstIntValue(await db.rawQuery('SELECT value FROM progress WHERE key = ?', ['stardust'])) ?? 0;
    final spent =
        Sqflite.firstIntValue(await db.rawQuery('SELECT value FROM progress WHERE key = ?', ['starlight_spent'])) ??
            0;
    // v1.4.0: starlight from the island is counted apart from the stardust that
    // real-life reminders earn, so achievements keep their meaning.
    final island =
        Sqflite.firstIntValue(await db.rawQuery('SELECT value FROM progress WHERE key = ?', ['starlight_island'])) ?? 0;
    return math.max(0, earned + island - spent);
  }

  /// Adds starlight earned on the island (harvests, orders, finds, letters).
  static Future<void> earn(DatabaseExecutor txn, int amount) async {
    if (amount <= 0) return;
    await txn.execute('INSERT OR IGNORE INTO progress(key, value) VALUES(?, 0)', ['starlight_island']);
    await txn.execute('UPDATE progress SET value = value + ? WHERE key = ?', [amount, 'starlight_island']);
  }

  static Future<void> _spend(DatabaseExecutor txn, int cost) async {
    final bal = await starlightOf(txn);
    if (bal < cost) throw InsufficientStarlight(cost, bal);
    // No UPSERT: Android 7 ships SQLite 3.9, which predates ON CONFLICT DO UPDATE.
    await txn.execute('INSERT OR IGNORE INTO progress(key, value) VALUES(?, 0)', ['starlight_spent']);
    await txn.execute('UPDATE progress SET value = value + ? WHERE key = ?', [cost, 'starlight_spent']);
  }

  Future<IslandSnapshot> load() async {
    await backfillV4(db); // also repairs a hand-edited database
    // buildings from before the theme series get theirs
    for (final r in await db.query('island_placements', distinct: true, columns: ['building_def_id'], where: 'theme_series IS NULL')) {
      final d = catalog[r['building_def_id'] as String];
      if (d != null) await db.update('island_placements', {'theme_series': d.series}, where: 'theme_series IS NULL AND building_def_id = ?', whereArgs: [d.id]);
    }
    final st = (await db.query('island_state', where: 'id = ?', whereArgs: [1])).first;
    final unlocked = {...(jsonDecode(st['unlocked_zones_json'] as String) as List).cast<String>(), ...kStartZones};
    final inv = {
      for (final r in await db.query('island_inventory')) r['building_def_id'] as String: r['owned_count'] as int,
    };
    final pl = (await db.query('island_placements', orderBy: 'id')).map(Placement.fromRow).toList();
    final cr = {
      for (final r in await db.query('creature_states')) r['creature_id'] as String: CreatureState.fromRow(r),
    };
    return IslandSnapshot(unlocked, st['active_companion_id'] as String, (st['camera_x'] as num).toDouble(),
        (st['camera_y'] as num).toDouble(), (st['camera_zoom'] as num).toDouble(), inv, pl, cr, await starlightOf(db),
        ground: await IslandGround.load(db), styles: await stylesIn(db), starter: (st['starter_layout_applied'] as int?) ?? kStarterNever);
  }

  // ---------------------------------------------------------------- ground

  static Future<Set<PathStyle>> stylesIn(DatabaseExecutor db) async => {
        PathStyle.stone,
        for (final p in PathStyle.values) if (p.price == 0) p,
        for (final r in await db.query('island_styles')) ?PathStyle.of(r['style_id'] as String?),
      };

  /// Buys a path style once; laying it is free from then on.
  Future<void> buyStyle(PathStyle p) => db.transaction((txn) async {
        if ((await stylesIn(txn)).contains(p)) return;
        await _spend(txn, p.price);
        await txn.insert('island_styles', {'style_id': p.id, 'unlocked_at': _now});
      });

  /// Stores a stroke of the ground editor. Every cell is checked again against
  /// what is really in the database; the stroke is written as a whole or not at all.
  Future<void> paint(Map<int, GroundCell> stroke) => db.transaction((txn) async {
        if (stroke.isEmpty) return;
        final grid = await gridIn(txn), styles = await stylesIn(txn);
        for (final e in stroke.entries) {
          final x = e.key % kGrid, y = e.key ~/ kGrid;
          final pb = grid.checkGround(x, y, e.value);
          if (pb != GroundProblem.none) throw IslandError(groundProblemText[pb]!);
          final p = e.value.path;
          if (p != null && !styles.contains(p) && grid.ground.pathAt(x, y) != p) throw IslandError('還沒有「${p.nameZh}」');
        }
        for (final e in stroke.entries) {
          grid.ground.set(e.key % kGrid, e.key ~/ kGrid, e.value);
        }
        await grid.ground.save(txn, _now, only: stroke.keys);
      });

  Future<Set<String>> _unlocked(DatabaseExecutor txn) => unlockedZonesIn(txn);

  static Future<Set<String>> unlockedZonesIn(DatabaseExecutor txn) async {
    final r = await txn.query('island_state', columns: ['unlocked_zones_json'], where: 'id = ?', whereArgs: [1]);
    return {if (r.isNotEmpty) ...(jsonDecode(r.first['unlocked_zones_json'] as String) as List).cast<String>(), ...kStartZones};
  }

  /// Unlocks a zone and grants its building. Returns the granted building id.
  Future<String?> unlockZone(String zone) => db.transaction((txn) async {
        final unlocked = await _unlocked(txn);
        if (unlocked.contains(zone)) throw IslandError('這個區域已經解鎖了');
        if (!canUnlockZone(zone, unlocked)) throw IslandError('要先解鎖旁邊的區域，雲海才會散開');
        await _spend(txn, zoneCosts[zone]!);
        final next = [...unlocked, zone]..sort();
        await txn.update('island_state', {'unlocked_zones_json': jsonEncode(next), 'updated_at': _now},
            where: 'id = ?', whereArgs: [1]);
        final grant = catalog.zoneGrants[zone];
        if (grant != null) await _addInventory(txn, grant, 1);
        return grant;
      });

  int get _now => clock().millisecondsSinceEpoch;

  Future<void> _addInventory(DatabaseExecutor txn, String defId, int n) async {
    await txn.execute('INSERT OR IGNORE INTO island_inventory(building_def_id, owned_count, unlocked_at) VALUES(?, 0, ?)',
        [defId, _now]);
    await txn.execute(
        'UPDATE island_inventory SET owned_count = owned_count + ? WHERE building_def_id = ?', [n, defId]);
  }

  /// Buys one more of a building into the collection.
  Future<void> buy(String defId) => db.transaction((txn) async {
        final d = catalog[defId];
        if (d == null) throw IslandError('找不到這棟建築');
        if (d.isZoneReward) {
          final unlocked = await _unlocked(txn);
          if (!unlocked.contains(d.unlockZone)) throw IslandError('解鎖「${zoneNames[d.unlockZone]}」後才能取得');
        }
        final band = bandOf(d.id, d.w);
        if (!bandOpen(band, await _unlocked(txn))) {
          throw IslandError(band == PriceBand.legend ? '解鎖任一處四角秘境後才能取得' : '解鎖任一塊外環雲海後才能取得');
        }
        await _spend(txn, d.cost);
        await _addInventory(txn, defId, 1);
      });

  Future<int> _owned(DatabaseExecutor txn, String defId) async =>
      Sqflite.firstIntValue(await txn
          .rawQuery('SELECT owned_count FROM island_inventory WHERE building_def_id = ?', [defId])) ??
      0;

  Future<int> _placed(DatabaseExecutor txn, String defId) async =>
      Sqflite.firstIntValue(
          await txn.rawQuery('SELECT COUNT(*) FROM island_placements WHERE building_def_id = ?', [defId])) ??
      0;

  /// Places an owned building. The grid check runs on the stored placements
  /// inside the transaction, so two quick taps can never stack buildings.
  Future<Placement> place(String defId, int x, int y, {bool flipped = false}) => db.transaction((txn) async {
        final d = catalog[defId];
        if (d == null) throw IslandError('找不到這棟建築');
        if (await _owned(txn, defId) - await _placed(txn, defId) <= 0) {
          throw IslandError(placeProblemText[PlaceProblem.notOwned]!);
        }
        final grid = await _grid(txn);
        final pb = grid.check(d, x, y);
        if (pb != PlaceProblem.none) throw IslandError(placeProblemText[pb]!);
        final now = _now;
        // An upgraded building that was put away comes back with its level.
        final kept = await txn.query('stored_levels', where: 'building_def_id = ?', whereArgs: [defId], orderBy: 'level DESC', limit: 1);
        final level = kept.isEmpty ? 1 : kept.first['level'] as int;
        if (kept.isNotEmpty) await txn.delete('stored_levels', where: 'id = ?', whereArgs: [kept.first['id']]);
        final id = await txn.insert('island_placements', {
          'building_def_id': defId, 'grid_x': x, 'grid_y': y, 'is_flipped': flipped ? 1 : 0, 'placed_at': now, //
          'level': level, 'last_collected_at': now, 'theme_series': d.series,
        });
        return Placement(id: id, defId: defId, x: x, y: y, flipped: flipped, placedAt: now, level: level, collectedAt: now);
      });

  Future<IslandGrid> _grid(DatabaseExecutor txn) => gridIn(txn);

  /// The island as it is stored: zones, ground and buildings.
  Future<IslandGrid> gridIn(DatabaseExecutor txn) async => IslandGrid(
      catalog: catalog,
      unlocked: await _unlocked(txn),
      ground: await IslandGround.load(txn),
      placements: (await txn.query('island_placements')).map(Placement.fromRow).toList());

  /// Lossless move: the same placement row, new cell (and optional flip).
  Future<void> move(int placementId, int x, int y, {bool? flipped}) => db.transaction((txn) async {
        final r = await txn.query('island_placements', where: 'id = ?', whereArgs: [placementId]);
        if (r.isEmpty) throw IslandError('找不到這棟建築');
        final p = Placement.fromRow(r.first);
        final grid = await _grid(txn);
        final pb = grid.check(catalog[p.defId]!, x, y, ignoreId: placementId);
        if (pb != PlaceProblem.none) throw IslandError(placeProblemText[pb]!);
        await txn.update('island_placements',
            {'grid_x': x, 'grid_y': y, if (flipped != null) 'is_flipped': flipped ? 1 : 0},
            where: 'id = ?', whereArgs: [placementId]);
      });

  /// Back into the collection (ownership and level are kept, nothing is lost).
  Future<void> store(int placementId) => db.transaction((txn) async {
        final r = await txn.query('island_placements', where: 'id = ?', whereArgs: [placementId]);
        if (r.isEmpty) return;
        final p = Placement.fromRow(r.first);
        if (p.level > 1) await txn.insert('stored_levels', {'building_def_id': p.defId, 'level': p.level});
        await txn.delete('island_placements', where: 'id = ?', whereArgs: [placementId]);
      });

  Future<void> saveCamera(double x, double y, double zoom) => db.update(
      'island_state', {'camera_x': x, 'camera_y': y, 'camera_zoom': zoom, 'updated_at': _now},
      where: 'id = ?', whereArgs: [1]);

  Future<void> setCompanion(String id) =>
      db.update('island_state', {'active_companion_id': id, 'updated_at': _now}, where: 'id = ?', whereArgs: [1]);

  Future<void> moveCreature(String id, int x, int y, {String state = 'idle'}) => db.update(
      'creature_states', {'grid_x': x, 'grid_y': y, 'state': state},
      where: 'creature_id = ?', whereArgs: [id]);

  /// Pet, snack, follow, place-on-building: counts the interaction and, for the
  /// first few each day, adds one friendship point. Returns true if it did.
  Future<bool> interact(String id) => db.transaction((txn) async {
        final r = await txn.query('creature_states', where: 'creature_id = ?', whereArgs: [id]);
        if (r.isEmpty) return false;
        final cs = CreatureState.fromRow(r.first);
        final now = clock();
        final sameDay = cs.lastInteractedAt != null &&
            _sameDay(DateTime.fromMillisecondsSinceEpoch(cs.lastInteractedAt!), now);
        final count = sameDay ? cs.interactCountToday + 1 : 1;
        await txn.update('creature_states', {'interact_count_today': count, 'last_interacted_at': now.millisecondsSinceEpoch},
            where: 'creature_id = ?', whereArgs: [id]);
        if (count > kDailyBondFromPlay) return false;
        await txn.execute('INSERT OR IGNORE INTO creature_bonds(creature, affinity, updated_at) VALUES(?, 0, ?)',
            [id, now.millisecondsSinceEpoch]);
        await txn.execute('UPDATE creature_bonds SET affinity = affinity + 1, updated_at = ? WHERE creature = ?',
            [now.millisecondsSinceEpoch, id]);
        return true;
      });

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}
