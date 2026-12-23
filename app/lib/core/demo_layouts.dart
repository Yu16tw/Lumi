// Little example neighbourhoods, and the frames that collecting brings.
//
// A demo is only a suggestion: previewing it changes nothing, building it moves
// or places what the player already owns, all in one transaction, and the layout
// of before goes into the undo slot of the blueprints.

import 'festival.dart';
import 'dart:ui' show Color;
import 'bonds.dart';
import 'economy/rules.dart' show friendSpecs;
import '../widgets/res_ui.dart' show friendColors;
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import 'blueprints.dart';
import 'island.dart';
import 'themes.dart';

/// Side of the square a demo is drawn in.
const kDemoSide = 8;

class DemoLayout {
  final String id, name, blurb, terrainTip;
  final ThemeSeries series;

  /// (building, x, y) inside the demo's square.
  final List<(String, int, int)> items;
  final List<(int, int)> path, raised;
  final PathStyle style;
  const DemoLayout({required this.id, required this.name, required this.blurb, required this.terrainTip, required this.series, //
      required this.items, this.path = const [], this.raised = const [], this.style = PathStyle.stone});

  Map<String, int> get wanted {
    final out = <String, int>{};
    for (final (id, _, _) in items) {
      out[id] = (out[id] ?? 0) + 1;
    }
    return out;
  }
}

const demoLayouts = <DemoLayout>[
  DemoLayout(
    id: 'snow_corner',
    name: '冬季雪境角落',
    blurb: '水晶燈圍著一顆極光球，晚上整個角落泛著藍白色的光。',
    terrainTip: '平坦的草地或雪地都可以',
    series: ThemeSeries.winter,
    style: PathStyle.snowPine,
    items: [('aurora_orb', 3, 2), ('crystal_lamp', 1, 1), ('crystal_lamp', 5, 1), ('crystal_path', 3, 4), ('crystal_path', 3, 5)],
    path: [(1, 4), (2, 4), (4, 4), (5, 4), (3, 6), (3, 7)],
  ),
  DemoLayout(
    id: 'star_cliff',
    name: '星辰觀測崖',
    blurb: '觀測儀器站在高一層的臺地上，石板路從下面慢慢走上去。',
    terrainTip: '靠近雲海邊緣最有感覺；後排會墊高一層',
    series: ThemeSeries.stargazing,
    items: [('orrery', 1, 1), ('constellation_globe', 4, 1), ('moon_dial', 5, 2), ('star_lantern', 4, 3)],
    raised: [(1, 1), (2, 1), (3, 1), (4, 1), (5, 1), (1, 2), (2, 2), (3, 2), (4, 2), (5, 2), (1, 3), (2, 3), (3, 3), (4, 3), (5, 3)],
    path: [(3, 4), (3, 5), (3, 6), (2, 6), (1, 6)],
  ),
  DemoLayout(
    id: 'spring_picnic',
    name: '春花野餐坡',
    blurb: '草莓小屋前鋪著野餐墊，鬱金香和莓果叢把它圍起來。',
    terrainTip: '平坦的草地',
    series: ThemeSeries.spring,
    style: PathStyle.sakura,
    items: [('strawberry_cloud_cottage', 1, 1), ('picnic_blanket', 4, 3), ('tulip_bed', 3, 1), ('berry_bush', 5, 2), ('rose_arch', 2, 4)],
    path: [(2, 3), (2, 5), (2, 6), (3, 3)],
  ),
  DemoLayout(
    id: 'cloud_lane',
    name: '雲朵小村巷',
    blurb: '兩間雲屋隔著小路做鄰居，長椅和露水盆在中間。',
    terrainTip: '平坦的草地',
    series: ThemeSeries.cloudVillage,
    style: PathStyle.cobble,
    items: [('cream_cloud_house', 0, 1), ('mint_puff_house', 5, 1), ('cloud_bench', 2, 4), ('dew_basin', 4, 2)],
    path: [(3, 0), (3, 1), (3, 2), (3, 3), (3, 4), (3, 5), (2, 3), (4, 3)],
  ),
];

