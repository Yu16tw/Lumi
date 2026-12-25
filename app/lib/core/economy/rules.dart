/// v1.4.0 light management rules (docs/GAME_DESIGN.md). Pure Dart: no Flutter,
/// no database, no clock. Everything here only ever gives; nothing in this file
/// can take away what the player already has.
library;

import 'dart:math' as math;

import '../festival.dart';
import '../island.dart';

// ---------------------------------------------------------------- resources

/// Starlight keeps living in the `progress` table (see IslandRepo.starlightOf);
/// the three materials live in the `resources` table.
enum Res { starlight, dew, cloud, shard }

const resNames = <Res, String>{Res.starlight: '星光', Res.dew: '星露', Res.cloud: '雲絮', Res.shard: '魔法碎片'};

/// A bundle of resources, e.g. a harvest or a price.
class Bundle {
  final Map<Res, int> amounts;
  const Bundle(this.amounts);
  static const empty = Bundle({});

  int operator [](Res r) => amounts[r] ?? 0;
  bool get isEmpty => amounts.values.every((v) => v == 0);
  int get total => amounts.values.fold(0, (a, b) => a + b);

  Bundle operator +(Bundle o) => Bundle({
    for (final r in Res.values)
      if (this[r] + o[r] != 0) r: this[r] + o[r],
  });

  Map<String, int> toJson() => {for (final e in amounts.entries) e.key.name: e.value};
  static Bundle fromJson(Map<String, dynamic> m) => Bundle({
    for (final r in Res.values)
      if (m[r.name] is num) r: (m[r.name] as num).toInt(),
  });

  @override
  String toString() => [
    for (final r in Res.values)
      if (this[r] != 0) '${resNames[r]} ${this[r]}',
  ].join('、');
}

// ---------------------------------------------------------------- time of day

/// The five moods of the day. Same borders as the island lighting, with the
/// night split so that late-night friends have their own window.
enum Period { dawn, day, dusk, night, late }

Period periodOfHour(int h) {
  if (h >= 5 && h < 8) return Period.dawn;
  if (h >= 8 && h < 17) return Period.day;
  if (h >= 17 && h < 19) return Period.dusk;
  if (h >= 19) return Period.night;
  return Period.late;
}

// ---------------------------------------------------------------- friends

/// Where a friend can help. One friend per post, one post per friend.
enum Post { orders, garden, lighting, academy, whimsical, observatory, cloudHomes, paths, workshop, water }

const postNames = <Post, String>{
  Post.orders: '訂單板與漂浮信箱',
  Post.garden: '溫室與花園',
  Post.lighting: '燈飾與地標',
  Post.academy: '學院',
  Post.whimsical: '奇想與毛球主題',
  Post.observatory: '觀星',
  Post.cloudHomes: '雲屋與休憩',
  Post.paths: '步道',
  Post.workshop: '工坊與廣場',
  Post.water: '水景與秘境',
};

class FriendSpec {
  final String id, nameZh, skill;
  final Post post;

  /// Hours (0-23) in which the friend is at its best.
  final Set<int> bestHours;

  /// Bonus outside / inside those hours.
  final double normal, best;
  const FriendSpec(this.id, this.nameZh, this.post, this.skill, this.bestHours, {this.normal = 0.15, this.best = 0.25});

  double bonusAt(int hour) => bestHours.contains(hour) ? best : normal;

  /// Mean bonus over a whole day; the balance table keeps all ten close.
  double get dailyMean => [for (var h = 0; h < 24; h++) bonusAt(h)].reduce((a, b) => a + b) / 24;
}

Set<int> _hours(int from, int to) => {for (var h = from; h != to; h = (h + 1) % 24) h};

