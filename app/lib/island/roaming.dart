import 'dart:math' as math;

import '../core/island.dart';
import '../core/themes.dart';
import 'day_phase.dart';

/// What a friend does when it has arrived.
enum Stop {
  /// Looks at the building next to it.
  gaze,

  /// A little nap where it stands.
  nap,

  /// Looks around, turning left and right.
  look,

  /// Simply stands there for a moment.
  rest,

  /// Waits under the eaves until the rain is over.
  shelter,
}

/// Where and how a friend likes to stroll. Weights are relative: 1 is indifferent.
class FriendHabit {
  /// Drifts through the air: over water, up terraces, without hops.
  final bool floats;

  /// Cells per second.
  final double speed;

  /// How much it likes to stay on paths.
  final double path;
  final Map<ThemeSeries, double> day, dusk, night;
  final Set<Terrain> ground;

  /// Chance of a nap at the end of a walk, by day.
  final double naps;
  const FriendHabit({
    this.floats = false,
    this.speed = 1.9,
    this.path = 1.4,
    this.day = const {},
    this.dusk = const {},
    this.night = const {},
    this.ground = const {},
    this.naps = 0.08,
  });

  Map<ThemeSeries, double> at(DayPhase p) => switch (p) { DayPhase.night => night, DayPhase.dusk => dusk, _ => day };
}

const _s = ThemeSeries.values;
final friendHabits = <String, FriendHabit>{
  // the post owl: letters by day, the last light at the academy
  'lumia': FriendHabit(day: {_s[0]: 3, _s[4]: 2}, dusk: {_s[0]: 3}, night: {_s[10]: 2.5, _s[0]: 2}, ground: {Terrain.plaza}),
  'puffy': FriendHabit(speed: 1.5, day: {_s[2]: 3, _s[1]: 2}, dusk: {_s[2]: 2, _s[10]: 2}, night: {_s[10]: 3}, ground: {Terrain.flowers, Terrain.moss}, naps: 0.18),
  'fiona': FriendHabit(speed: 2.3, day: {_s[7]: 2, _s[2]: 2}, dusk: {_s[11]: 3}, night: {_s[6]: 2.5, _s[11]: 2.5}, ground: {Terrain.flowers, Terrain.snow}),
  'noah': FriendHabit(day: {_s[4]: 2.5, _s[8]: 2}, dusk: {_s[6]: 2.5}, night: {_s[6]: 4}, ground: {Terrain.cloud}),
  'milulu': FriendHabit(floats: true, speed: 1.5, path: 0.8, day: {_s[9]: 3, _s[1]: 2}, dusk: {_s[9]: 2.5}, night: {_s[11]: 2.5}, ground: {Terrain.cloud, Terrain.flowers}),
  'yulian': FriendHabit(day: {_s[2]: 2, _s[11]: 2}, dusk: {_s[6]: 2.5}, night: {_s[6]: 4.5}, ground: {Terrain.snow}),
  'nimo': FriendHabit(floats: true, speed: 0.9, path: 0.6, day: {_s[1]: 2.5, _s[10]: 2.5}, dusk: {_s[10]: 3}, night: {_s[10]: 3.5}, ground: {Terrain.cloud, Terrain.water}, naps: 0.85),
  // on patrol: along every path there is
  'vera': FriendHabit(speed: 1.8, path: 5, day: {_s[0]: 1.5}, dusk: {_s[0]: 2}, night: {_s[6]: 1.5, _s[0]: 1.5}, ground: {Terrain.moss}, naps: 0.02),
  'doris': FriendHabit(day: {_s[8]: 3, _s[2]: 1.5}, dusk: {_s[11]: 2.5, _s[8]: 2}, night: {_s[10]: 2}, ground: {Terrain.plaza}),
  'chichiro': FriendHabit(speed: 2.1, day: {_s[3]: 3, _s[7]: 2}, dusk: {_s[7]: 2.5}, night: {_s[7]: 3}, ground: {Terrain.water, Terrain.moss}),
};

class Stroll {
  final List<math.Point<int>> way;
  final Stop stop;

