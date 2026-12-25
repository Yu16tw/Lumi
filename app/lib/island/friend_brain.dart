// Where each friend goes through the day and in each weather. Pure: the same
// island, place and dice give the same walk. Picking up, following, little
// scenes and sitting are decided by the game before this is asked.

import 'dart:math' as math;

import '../core/island.dart';
import '../core/themes.dart';
import 'day_phase.dart';
import 'roaming.dart';

/// So many friends share one spot at most.
const kGatherCap = 4;

enum RoutineSlot {
  dawn('清晨'),
  day('白天'),
  dusk('黃昏'),
  night('星空'),
  rain('細雨'),
  mist('薄霧');

  final String nameZh;
  const RoutineSlot(this.nameZh);
}

/// Weather comes first, then the time of day. [rain] and [mist] run 0..1.
RoutineSlot slotOf(DayPhase phase, {double rain = 0, double mist = 0}) => rain > 0.3
    ? RoutineSlot.rain
    : mist > 0.3
        ? RoutineSlot.mist
        : switch (phase) {
            DayPhase.dawn => RoutineSlot.dawn,
            DayPhase.day => RoutineSlot.day,
            DayPhase.dusk => RoutineSlot.dusk,
            DayPhase.night => RoutineSlot.night,
          };

/// Somewhere to spend a while: buildings of a category or series, a kind of
/// ground, the paths, or a raised terrace.
class Place {
  final String label;
  final String? category;
  final ThemeSeries? series;
  final Terrain? ground;
  final bool paths, high;
  const Place(this.label, {this.category, this.series, this.ground, this.paths = false, this.high = false});

  bool get built => category != null || series != null;
  bool isAt(BuildingDef d) => (category != null && d.category == category) || (series != null && ThemeSeries.of(d.series) == series);
}

const _plaza = Place('廣場', ground: Terrain.plaza);
const _paths = Place('步道', paths: true);
const _academy = Place('學院', category: 'academy');
const _lamps = Place('燈飾旁', category: 'lighting');
const _garden = Place('花園', category: 'garden');
const _flowers = Place('花田', ground: Terrain.flowers);
const _rest = Place('休憩處', category: 'rest');
const _stars = Place('觀星台', category: 'observatory');
const _houses = Place('雲屋', category: 'cloud_homes');
const _clouds = Place('雲朵地面', ground: Terrain.cloud);
const _water = Place('水邊', category: 'water');
const _pond = Place('水面旁', ground: Terrain.water);
const _fun = Place('奇想建築', category: 'whimsical');
const _theme = Place('毛球主題', category: 'creature_theme');
const _terrace = Place('臺地高處', high: true);
const _workshop = Place('工坊系列', series: ThemeSeries.workshop);
const _secret = Place('秘境', series: ThemeSeries.secret);

/// What a friend likes to do in one slot: the first place the island really has.
class Habit {
  final List<Place> places;
  final bool naps;
  const Habit(this.places, {this.naps = false});
}

Map<RoutineSlot, Habit> _week(Habit dawn, Habit day, Habit dusk, Habit night, Habit rain, Habit mist) => {
      RoutineSlot.dawn: dawn,
      RoutineSlot.day: day,
      RoutineSlot.dusk: dusk,
      RoutineSlot.night: night,
      RoutineSlot.rain: rain,
      RoutineSlot.mist: mist,
    };

final friendRoutines = <String, Map<RoutineSlot, Habit>>{
  'lumia': _week(const Habit([_plaza, _paths]), const Habit([_paths]), const Habit([_academy]), const Habit([_lamps]),
      const Habit([_paths]), const Habit([_paths])),
  'puffy': _week(const Habit([_garden, _flowers]), const Habit([_flowers, _garden]), const Habit([_garden]),
      const Habit([_rest, _garden], naps: true), const Habit([_flowers, _garden]), const Habit([_garden, _flowers])),
  'fiona': _week(const Habit([_rest]), const Habit([_flowers, _garden]), const Habit([_lamps]), const Habit([_lamps]),
      const Habit([_lamps, _houses]), const Habit([_lamps])),
  'noah': _week(const Habit([_rest, _houses], naps: true), const Habit([_academy]), const Habit([_stars]), const Habit([_stars]),
      const Habit([_academy, _rest, _houses]), const Habit([_academy])),
  'milulu': _week(const Habit([_fun]), const Habit([_fun]), const Habit([_theme, _fun]), const Habit([_houses]),
      const Habit([_pond, _paths]), const Habit([_clouds, _houses])),
  'yulian': _week(const Habit([_houses]), const Habit([_flowers]), const Habit([_stars]), const Habit([_stars]),
      const Habit([_houses, _rest]), const Habit([_terrace, _stars])),
  'nimo': _week(const Habit([_houses], naps: true), const Habit([_rest], naps: true), const Habit([_water, _pond]),
      const Habit([_houses, _rest], naps: true), const Habit([_houses, _rest], naps: true), const Habit([_clouds, _rest], naps: true)),
  'vera': _week(const Habit([_paths]), const Habit([_paths]), const Habit([_paths]), const Habit([_lamps, _paths]),
      const Habit([_paths]), const Habit([_paths])),
  'doris': _week(const Habit([_rest]), const Habit([_plaza, _workshop]), const Habit([_lamps]), const Habit([_rest]),
      const Habit([_houses, _rest]), const Habit([_rest, _plaza])),
  'chichiro': _week(const Habit([_water, _pond]), const Habit([_secret, _water, _pond]), const Habit([_water, _pond]),
      const Habit([_secret, _water]), const Habit([_water, _pond]), const Habit([_secret, _pond])),
};

/// The words a handbook page uses: "花園、花田".
String routineLabel(String id, RoutineSlot slot) => friendRoutines[id]![slot]!.places.map((p) => p.label).join('、');