/// Posts, skills and active hours of the ten friends. All-day friends trade the
/// peak for a steadier everyday bonus, so nobody is the "right" answer.
final friendSpecs = <String, FriendSpec>{
  for (final f in [
    FriendSpec('lumia', '露米婭', Post.orders, '訂單板多 1 張，特別急件報酬提升', _hours(8, 19)),
    FriendSpec('puffy', '帕菲', Post.garden, '星露產量提升，植物更快熟成', _hours(5, 17)),
    FriendSpec('fiona', '菲歐娜', Post.lighting, '景觀共鳴更強，驚喜大獎機率提升', _hours(17, 19), normal: 0.19),
    FriendSpec('noah', '諾亞', Post.academy, '被動星光提升，升級需要的碎片減少', _hours(17, 0)),
    FriendSpec('milulu', '米露露', Post.whimsical, '趣味事件與小禮物機率提升', _hours(8, 17)),
    FriendSpec('yulian', '尤莉安', Post.observatory, '魔法碎片產量提升', _hours(17, 2)),
    FriendSpec('nimo', '妮夢', Post.cloudHomes, '雲絮產量提升，離線累積延長到 8 小時', _hours(8, 17)),
    FriendSpec('vera', '薇拉', Post.paths, '共鳴範圍擴大到 3 格，夜間共鳴加強', _hours(19, 5)),
    FriendSpec('doris', '桃莉絲', Post.workshop, '合成更快，訂單星光加成', const {}, normal: 0.20, best: 0.20),
    FriendSpec('chichiro', '奇奇洛', Post.water, '稀有掉落率提升', {..._hours(5, 8), ..._hours(19, 0)}),
  ])
    f.id: f,
};

final friendOfPost = <Post, FriendSpec>{for (final f in friendSpecs.values) f.post: f};

/// Which post looks after a building category. The order board (Lumia) and the
/// workshop (Doris) have no buildings of their own; they are filled there.
const postOfCategory = <String, Post>{
  'garden': Post.garden,
  'lighting': Post.lighting,
  'academy': Post.academy,
  'whimsical': Post.whimsical,
  'creature_theme': Post.whimsical,
  'observatory': Post.observatory,
  'cloud_homes': Post.cloudHomes,
  'rest': Post.cloudHomes,
  'paths': Post.paths,
  'water': Post.water,
};

/// "08:00–19:00", "05:00–08:00、19:00–00:00" or "全天都一樣".
String hoursText(FriendSpec f) {
  final h = f.bestHours;
  if (h.isEmpty) return '全天都一樣';
  String two(int v) => '${(v % 24).toString().padLeft(2, '0')}:00';
  final out = <(int, int)>[];
  for (final a in h.where((v) => !h.contains((v + 23) % 24)).toList()..sort()) {
    var b = a;
    while (h.contains(b % 24)) {
      b++;
    }
    out.add((a, b));
  }
  return [for (final (a, b) in out) '${two(a)}–${two(b)}'].join('、');
}

/// The friends currently helping: friend id -> since when. A friend only has
/// its own post, so "who is where" is the same as "who is working".
class Crew {
  final Set<String> working;
  const Crew(this.working);
  static const nobody = Crew({});

  bool has(String id) => working.contains(id);
  double bonus(String id, int hour) => has(id) ? friendSpecs[id]!.bonusAt(hour) : 0;
}

// ---------------------------------------------------------------- buildings

enum Role { dew, cloud, shard, aura, fun }

const categoryRole = <String, Role>{
  'garden': Role.dew,
  'cloud_homes': Role.cloud,
  'rest': Role.cloud,
  'observatory': Role.shard,
  'academy': Role.shard,
  'paths': Role.aura,
  'lighting': Role.aura,
  'water': Role.aura,
  'creature_theme': Role.fun,
  'whimsical': Role.fun,
};

enum SizeClass { small, medium, large }

SizeClass sizeOf(BuildingDef d) => d.w * d.h <= 1 ? SizeClass.small : (d.w * d.h <= 4 ? SizeClass.medium : SizeClass.large);

const kMaxLevel = 5;
const _cycleMinutes = {SizeClass.small: 60, SizeClass.medium: 60, SizeClass.large: 90};
const _baseYield = {SizeClass.small: 1, SizeClass.medium: 3, SizeClass.large: 8};
const _upgradeShards = {
  SizeClass.small: [2, 4, 7, 12],
  SizeClass.medium: [5, 9, 16, 28],
  SizeClass.large: [10, 18, 32, 56],
};
const levelYield = [1.00, 1.25, 1.50, 1.80, 2.20];
const levelTime = [1.00, 0.95, 0.90, 0.85, 0.80];
const levelSparkle = ['基本星芒', '星芒變亮', '多一圈光點', '地面光紋', '完整星芒與漂浮光環'];

/// Aura of one path, lamp or water piece by its level: +10 % .. +25 %.
const auraByLevel = [0.10, 0.13, 0.17, 0.21, 0.25];