  /// How long it stays there.
  final double seconds;

  /// The building it came for.
  final int? placement;

  /// The slot of the daily routine that sent it here, if one did.
  final String? doing;
  const Stroll(this.way, this.stop, this.seconds, this.placement, {this.doing});
}

/// The next little walk of a friend, or null when there is nowhere to go.
Stroll? nextStroll({
  required String id,
  required math.Point<int> from,
  required DayPhase phase,
  required IslandGrid grid,
  required math.Random rng,
  Set<int> reserved = const {},
}) {
  final h = friendHabits[id] ?? const FriendHabit(), likes = h.at(phase);
  final wishes = <(double, math.Point<int>, int?)>[];
  int dist(int x, int y) => (x - from.x).abs() + (y - from.y).abs();
  bool free(int x, int y) => grid.standable(x, y, floating: h.floats) && !reserved.contains(IslandGrid.cellIndex(x, y)) && (x != from.x || y != from.y);

  // to a building it likes: a cell in front of it, on the path if there is one
  for (final p in grid.placements.values) {
    final d = grid.catalog[p.defId];
    if (d == null || dist(p.x, p.y) > 18) continue;
    final spots = <(int, int)>[
      for (var i = 0; i < d.w; i++) ...[(p.x + i, p.y + d.h), (p.x + i, p.y - 1)],
      for (var i = 0; i < d.h; i++) ...[(p.x + d.w, p.y + i), (p.x - 1, p.y + i)],
    ].where((c) => free(c.$1, c.$2)).toList();
    if (spots.isEmpty) continue;
    double worth((int, int) c) => (grid.ground.pathAt(c.$1, c.$2) != null ? 2 : 0) + (c.$1 >= p.x && c.$2 >= p.y ? 1 : 0) + rng.nextDouble();
    spots.sort((a, b) => worth(b).compareTo(worth(a)));
    final s = spots.first;
    wishes.add(((likes[ThemeSeries.of(d.series)] ?? 0.7) * 5 / (3 + dist(s.$1, s.$2)), math.Point(s.$1, s.$2), p.id));
  }

  // along the paths, to ground it likes, or just a few steps
  final paths = [
    for (final e in grid.ground.cells.entries)
      if (e.value.path != null && dist(e.key % kGrid, e.key ~/ kGrid) <= 16) math.Point(e.key % kGrid, e.key ~/ kGrid),
  ];
  for (var i = 0; i < math.min(8, paths.length); i++) {
    final c = paths[rng.nextInt(paths.length)];
    if (free(c.x, c.y)) wishes.add((h.path * 0.22 * (0.5 + dist(c.x, c.y) / 16), c, null));
  }
  for (var i = 0; i < 14; i++) {
    final c = math.Point(from.x + rng.nextInt(15) - 7, from.y + rng.nextInt(15) - 7);
    if (!free(c.x, c.y)) continue;
    wishes.add((h.ground.contains(grid.ground.terrainAt(c.x, c.y)) ? 0.35 : 0.07, c, null));
  }

  for (var tries = 0; tries < 6 && wishes.isNotEmpty; tries++) {
    var r = rng.nextDouble() * wishes.fold(0.0, (s, w) => s + w.$1), i = 0;
    while (i < wishes.length - 1 && (r -= wishes[i].$1) > 0) {
      i++;
    }
    final w = wishes.removeAt(i);
    final way = grid.path(from, w.$2, floating: h.floats);
    if (way.length < 2 || way.length > 45) continue;
    final d = w.$3 == null ? null : grid.catalog[grid.placements[w.$3]!.defId];
    final sleepy = h.naps * (phase == DayPhase.night ? 2 : 1) + (d?.category == 'rest' ? 0.25 : 0);
    final stop = rng.nextDouble() < sleepy ? Stop.nap : (d != null && rng.nextDouble() < 0.75 ? Stop.gaze : (rng.nextBool() ? Stop.look : Stop.rest));
    final seconds = switch (stop) { Stop.nap => 9.0, Stop.gaze => 5.0, Stop.look => 3.6, Stop.rest => 2.0, Stop.shelter => 8.0 } * (0.8 + rng.nextDouble() * 0.8);
    return Stroll(way, stop, seconds, w.$3);
  }
  return null;
}