math.Point<int> zoneOrigin(String zone) {
  final z = zoneXY(zone);
  return math.Point(z.zx * kZoneCells, z.zy * kZoneCells);
}

class DemoPlan {
  /// Buildings from the collection, buildings that have to walk over, and what
  /// is not there yet.
  final List<(String, int, int)> add;
  final List<(Placement, int, int)> move;
  final Map<String, int> missing;
  final bool styleMissing;

  /// Starlight to buy what is missing, at today's prices.
  final int cost;

  /// Ground cells that will look different, and the new ground.
  final Map<int, GroundCell> ground;

  /// Where the square starts; null when the zone has no room for it.
  final math.Point<int>? at;
  const DemoPlan({this.add = const [], this.move = const [], this.missing = const {}, this.styleMissing = false, this.cost = 0, this.ground = const {}, this.at});

  bool get ready => at != null && missing.isEmpty && !styleMissing;
}

/// Works out what building [demo] in [zone] would mean. Changes nothing.
DemoPlan planDemo(DemoLayout demo, String zone, {required IslandGrid grid, required Map<String, int> owned, required Set<PathStyle> styles}) {
  final missing = <String, int>{};
  var cost = 0;
  for (final e in demo.wanted.entries) {
    final short = e.value - (owned[e.key] ?? 0);
    if (short > 0) {
      missing[e.key] = short;
      cost += short * (grid.catalog[e.key]?.cost ?? 0);
    }
  }
  final styleMissing = demo.path.isNotEmpty && demo.style.price > 0 && !styles.contains(demo.style);
  if (styleMissing) cost += demo.style.price;
  final none = DemoPlan(missing: missing, styleMissing: styleMissing, cost: cost);
  if (!grid.unlocked.contains(zone)) return none;
  final origin = zoneOrigin(zone);
  // the middle of the zone first, then wherever it fits
  final spots = [
    for (var dy = 0; dy <= kZoneCells - kDemoSide; dy++)
      for (var dx = 0; dx <= kZoneCells - kDemoSide; dx++) math.Point(dx, dy),
  ]..sort((a, b) => ((a.x - 2).abs() + (a.y - 2).abs()).compareTo((b.x - 2).abs() + (b.y - 2).abs()));
  for (final s in spots) {
    final plan = _at(demo, origin.x + s.x, origin.y + s.y, grid, owned, missing, styleMissing, cost);
    if (plan != null) return plan;
  }
  return none;
}