/// However many auras overlap, a building never gets more than this, so there
/// is no reason to cram the island for numbers.
const kAuraCap = 0.25;
const kAuraRange = 2;

/// Shards needed for the next level, or null at Lv.5.
int? upgradeCost(BuildingDef d, int level, {Crew crew = Crew.nobody, int hour = 12}) {
  if (level >= kMaxLevel || level < 1) return null;
  final base = _upgradeShards[sizeOf(d)]![level - 1];
  return math.max(1, (base * (1 - crew.bonus('noah', hour))).ceil());
}

/// One placed building, as the economy sees it.
class Producer {
  final int placementId;
  final BuildingDef def;
  final int x, y, level;

  /// When it was last harvested (or placed), in epoch milliseconds.
  final int since;

  /// Paths of the ground layer run past the door (see [touchesPath]).
  final bool byPath;
  const Producer({required this.placementId, required this.def, required this.x, required this.y, this.level = 1, required this.since, this.byPath = false});

  Role get role => categoryRole[def.category] ?? Role.fun;
  bool get produces => role == Role.dew || role == Role.cloud || role == Role.shard;
}

/// Free cells between two footprints (0 = touching), diagonals count as one.
int gapBetween(Producer a, Producer b) {
  int axis(int p, int n, int q, int m) => math.max(0, math.max(q - (p + n - 1), p - (q + m - 1)) - 1);
  return math.max(axis(a.x, a.def.w, b.x, b.def.w), axis(a.y, a.def.h, b.y, b.def.h));
}

/// A path that leads past a building: at least three path cells within the
/// resonance range. Small, and only once, however many cells are laid.
const kPathAura = 0.05, kPathAuraCells = 3;
bool touchesPath(IslandGround ground, BuildingDef d, int x, int y) {
  var n = 0;
  for (var cy = y - kAuraRange; cy < y + d.h + kAuraRange; cy++) {
    for (var cx = x - kAuraRange; cx < x + d.w + kAuraRange; cx++) {
      final inside = cx >= x && cy >= y && cx < x + d.w && cy < y + d.h;
      if (!inside && ground.pathAt(cx, cy) != null && ++n >= kPathAuraCells) return true;
    }
  }
  return false;
}

/// True when [q] is a path, lamp or water piece close enough to brighten [p].
bool resonates(Producer p, Producer q, Crew crew) =>
    q.role == Role.aura && q.placementId != p.placementId && gapBetween(p, q) <= kAuraRange + (crew.has('vera') ? 1 : 0) - 1;

/// Total landscape resonance on [p], after range, friends and cap.
double auraOn(Producer p, Iterable<Producer> all, {Crew crew = Crew.nobody, int hour = 12}) {
  final per = periodOfHour(hour);
  final dark = per == Period.night || per == Period.late;
  var sum = p.byPath ? kPathAura : 0.0;
  for (final q in all) {
    // "2 cells around": the neighbour may start in the first or second cell away
    if (!resonates(p, q, crew)) continue;
    var a = auraByLevel[q.level.clamp(1, kMaxLevel) - 1];
    if (q.def.category == 'lighting') a *= 1 + crew.bonus('fiona', hour);
    if (dark) a *= 1 + crew.bonus('vera', hour);
    sum += a;
  }
  return math.min(kAuraCap, sum);
}

/// What a building gives per cycle and how long a cycle takes.
class Rate {
  final Res? res;
  final double perCycle, starlightPerCycle;
  final int cycleMs;
  const Rate(this.res, this.perCycle, this.starlightPerCycle, this.cycleMs);
}

Rate rateOf(Producer p, {double aura = 0, Crew crew = Crew.nobody, int hour = 12}) {
  final size = sizeOf(p.def);
  final lv = p.level.clamp(1, kMaxLevel) - 1;
  var minutes = _cycleMinutes[size]! * levelTime[lv];
  var amount = _baseYield[size]! * levelYield[lv] * (1 + aura);
  var stars = 0.0;
  Res? res;
  switch (p.role) {
    case Role.dew:
      res = Res.dew;
      amount *= 1 + crew.bonus('puffy', hour);
      if (crew.has('puffy')) minutes *= 0.90;
    case Role.cloud:
      res = Res.cloud;
      amount *= 1 + crew.bonus('nimo', hour);
    case Role.shard:
      res = Res.shard;
      if (p.def.category == 'observatory') amount *= 1 + crew.bonus('yulian', hour);
      stars = _baseYield[size]! * 2 * levelYield[lv] * (1 + aura);
      if (p.def.category == 'academy') stars *= 1 + crew.bonus('noah', hour);
    case Role.aura || Role.fun:
      amount = 0;
  }
  return Rate(res, amount, stars, (minutes * 60000).round());
}

