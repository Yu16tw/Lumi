import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../festival.dart';
import '../island.dart' show BuildingDef;
import '../look.dart';
import '../prefs.dart';
import 'repo.dart';
import 'rules.dart';
import 'surprises.dart';

/// The living state of the island for the screens: the last snapshot of the
/// economy plus everything that can be worked out from it. Writes go through
/// [act], so that every screen sees the result right away.
class IslandLife extends ChangeNotifier {
  IslandLife(this.repo, this.prefs);
  final EconomyRepo repo;
  final Prefs prefs;

  EconomySnapshot? _snap;
  int? _seenLevel;
  int? _levelUp;
  bool _gone = false;

  static const _empty = EconomySnapshot(Bundle.empty, {}, 0, Crew.nobody, [], [], [], [], [], [], 0);

  EconomySnapshot get snap => _snap ?? _empty;
  bool get loaded => _snap != null;
  int get now => repo.clock().millisecondsSinceEpoch;
  int get hour => repo.clock().hour;
  int get level => snap.level;
  Crew get crew => snap.crew;
  Rhythm get rhythm => prefs.islandRhythm == 'relaxed' ? Rhythm.relaxed : Rhythm.standard;

  /// 0..1 on the way to the next academy level (1 at Lv.30).
  double get levelProgress {
    if (level >= kAcademyMax) return 1;
    final a = xpForLevel(level), b = xpForLevel(level + 1);
    return ((snap.xp - a) / (b - a)).clamp(0.0, 1.0);
  }

  int get xpToNext => level >= kAcademyMax ? 0 : math.max(0, xpForLevel(level + 1) - snap.xp);

  Future<void> refresh() async {
    final s = await repo.load();
    if (_gone) return;
    if (_seenLevel != null && s.level > _seenLevel!) _levelUp = s.level;
    _seenLevel = s.level;
    _snap = s;
    notifyListeners();
  }

  /// Where the friends stand right now, so that their drops fall beside them.
  Map<String, math.Point<int>> Function()? whereabouts;

  /// Lets everything arrive that is due and reads the island again.
  Future<ArrivalReport> arrive() async {
    final r = await repo.arrive(rhythm: rhythm, festivals: prefs.festivalOn, snowy: prefs.islandLook == IslandLook.snowyChristmas);
    await repo.friendDrops(at: whereabouts?.call() ?? const {});
    await refresh();
    return r;
  }

  /// Runs one trade and refreshes, also when the trade was refused.
  Future<T> act<T>(Future<T> Function(EconomyRepo r) trade) async {
    try {
      return await trade(repo);
    } finally {
      await refresh();
    }
  }

  /// The newest level that has not been celebrated yet, once.
  int? takeLevelUp() {
    final l = _levelUp;
    _levelUp = null;
    return l;
  }

  // ---- buildings
  Producer? building(int placementId) {
    for (final p in snap.buildings) {
      if (p.placementId == placementId) return p;
    }
    return null;
  }

  double auraFor(Producer p) => auraOn(p, snap.buildings, crew: crew, hour: hour);
  Rate rateFor(Producer p) => rateOf(p, aura: auraFor(p), crew: crew, hour: hour);
  Harvest harvestFor(Producer p) => harvestOf(p, snap.buildings, now, crew: crew, hour: hour);
  double progressOf(Producer p) => readiness(p, snap.buildings, now, crew: crew, hour: hour);

  /// The landscape pieces that brighten [p].
  List<Producer> auraSources(Producer p) => [
    for (final q in snap.buildings)
      if (resonates(p, q, crew)) q,
  ];

  /// The producing buildings an aura piece [p] brightens.
  List<Producer> served(Producer p) => [
    for (final q in snap.buildings)
      if (q.produces && resonates(q, p, crew)) q,
  ];

  /// Placement id -> what stands ready there.
  Map<int, Bundle> get ready => {
    for (final p in snap.buildings)
      if (harvestFor(p) case final h when !h.bundle.isEmpty) p.placementId: h.bundle,
  };

  /// What the resonance would be if [def] stood at (x, y): the bonus it gets as
  /// a producer, or how many producers it would brighten as a landscape piece.
  /// [moving] = the placement that is being moved, which does not count itself.
  ({double bonus, int served}) preview(BuildingDef def, int x, int y, {int? moving}) {
    final level = moving == null ? 1 : building(moving)?.level ?? 1;
    final g = snap.ground;
    final p = Producer(placementId: moving ?? -1, def: def, x: x, y: y, level: level, since: now, byPath: g != null && touchesPath(g, def, x, y));
    return (bonus: p.produces ? auraFor(p) : 0, served: p.role == Role.aura ? served(p).length : 0);
  }

  // ---- workshop
  int craftable(Recipe r) {
    var n = 99;
    for (final e in r.cost.amounts.entries) {
      n = math.min(n, snap.stock[e.key] ~/ e.value);
    }
    return n;
  }

  /// Finished things in the bag, in the order of the recipes.
  Map<String, int> get bag => {
    for (final r in [...recipes, ...festivalRecipes])
      if ((snap.goods[r.id] ?? 0) > 0) r.id: snap.goods[r.id]!,
  };

  /// What can be exchanged without taking anything an open order asks for.
  Map<String, int> get spare {
    final left = bag;
    for (final o in snap.orders) {
      for (final e in o.wants.entries) {
        if (left.containsKey(e.key)) left[e.key] = math.max(0, left[e.key]! - e.value);
      }
    }
    return left..removeWhere((_, n) => n == 0);
  }

  int get slots => workshopSlots(level);
  int get finishedJobs => snap.jobs.where((j) => j.ready(now)).length;
  int get deliverable => snap.orders.where((o) => o.canDeliver(snap.goods)).length;

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// "現在", "12 分鐘", "1 小時 5 分".
String waitText(int ms) {
  if (ms <= 0) return '現在';
  final m = (ms / 60000).ceil();
  if (m < 60) return '$m 分鐘';
  return m % 60 == 0 ? '${m ~/ 60} 小時' : '${m ~/ 60} 小時 ${m % 60} 分';
}