DemoPlan? _at(DemoLayout demo, int ox, int oy, IslandGrid grid, Map<String, int> owned, Map<String, int> missing, bool styleMissing, int cost) {
  final spare = <String, int>{for (final id in demo.wanted.keys) id: math.max(0, (owned[id] ?? 0) - grid.placedCount(id))};
  final add = <(String, int, int)>[];
  final move = <(Placement, int, int)>[];
  final used = <int>{};
  final late = <(String, int, int)>[];
  // whatever already stands exactly right stays
  for (final (id, x, y) in demo.items) {
    final there = grid.placements.values.where((p) => p.defId == id && p.x == ox + x && p.y == oy + y && !used.contains(p.id)).firstOrNull;
    there == null ? late.add((id, ox + x, oy + y)) : used.add(there.id);
  }
  for (final (id, x, y) in late) {
    if ((spare[id] ?? 0) > 0) {
      spare[id] = spare[id]! - 1;
      add.add((id, x, y));
      continue;
    }
    final other = grid.placements.values.where((p) => p.defId == id && !used.contains(p.id)).firstOrNull;
    if (other != null) {
      used.add(other.id);
      move.add((other, x, y));
    }
  }
  final trial = IslandGrid(catalog: grid.catalog, unlocked: grid.unlocked, ground: grid.ground.copy(),
      placements: [for (final p in grid.placements.values) if (!move.any((m) => m.$1.id == p.id)) p]);
  final ground = <int, GroundCell>{};
  for (final (x, y) in {...demo.path, ...demo.raised}) {
    final gx = ox + x, gy = oy + y;
    if (!trial.isOpen(gx, gy) || trial.ground.isOpenWater(gx, gy)) return null;
    final was = trial.ground.at(gx, gy);
    final next = GroundCell(was.terrain == Terrain.water ? Terrain.grass : was.terrain, demo.raised.contains((x, y)) ? 1 : 0,
        demo.path.contains((x, y)) ? demo.style : was.path);
    // a path cell that somebody's house is standing on is taken
    final o = trial.occupantAt(gx, gy);
    if (o != null && !used.contains(o)) return null;
    if (trial.checkGround(gx, gy, next) != GroundProblem.none) {
      if (o == null) return null;
    }
    if (next.elevation != was.elevation || next.path != was.path) {
      ground[IslandGrid.cellIndex(gx, gy)] = next;
      trial.setGround(gx, gy, next);
    }
  }
  var fake = -1;
  for (final (id, x, y) in [...add, for (final m in move) (m.$1.defId, m.$2, m.$3)]) {
    final d = grid.catalog[id];
    if (d == null || trial.check(d, x, y) != PlaceProblem.none) return null;
    trial.add(Placement(id: fake--, defId: id, x: x, y: y));
  }
  // missing pieces need their room too
  for (final (id, x, y) in late) {
    final d = grid.catalog[id];
    if (d == null) return null;
    if (trial.occupantAt(x, y) == null && trial.check(d, x, y) != PlaceProblem.none) return null;
  }
  return DemoPlan(add: add, move: move, missing: missing, styleMissing: styleMissing, cost: cost, ground: ground, at: math.Point(ox, oy));
}

/// A frame for postcards, the reward for collecting.
class Frame {
  final String key, name;
  final ThemeSeries series;

  /// A colour of its own, instead of the series colour.
  final Color? tint;
  const Frame(this.key, this.name, this.series, [this.tint]);
  Color get color => tint ?? series.color;
}

final allFrames = <Frame>[
  for (final s in ThemeSeries.values) Frame('frame_series_${s.id}', '${s.nameZh}典藏框', s),
  for (final d in demoLayouts) Frame('frame_demo_${d.id}', '${d.name}紀念框', d.series),
  for (final f in Festival.values)
    Frame(f.frameKey, '${f.nameZh}紀念框', const [ThemeSeries.spring, ThemeSeries.summer, ThemeSeries.autumn, ThemeSeries.winter][f.index]),
  for (final id in kBondFriends) Frame(friendFrameKey(id), '${friendSpecs[id]!.nameZh}相框', ThemeSeries.academy, friendColors[id]),
];

/// Demos whose pieces all stand together in one zone right now.
bool demoStands(DemoLayout demo, IslandGrid grid) {
  for (final zone in grid.unlocked) {
    final o = zoneOrigin(zone);
    bool inside(int x, int y) => x >= o.x && y >= o.y && x < o.x + kZoneCells && y < o.y + kZoneCells;
    final here = <String, int>{};
    for (final p in grid.placements.values) {
      if (inside(p.x, p.y)) here[p.defId] = (here[p.defId] ?? 0) + 1;
    }
    if (!demo.wanted.entries.every((e) => (here[e.key] ?? 0) >= e.value)) continue;
    var paved = 0;
    for (var y = o.y; y < o.y + kZoneCells; y++) {
      for (var x = o.x; x < o.x + kZoneCells; x++) {
        if (grid.ground.pathAt(x, y) == demo.style) paved++;
      }
    }
    if (paved >= demo.path.length) return true;
  }
  return false;
}