// ---------------------------------------------------------------- waiting time

/// Everything pauses (never spoils) once this much time has piled up.
int offlineCapMs(Crew crew) => (crew.has('nimo') ? 8 : 6) * 3600000;

class Harvest {
  final Bundle bundle;

  /// New `since` value: leftover minutes of an unfinished cycle are kept.
  final int nextSince;
  final int cycles;
  const Harvest(this.bundle, this.nextSince, this.cycles);
}

/// Ready harvest of one building. A clock that went backwards gives nothing and
/// costs nothing: the waiting time simply starts again from now.
Harvest harvestOf(Producer p, Iterable<Producer> all, int now, {Crew crew = Crew.nobody, int hour = 12}) {
  if (!p.produces) return Harvest(Bundle.empty, p.since, 0);
  if (now < p.since) return Harvest(Bundle.empty, now, 0);
  final rate = rateOf(
    p,
    aura: auraOn(p, all, crew: crew, hour: hour),
    crew: crew,
    hour: hour,
  );
  final cap = offlineCapMs(crew);
  final waited = now - p.since;
  final counted = math.min(waited, cap);
  final cycles = counted ~/ rate.cycleMs;
  if (cycles == 0) return Harvest(Bundle.empty, p.since, 0);
  int whole(double v) => (v * cycles + 1e-6).floor();
  final b = Bundle({
    if (rate.res != null && whole(rate.perCycle) > 0) rate.res!: whole(rate.perCycle),
    if (whole(rate.starlightPerCycle) > 0) Res.starlight: whole(rate.starlightPerCycle),
  });
  return Harvest(b, waited >= cap ? now : p.since + cycles * rate.cycleMs, cycles);
}

/// 0..1: how close a building is to its next cycle (1 = something is ready).
double readiness(Producer p, Iterable<Producer> all, int now, {Crew crew = Crew.nobody, int hour = 12}) {
  if (!p.produces || now <= p.since) return 0;
  final r = rateOf(
    p,
    aura: auraOn(p, all, crew: crew, hour: hour),
    crew: crew,
    hour: hour,
  );
  return math.min(1, (now - p.since) / r.cycleMs);
}

// ---------------------------------------------------------------- workshop

class Recipe {
  final String id, nameZh;
  final int dew, cloud, shard, minutes, level;

  /// Starlight for one piece when it is exchanged directly. Orders pay more.
  final int price;
  const Recipe(this.id, this.nameZh, this.dew, this.cloud, this.shard, this.minutes, this.price, {this.level = 1});

  /// Learned later, worth much more.
  bool get advanced => level > 1;
  String get picture => 'assets/items/$id.webp';

  Bundle get cost => Bundle({if (dew > 0) Res.dew: dew, if (cloud > 0) Res.cloud: cloud, if (shard > 0) Res.shard: shard});

  /// Effort in one piece: materials plus a little for the waiting. Experience
  /// follows this and not the price, so a good price never rushes the levels.
  int get effort => (dew * 2 + cloud * 2 + shard * 8 + minutes * 0.3).round();

  int craftMs({Crew crew = Crew.nobody, int hour = 12}) => (minutes * 60000 * (1 - crew.bonus('doris', hour))).round();
}

const recipes = <Recipe>[
  Recipe('cloud_candy', '雲朵糖', 1, 2, 0, 10, 25),
  Recipe('dew_bouquet', '晨露花束', 4, 1, 0, 20, 45),
  Recipe('moon_tea', '月光茶', 3, 0, 1, 20, 60),
  Recipe('wish_cake', '星願糕', 2, 2, 1, 30, 80),
  Recipe('mist_perfume', '霧氣香氛', 2, 3, 1, 30, 95),
  Recipe('aurora_jelly', '極光果凍', 5, 2, 1, 40, 130, level: 6),
  Recipe('starmap_cookie', '星圖餅乾', 3, 4, 2, 45, 175, level: 10),
  Recipe('dream_pillow', '夢境枕', 2, 9, 2, 60, 230, level: 14),
  Recipe('rainbow_nectar', '彩虹蜜露', 10, 3, 2, 60, 285, level: 18),
  Recipe('glass_lantern', '琉璃小夜燈', 4, 4, 5, 75, 350, level: 23),
];