/// Who may talk. There is never more than one bubble on the island, the pauses are
/// long enough to look around, and nothing is said twice in a row.
class BubbleDirector {
  BubbleDirector(this.rng);
  final math.Random rng;
  static const memory = 24;

  String? speaker;
  double left = 0, quiet = 2;
  final List<String> _said = [];
  final Map<String, String> _lastOf = {};
  (String, String, double)? _answer;

  List<String> get recent => List.unmodifiable(_said);

  void _remember(String id, String s) {
    _lastOf[id] = s;
    _said.add(s);
    if (_said.length > memory) _said.removeAt(0);
  }

  /// Whether [id] may say this now: nobody has just said it, and it is not its own last line.
  bool isNews(String id, String line) => !_said.contains(line) && _lastOf[id] != line;

  /// Picks one of [lines] for [id], or nothing: somebody is talking, it is time to
  /// be quiet, or everything has just been said. [reply]: the answer to a touch,
  /// which replaces whatever is being said.
  String? offer(String id, Iterable<String> lines, {double seconds = 3.4, bool reply = false}) {
    if (!reply && (speaker != null || quiet > 0 || _answer != null)) return null;
    final all = lines.where((l) => l.isNotEmpty).toList();
    if (all.isEmpty) return null;
    // not what anybody has said a moment ago, and never the friend's own last words
    var fresh = all.where((l) => isNews(id, l)).toList();
    if (fresh.isEmpty && reply) fresh = all.where((l) => l != _said.lastOrNull && l != _lastOf[id]).toList();
    if (fresh.isEmpty) return null;
    final line = fresh[rng.nextInt(fresh.length)];
    speaker = id;
    left = seconds;
    _answer = null;
    _remember(id, line);
    return line;
  }

  /// Takes away what is being said, without an answer.
  void hush() {
    speaker = null;
    _answer = null;
    left = 0;
    quiet = 2;
  }

  /// [id] answers as soon as the present bubble is gone.
  void answer(String id, String line, {double seconds = 2.6}) => _answer = (id, line, seconds);

  /// Returns the answer that starts now, if there is one.
  (String, String, double)? update(double dt) {
    if (speaker != null) {
      left -= dt;
      if (left > 0) return null;
      speaker = null;
      quiet = 5 + rng.nextDouble() * 5;
      final a = _answer;
      if (a != null) {
        _answer = null;
        speaker = a.$1;
        left = a.$3;
        _remember(a.$1, a.$2);
        return a;
      }
      return null;
    }
    if (quiet > 0) quiet -= dt;
    return null;
  }
}

// ---------------------------------------------------------------- what there is to say

const _timeLines = <DayPhase, List<String>>{
  DayPhase.dawn: ['早安，雲海好像粉紅色的棉花糖～', '露珠還在睡，我們小聲一點', '第一道光照到屋頂了', '起得好早，是在等誰嗎？', '草上的水珠會彈來彈去耶', '聞到麵包香了嗎？'],
  DayPhase.day: ['今天的風軟軟的，好舒服', '陽光把影子曬得好短', '這朵雲長得好像泡芙', '瀑布的聲音好像在笑', '下午要做什麼好呢？什麼都不做也很好', '毛曬得蓬蓬的，摸起來會熱熱的'],
  DayPhase.dusk: ['夕陽把雲染成蜜桃色了', '影子變得好長好長', '燈快要亮了，我在等第一盞', '遠遠的山變成紫色的了', '今天過得好快喔', '晚風有一點點桂花味'],
  DayPhase.night: ['星星出來了，燈都亮起來囉', '夜裡的雲摸起來涼涼的', '今天也辛苦了，晚上慢慢來', '你也還沒睡呀？那一起坐一下', '數星星數到忘記數到哪裡了', '飛瀑在晚上會發一點點光'],
};