class DemoRepo {
  DemoRepo(this.blueprints);
  final BlueprintRepo blueprints;
  Database get db => blueprints.db;
  late final IslandRepo _island = IslandRepo(db, blueprints.eco.catalog, clock: blueprints.eco.clock);

  Future<Map<String, int>> ownedIn(DatabaseExecutor t) async => {
        for (final r in await t.query('island_inventory')) r['building_def_id'] as String: r['owned_count'] as int,
      };

  Future<DemoPlan> plan(DemoLayout demo, String zone) => db.transaction((t) async =>
      planDemo(demo, zone, grid: await _island.gridIn(t), owned: await ownedIn(t), styles: await IslandRepo.stylesIn(t)));

  /// Builds it, or nothing at all. The plan is made again from what is stored.
  Future<DemoPlan> build(DemoLayout demo, String zone) => db.transaction((t) async {
        final grid = await _island.gridIn(t);
        final plan = planDemo(demo, zone, grid: grid, owned: await ownedIn(t), styles: await IslandRepo.stylesIn(t));
        if (!plan.ready) throw IslandError(plan.at == null ? '這一區擺不下，換一區或先騰出空地' : '還缺一些建築或步道樣式，先收集齊再來');
        final now = blueprints.eco.clock().millisecondsSinceEpoch;
        await blueprints.writeSlot(t, kUndoSlot, '套用前的擺設', grid.placements.values.toList()..sort((a, b) => a.id - b.id));
        for (final (p, x, y) in plan.move) {
          await t.update('island_placements', {'grid_x': x, 'grid_y': y}, where: 'id = ?', whereArgs: [p.id]);
        }
        for (final (id, x, y) in plan.add) {
          final kept = await t.query('stored_levels', where: 'building_def_id = ?', whereArgs: [id], orderBy: 'level DESC', limit: 1);
          if (kept.isNotEmpty) await t.delete('stored_levels', where: 'id = ?', whereArgs: [kept.first['id']]);
          await t.insert('island_placements', {
            'building_def_id': id, 'grid_x': x, 'grid_y': y, 'is_flipped': 0, 'placed_at': now, //
            'level': kept.isEmpty ? 1 : kept.first['level'], 'last_collected_at': now, 'theme_series': _island.catalog[id]!.series,
          });
        }
        if (plan.ground.isNotEmpty) {
          final ground = await IslandGround.load(t);
          for (final e in plan.ground.entries) {
            ground.set(e.key % kGrid, e.key ~/ kGrid, e.value);
          }
          await ground.save(t, now, only: plan.ground.keys);
        }
        return plan;
      });

  Future<Set<String>> earned() async => {
        for (final r in await db.query('progress', columns: ['key'], where: 'key LIKE ?', whereArgs: ['frame_%'])) r['key'] as String,
      };

  /// Hands out the frames that are due. Safe to call at any time: a frame once
  /// given stays, and is never given a second time. Returns the new ones.
  Future<List<Frame>> award() => db.transaction((t) async {
        final grid = await _island.gridIn(t), owned = await ownedIn(t);
        final series = <String, List<String>>{};
        for (final d in _island.catalog.defs) {
          (series[ThemeSeries.of(d.series).id] ??= []).add(d.id);
        }
        final due = <String>{
          for (final e in series.entries)
            if (e.value.every((id) => (owned[id] ?? 0) > 0)) 'frame_series_${e.key}',
          for (final d in demoLayouts)
            if (demoStands(d, grid)) 'frame_demo_${d.id}',
        };
        final had = {for (final r in await t.query('progress', columns: ['key'], where: 'key LIKE ?', whereArgs: ['frame_%'])) r['key'] as String};
        final fresh = [for (final f in allFrames) if (due.contains(f.key) && !had.contains(f.key)) f];
        for (final f in fresh) {
          await t.insert('progress', {'key': f.key, 'value': blueprints.eco.clock().millisecondsSinceEpoch});
        }
        return fresh;
      });
}