/// Everything that can be made, the festival goods included. [recipesAt] and
/// with it the everyday order board only ever know [recipes].
final recipeById = {for (final r in [...recipes, ...festivalRecipes]) r.id: r};
List<Recipe> recipesAt(int level) => [
  for (final r in recipes)
    if (r.level <= level) r,
];

// ---------------------------------------------------------------- academy level

const kAcademyMax = 30;

/// Experience needed to *reach* a level; gentle at first, 21,750 in total.
int xpForLevel(int level) => 25 * (level - 1) * level;

int levelForXp(int xp) {
  var l = 1;
  while (l < kAcademyMax && xp >= xpForLevel(l + 1)) {
    l++;
  }
  return l;
}

const kHarvestCircleLevel = 5;
int workshopSlots(int level) => 2 + (level >= 9 ? 1 : 0) + (level >= 20 ? 1 : 0);
int orderSlots(int level, {Crew crew = Crew.nobody}) => 3 + (level >= 4 ? 1 : 0) + (level >= 12 ? 1 : 0) + (crew.has('lumia') ? 1 : 0);

/// What becomes available at a level (shown on the level-up card).
List<String> unlocksAt(int level) => [
  if (level == kHarvestCircleLevel) '一鍵收成魔法陣',
  if (level > 1 && workshopSlots(level) > workshopSlots(level - 1)) '工坊多 1 個生產欄位',
  if (level > 1 && orderSlots(level) > orderSlots(level - 1)) '訂單板多 1 張訂單',
  for (final r in recipes)
    if (r.level == level && level > 1) '新配方：${r.nameZh}',
];

// ---------------------------------------------------------------- order board

enum OrderKind { normal, urgent, festival }

class OrderDraft {
  final OrderKind kind;
  final String customer;
  final Map<String, int> wants;
  final int starlight, xp;
  const OrderDraft(this.kind, this.customer, this.wants, this.starlight, this.xp);
}

/// Starlight for a list of goods when exchanged directly.
int directValue(Map<String, int> goods) => goods.entries.fold(0, (a, e) => a + (recipeById[e.key]?.price ?? 0) * e.value);
int effortOf(Map<String, int> goods) => goods.entries.fold(0, (a, e) => a + (recipeById[e.key]?.effort ?? 0) * e.value);

/// An order always pays clearly more than the direct exchange. Doris' bonus is
/// applied on delivery.
const kOrderFactorMin = 1.4, kOrderFactorMax = 1.8;

/// A special order pays this many times more again, and the board is refreshed
/// after this many minutes (see the handbook).
const kUrgentFactorMin = 1.5, kUrgentFactorMax = 2.0;
const kBoardMinutesMin = 60, kBoardMinutesMax = 120;

OrderDraft draftOrder(math.Random rng, int academyLevel, {OrderKind kind = OrderKind.normal, Crew crew = Crew.nobody, int hour = 12}) {
  final pool = recipesAt(academyLevel);
  final kinds = 1 + rng.nextInt(math.min(3, 1 + academyLevel ~/ 4 + 1).clamp(1, pool.length));
  final wants = <String, int>{};
  while (wants.length < kinds) {
    // newer recipes come up a little more often than the first ones
    final r = pool[math.max(rng.nextInt(pool.length), rng.nextInt(pool.length))];
    wants.putIfAbsent(r.id, () => 1 + rng.nextInt(r.minutes >= 45 ? 2 : 3));
  }
  var factor = kOrderFactorMin + rng.nextDouble() * (kOrderFactorMax - kOrderFactorMin);
  if (kind == OrderKind.urgent) factor *= (kUrgentFactorMin + rng.nextDouble() * (kUrgentFactorMax - kUrgentFactorMin)) * (1 + crew.bonus('lumia', hour));
  final customer = friendSpecs.keys.elementAt(rng.nextInt(friendSpecs.length));
  return OrderDraft(kind, customer, wants, (directValue(wants) * factor).ceil(), math.max(5, (effortOf(wants) * factor * 0.56).round()));
}