/// The doing of a walk back to the shop.
const kKeeping = 'keeper';

/// How long a shopkeeper stays at its building, and how many ordinary strolls
/// it takes in between: about seven tenths of its time is spent there.
const kShiftSeconds = (45.0, 75.0), kStrollsOffShift = 2;

/// The free cells right around a building.
List<math.Point<int>> _around(Placement p, BuildingDef d, bool Function(int x, int y) free) => <math.Point<int>>[
      for (var i = 0; i < d.w; i++) ...[math.Point(p.x + i, p.y + d.h), math.Point(p.x + i, p.y - 1)],
      for (var i = 0; i < d.h; i++) ...[math.Point(p.x + d.w, p.y + i), math.Point(p.x - 1, p.y + i)],
    ].where((c) => free(c.x, c.y)).toList();

/// Whether [cell] touches the footprint of [p].
bool besideBuilding(math.Point<int> cell, Placement p, BuildingDef d) {
  final dx = cell.x < p.x ? p.x - cell.x : math.max(0, cell.x - (p.x + d.w - 1));
  final dy = cell.y < p.y ? p.y - cell.y : math.max(0, cell.y - (p.y + d.h - 1));
  return dx + dy == 1;
}

/// The walk of a shopkeeper to its building, the front first. Null when the
/// building is gone or nobody can get there.
Stroll? nextShift({
  required String id,
  required math.Point<int> from,
  required int placement,
  required IslandGrid grid,
  required math.Random rng,
  Set<int> reserved = const {},
}) {
  final p = grid.placements[placement], d = p == null ? null : grid.catalog[p.defId];
  if (p == null || d == null) return null;
  final floats = friendHabits[id]?.floats ?? false;
  final spots = _around(p, d, (x, y) => grid.standable(x, y, floating: floats) && !reserved.contains(IslandGrid.cellIndex(x, y)));
  bool front(math.Point<int> c) => c.x >= p.x + d.w || c.y >= p.y + d.h;
  int far(math.Point<int> c) => (c.x - from.x).abs() + (c.y - from.y).abs();
  // where it already stands, if that is in front; otherwise the nearest front cell
  spots.sort((a, b) => front(a) != front(b) ? (front(a) ? -1 : 1) : far(a).compareTo(far(b)));
  final seconds = kShiftSeconds.$1 + rng.nextDouble() * (kShiftSeconds.$2 - kShiftSeconds.$1);
  for (final cell in spots.take(4)) {
    final way = cell == from ? [from] : grid.path(from, cell, floating: floats);
    if (way.isEmpty || (cell != from && way.length < 2) || way.length > 60) continue;
    return Stroll(way, Stop.rest, seconds, placement, doing: kKeeping);
  }
  return null;
}

/// A walk to the friend's place for this slot, or null when the island has no
/// such place (the caller then takes an ordinary stroll).
///
/// [crowd] holds the cells where the other friends are or are heading, [at] the
/// buildings they are at or heading to.
Stroll? nextRoutine({
  required String id,
  required math.Point<int> from,
  required RoutineSlot slot,
  required IslandGrid grid,
  required math.Random rng,
  Set<int> reserved = const {},
  List<math.Point<int>> crowd = const [],
  List<int> at = const [],
}) {
  final habit = friendRoutines[id]?[slot];
  if (habit == null) return null;
  final floats = friendHabits[id]?.floats ?? false;
  int dist(math.Point<int> a) => (a.x - from.x).abs() + (a.y - from.y).abs();
  final taken = {...reserved, for (final c in crowd) IslandGrid.cellIndex(c.x, c.y)};
  bool free(int x, int y) => grid.standable(x, y, floating: floats) && !taken.contains(IslandGrid.cellIndex(x, y));
  bool roomy(math.Point<int> c) => crowd.where((o) => (o.x - c.x).abs() <= 2 && (o.y - c.y).abs() <= 2).length < kGatherCap;

  for (final place in habit.places) {
    final spots = <(math.Point<int>, int?)>[];
    if (place.built) {
      for (final p in grid.placements.values) {
        final d = grid.catalog[p.defId];
        if (d == null || !place.isAt(d) || at.where((o) => o == p.id).length >= kGatherCap) continue;
        final around = _around(p, d, free);
        if (around.isNotEmpty) spots.add((around[rng.nextInt(around.length)], p.id));
      }
    } else {
      for (final e in grid.ground.cells.entries) {
        final v = e.value;
        final match = place.paths ? v.path != null : place.high ? v.elevation == 1 : v.terrain == place.ground;
        if (!match) continue;
        var c = math.Point(e.key % kGrid, e.key ~/ kGrid);
        // next to open water, for those who stay on their feet
        if (!floats && place.ground == Terrain.water) {
          final shore = [math.Point(c.x + 1, c.y), math.Point(c.x, c.y + 1), math.Point(c.x - 1, c.y), math.Point(c.x, c.y - 1)]
              .where((s) => free(s.x, s.y));
          if (shore.isEmpty) continue;
          c = shore.first;
        }
        if (free(c.x, c.y) && roomy(c)) spots.add((c, null));
      }
    }
    if (spots.isEmpty) continue;
    // near ones first, with some chance for the others
    final order = [for (final s in spots) (dist(s.$1) + rng.nextDouble() * 14, s)]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, (cell, placement)) in order.take(3)) {
      final way = cell == from ? [from] : grid.path(from, cell, floating: floats);
      if (way.isEmpty || (cell != from && way.length < 2) || way.length > 60) continue;
      final stop = habit.naps ? Stop.nap : (placement != null ? Stop.gaze : Stop.rest);
      return Stroll(way, stop, 25 + rng.nextDouble() * 35, placement, doing: slot.name);
    }
  }
  return null;
}