const _seriesLines = <ThemeSeries, List<String>>{
  ThemeSeries.academy: ['鐘聲快響了嗎？', '這裡聞起來有粉筆和餅乾的味道'],
  ThemeSeries.cloudVillage: ['牆壁按下去會彈回來耶', '住在雲裡一定很好睡'],
  ThemeSeries.spring: ['花都轉過來看我們了', '想鋪一塊布，吃三明治'],
  ThemeSeries.summer: ['風裡有一點青草味', '好適合什麼都不做的下午'],
  ThemeSeries.autumn: ['翻書的聲音好好聽', '這裡的時間走得比較慢'],
  ThemeSeries.winter: ['亮晶晶的，像凍住的星星', '呼～你看，會冒白煙'],
  ThemeSeries.stargazing: ['從這裡看，星星近了一點點', '剛剛那顆是流星嗎？'],
  ThemeSeries.secret: ['噓，好像有誰躲在那裡', '這裡的空氣是綠色的'],
  ThemeSeries.workshop: ['叮叮咚咚，在做什麼呢？', '好像快完成了，好期待'],
  ThemeSeries.funfair: ['可以再玩一次嗎？', '轉啊轉，頭好暈但好開心'],
  ThemeSeries.moonSpring: ['熱熱的霧，臉都軟掉了', '泡一下再走嘛'],
  ThemeSeries.festival: ['今天是什麼節日呀？', '音樂一響，尾巴就自己動了'],
};

const _groundLines = <Terrain, List<String>>{
  Terrain.cloud: ['踩下去會陷進去，好好玩', '腳底下是雲耶'],
  Terrain.water: ['水裡有另一個我', '水涼涼的，好清醒'],
  Terrain.flowers: ['小心，不要踩到花', '數到第十朵就忘記了'],
  Terrain.snow: ['你看，我的腳印！', '雪把聲音都收起來了'],
  Terrain.plaza: ['地磚曬得暖暖的', '這裡好適合擺攤'],
  Terrain.moss: ['軟軟的，像地毯', '蘑菇在偷聽我們說話'],
};

const _pathLines = ['沿著路走，總會遇到誰', '一格一格走，不踩到線', '散步散步～', '這條路是誰鋪的？好好走', '走慢一點，路才會長一點', '前面轉彎會看到什麼呢？'];
const _highLines = ['站得高一點，看得遠一點', '從這裡可以看到整座島', '台階數過了，一共三階', '上面的風比較涼'];
const _napLines = ['呼……', 'zzz……', '五分鐘就好……'];

/// Every line above. The web version fetches the letters it needs piece by piece;
/// asking for all of them early avoids empty boxes in the first bubbles.
Iterable<String> get everyLine => [
      ..._timeLines.values.expand((l) => l),
      ..._seriesLines.values.expand((l) => l),
      ..._groundLines.values.expand((l) => l),
      ..._pathLines,
      ..._highLines,
      ..._napLines,
    ];

/// Everything a friend could say right now, its own words first.
List<String> linesFor({
  required String id,
  required DayPhase phase,
  required IslandGrid grid,
  required math.Point<int> at,
  Stop? stop,
  bool walking = false,
  int? placement,
  List<String> Function(String id, String group, [String? key])? own,
  List<String> letters = const [],
  bool snowy = false,
}) {
  if (stop == Stop.nap) return _napLines;
  List<String> mine(String group, [String? key]) => own?.call(id, group, key) ?? const [];
  final p = placement == null ? null : grid.placements[placement], d = p == null ? null : grid.catalog[p.defId];
  if (d != null && !walking) {
    return [...mine('building', d.id), ..._seriesLines[ThemeSeries.of(d.series)]!, '我喜歡${d.nameZh}'];
  }
  final c = grid.ground.at(at.x, at.y);
  return [
    if (c.path != null && walking) ..._pathLines,
    if (c.elevation == 1) ..._highLines,
    ...?_groundLines[snowy && const {Terrain.grass, Terrain.moss, Terrain.flowers}.contains(c.terrain) ? Terrain.snow : c.terrain],
    ...mine('time', phase.name),
    ..._timeLines[phase]!,
    ...letters,
  ];
}