/// New board every one to two hours.
int nextBoardDelayMs(math.Random rng) => (kBoardMinutesMin + rng.nextInt(kBoardMinutesMax - kBoardMinutesMin + 1)) * 60000;

// ---------------------------------------------------------------- prices

const _largePrices = <String, int>{
  'starry_fountain': 480,
  'bell_tower': 560,
  'treehouse_nest': 600,
  'misty_dew_shrine': 640,
  'aurora_tower': 680,
  'starlight_dorm': 740,
  'twin_cloud_villa': 780,
  'classroom_hall': 800,
  'friendship_plaza': 820,
  'library_rotunda': 860,
  'magic_greenhouse': 900,
};
const _legendPrices = <String, int>{'hot_air_balloon': 1500, 'dream_carousel': 1800, 'planetarium_dome': 2100, 'star_observatory': 2500};

enum PriceBand { basic, medium, large, legend }

PriceBand bandOf(String id, int w) => _legendPrices.containsKey(id)
    ? PriceBand.legend
    : _largePrices.containsKey(id)
    ? PriceBand.large
    : (w <= 1 ? PriceBand.basic : PriceBand.medium);

/// v1.4.0 price of a building from its v1.3.0 price. Only new purchases use it.
int rebalancedPrice(String id, int w, int oldCost) {
  int lerp(int a, int b, int lo, int hi) {
    final t = ((oldCost - lo) / (hi - lo)).clamp(0.0, 1.0);
    return ((a + (b - a) * t) / 5).round() * 5;
  }

  return switch (bandOf(id, w)) {
    PriceBand.legend => _legendPrices[id]!,
    PriceBand.large => _largePrices[id]!,
    PriceBand.basic => lerp(20, 60, 8, 22),
    PriceBand.medium => lerp(120, 300, 8, 57),
  };
}

/// Large landmarks wait for the first cleared cloud zone, legends for a hidden
/// place. Buildings that are already owned stay owned.
bool bandOpen(PriceBand band, Set<String> unlockedZones) => switch (band) {
  PriceBand.basic || PriceBand.medium => true,
  PriceBand.large => unlockedZones.length > kFreeZones,
  PriceBand.legend => unlockedZones.any((z) => zoneTier(z) == ZoneTier.secret),
};

// ---------------------------------------------------------------- mini-games

/// Quiet little games: two last about a minute, star fishing has no clock. There is no energy, no losing and no limit; the
/// first few rounds of a day simply bring a bigger thank-you.
enum Minigame { stargaze, greenhouse, starfishing }

const minigameNames = <Minigame, String>{Minigame.stargaze: '接流星・連星座', Minigame.greenhouse: '晨露澆水趣', Minigame.starfishing: '雲海釣星星'};
const kBigRewards = 3;

/// Moon petals are kept with the workshop goods.
const kPetal = 'moon_petal';
const kPetalTrade = 5;
const petalTrade = Bundle({Res.shard: 2, Res.starlight: 20});

class RoundReward {
  final Bundle bundle;
  final int petals;

  /// One of the [kBigRewards] generous rounds of the day.
  final bool big;
  const RoundReward(this.bundle, this.petals, this.big);
}

/// [score]: caught shooting stars, harvested flowers, or stars in the basket. [special]: finished
/// constellations, or moonflowers. [before]: rounds already played today.
RoundReward rewardFor(Minigame g, int score, int special, int before) {
  final big = before < kBigRewards;
  score = score.clamp(0, 60);
  special = special.clamp(0, 6);
  return switch (g) {
    Minigame.stargaze => RoundReward(
      Bundle({
        Res.starlight: big ? 8 + score + 6 * special : 5 + score ~/ 4,
        if (big && special > 0) Res.shard: 1 + (special >= 3 ? 1 : 0),
      }),
      0,
      big,
    ),
    Minigame.greenhouse => RoundReward(Bundle({Res.dew: big ? 2 + math.min(10, score ~/ 3) : 1 + math.min(3, score ~/ 10)}), big ? math.min(2, special) : 0, big),
    Minigame.starfishing => RoundReward(Bundle({Res.starlight: big ? 8 + score : 3 + score ~/ 4}), 0, big),
  };
}

/// Starlight and a little of everything for the very first visit.
const welcomeGift = Bundle({Res.starlight: 120, Res.dew: 3, Res.cloud: 3});
