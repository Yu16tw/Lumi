import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../core/audio_service.dart' show MotifMoment;
import '../core/perf.dart';
import '../core/cues.dart';
import '../core/db.dart' show kStarterDone;
import '../core/economy/first_loop.dart';
import '../core/economy/keepers.dart';
import '../core/economy/live.dart';
import '../core/dev_sandbox.dart';
import '../core/economy/repo.dart';
import '../core/economy/rules.dart';
import '../core/festival.dart';
import '../core/island.dart';
import '../core/look.dart';
import '../core/noel.dart';
import '../core/bonds.dart';
import '../core/cozy/covers.dart';
import '../core/cozy/rooms.dart' show decorName;
import '../core/cozy/wishes.dart';
import '../core/decor.dart';
import '../core/lore.dart';
import '../core/material_index.dart';
import '../widgets/bond_ui.dart';
import '../core/models.dart' show OccStatus;
import '../core/prefs.dart';
import '../core/services.dart';
import '../core/starter.dart';
import '../core/store.dart';
import '../core/tour_code.dart';
import '../core/visits.dart';
import '../widgets/visit_dialogs.dart';
import 'visit_link.dart';
import '../core/themes.dart';
import '../core/weather.dart';
import '../data.dart';
import '../island/island_game.dart';
import '../island/keeper_acts.dart' show keeperActs;
import '../island/resting_game.dart';
import '../widgets/fx.dart';
import '../island/roaming.dart' show everyLine;
import '../widgets/material_filter.dart';
import '../widgets/minimap.dart';
import 'atlas.dart';
import '../widgets/notice_ui.dart';
import '../widgets/res_ui.dart';
import '../widgets/book_button.dart';
import '../widgets/cover_card.dart';
import '../widgets/wish_sheet.dart';
import '../widgets/tour_card.dart';
import '../widgets/ui.dart';
import 'achievements.dart';
import 'blueprints.dart';
import 'codex.dart' show CodexScreen, RoundBack;
import 'friend_room.dart';
import 'ground_shelf.dart';
import 'handbook.dart';
import '../core/blueprints.dart';
import '../core/demo_layouts.dart';
import 'island_camera.dart';
import 'island_panels.dart';
import 'mailbox.dart';
import 'market.dart';
import 'minigame_greenhouse.dart';
import 'minigame_stargaze.dart';
import 'notes.dart';
import 'notice.dart';
import 'star_fishing.dart';
import '../widgets/shop_shelf.dart';
import 'workshop.dart';
import '../widgets/study.dart';

const kCatalogAsset = 'assets/world/buildings_catalog.json';

const _phaseChoices = <String, String>{'auto': '自動', 'dawn': '清晨', 'day': '白天', 'dusk': '黃昏', 'night': '星空'};

DayPhase? _phaseOf(String key) => switch (key) {
      'dawn' => DayPhase.dawn,
      'day' => DayPhase.day,
      'dusk' => DayPhase.dusk,
      'night' => DayPhase.night,
      _ => null,
    };

/// 雲海空島: the creatures' own island. Everything on the island itself is
/// painted by [IslandGame]; this screen only adds the floating panels.
class IslandScreen extends StatefulWidget {
  const IslandScreen({super.key, this.catalogJson});

  /// For tests: a catalog to use instead of the bundled one.
  final String? catalogJson;

  @override
  State<IslandScreen> createState() => _IslandScreenState();
}

enum _Shelf { owned, shop, terrain, paths }

class _IslandScreenState extends State<IslandScreen> {
  AppStore get store => Services.store;
  IslandRepo? _repo;
  IslandGame? _game;
  BuildingCatalog? _catalog;
  Map<String, int> _inv = {};
  int _starlight = 0;
  IslandLife? _life;
  Lore? _lore;
  BondBook? _bondBook;
  Set<String> _confidants = const {};
  DecorItem? _carrying;
  bool _revealing = false;
  Timer? _tick, _ears;
  String? _error;
  String? _selected; // selected creature id
  bool _build = false;
  _Shelf _shelf = _Shelf.owned;
  String? _shopCategory;
  Res? _material;
  ThemeSeries? _series;

  // ground editor
  Set<PathStyle> _styles = const {PathStyle.stone};
  BrushMode _mode = BrushMode.smear;
  bool _painting = false;

  /// An older island without a single building may ask for the opening square.
  bool _offerSquare = false;
  String _time = 'auto';
  bool _photo = false;
  int _tour = Prefs.tourDone;

  /// Is the welcome gift still waiting? Null until the database has answered.
  bool? _welcome;
  final _view = GlobalKey();

  // gesture state
  double _zoomAtStart = 1;
  Offset _lastFocal = Offset.zero;
  bool _draggingGhost = false;
  CreatureActor? _held;
  Timer? _cameraSave;

  @override
  void initState() {
    super.initState();
    _time = store.prefs.islandTime;
    _tour = store.prefs.tourStep;
    _load();
  }

  Future<void> _load() async {
    try {
      final json = widget.catalogJson ?? await rootBundle.loadString(kCatalogAsset);
      final catalog = BuildingCatalog.parse(json);
      final repo = IslandRepo(store.db, catalog, clock: store.clock);
      final fresh = await StarterLayout.applyIfNew(repo); // only a game that was created just now
      final snap = await repo.load();
      final offer = !fresh && await StarterLayout.canOffer(store.db);
      if (!mounted) return;
      final game = IslandGame(
        catalog: catalog,
        snapshot: snap,
        onPersistCamera: (x, y, z) {
          _cameraSave?.cancel();
          _cameraSave = Timer(const Duration(milliseconds: 600), () => repo.saveCamera(x, y, z));
        },
        onCreatureMoved: (id, x, y) => unawaited(repo.moveCreature(id, x, y)),
        onInteract: _interact,
        contextLines: _contextLines(),
        ownLines: _ownLines,
      )
        ..pixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3
        ..forcedPhase = _phaseOf(_time)
        ..saver = store.prefs.qualityMode == 'saver'
        ..farLowFps = store.prefs.farLowFps
        ..calm = store.prefs.reducedMotion
        ..weatherShown = store.prefs.weatherShown
        ..look = store.prefs.islandLook
        ..festival = store.prefs.festivalOn ? festivalAt(store.clock()) : null
        ..season = store.prefs.festivalOn ? seasonOf(store.clock()) : null
        ..particleDensity = store.prefs.particles / 100 * (store.prefs.reducedMotion ? 0.15 : 1)
        ..textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (_tour == 0 && await EconomyRepo(store.db, catalog, clock: store.clock).firstStep(store.db) == FirstStep.harvest) {
        // the very first look: down from the clouds to the square by the south coast
        final o = StarterLayout.originOf(snap.unlocked);
        game.openingShot(23.0 + o.$1, 24.0 + o.$2, lower: MediaQuery.sizeOf(context).height * 0.18);
      } else {
        game.arrive();
      }
      final seed = await _weatherSeed();
      if (!mounted) return;
      game.onSkit = (id) {
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) motifCue(id, MotifMoment.skit);
      };
      game.weatherOf = (forced) => weatherAt(store.clock(), seed, choice: weatherChoiceOf(store.prefs.weatherMode), forced: forced);
      unawaited(Services.audio?.scene(game.phase.name));
      if (game.festival != null) cue(Cue.festival);
      Perf.extra = () => '圖片 ${(game.textures.bytes / (1 << 20)).toStringAsFixed(0)} MB｜倍率 ${game.zoom.toStringAsFixed(2)}';
      // the fountain, the greenhouse and the cloud sea get louder when the camera is close
      _ears = Timer.periodic(const Duration(milliseconds: 700), (_) {
        final here = (ModalRoute.of(context)?.isCurrent ?? true) ? game.soundscape() : const <String, double>{};
        unawaited(Services.audio?.surroundings(here));
        final sky = store.prefs.weatherShown && (ModalRoute.of(context)?.isCurrent ?? true) ? game.weather : Weather.none;
        unawaited(Services.audio?.weather(rain: sky.rain, mist: sky.mist));
      });
      game.changes.addListener(_onGameChange);
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _repo = repo;
        _game = game;
        _inv = {...snap.inventory};
        _starlight = snap.starlight;
        _styles = {...snap.styles};
        _offerSquare = offer;
        _life = IslandLife(EconomyRepo(store.db, catalog, clock: store.clock), store.prefs)
          ..whereabouts = (() => {for (final a in game.actors) a.id: math.Point(a.x.floor(), a.y.floor())})
          ..addListener(_onLife);
      });
      try {
        _bondBook = await BondBook.load();
      } catch (e) {
        debugPrint('bond book: $e');
      }
      await _arrive(greet: true);
      await _welcomeWish();
      final welcome = await _life!.repo.welcomeWaiting;
      if (!mounted) return;
      setState(() => _welcome = welcome);
      if (_tour == 0 && snap.placements.isNotEmpty && snap.starter != kStarterDone) {
        // someone who has long moved in needs no guide, but does get the gift
        _setTour(Prefs.tourDone);
        if (welcome) await _claimWelcome();
      }
      _tick = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_arrive()));
      try {
        _lore = await Lore.load();
        if (kIsWeb) _fetchLetters();
      } catch (e) {
        debugPrint('lore: $e');
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// A friend's words: its lore, its daily round, and for close friends the
  /// hidden lines mixed into everyday talk.
  List<String> _ownLines(String id, String group, [String? key]) {
    if (group == 'routine') return _bondBook?.routine(id, key ?? '') ?? const [];
    return [
      ...?_lore?.linesOf(id, group, key),
      if ((group == 'time' || group == 'touch') && _confidants.contains(id)) ...?_bondBook?.secrets(id),
    ];
  }

  /// Hands out due rewards and puts the ornaments on the island.
  Future<void> _syncBonds() async {
    final repo = BondRepo(store.db, clock: store.clock);
    await repo.award();
    final confidants = await repo.confidants(), decor = await DecorRepo(store.db).load();
    if (!mounted) return;
    _confidants = confidants;
    _game?.decor = decor;
    final book = _bondBook, fresh = await repo.unseen();
    // the card waits for a quiet moment: not over a photo, a build or another page
    if (book == null || fresh.isEmpty || _revealing || !mounted || _photo || _build || _tour < Prefs.tourDone) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _revealing = true;
    await repo.markSeen();
    if (mounted) await showBondRewards(context, fresh, book);
    _revealing = false;
  }

  String _decorName(DecorItem d) => decorName(d, _bondBook);

  /// Everything collected, to set out near the middle of the view or to put away.
  Future<void> _openShelf() async {
    await _syncBonds();
    if (!mounted) return;
    final g = _game!;
    await showDecorShelf(context, items: () => g.decor, nameOf: _decorName, toggle: (d) async {
      final repo = DecorRepo(store.db);
      if (d.placed) {
        await repo.putAway(d);
      } else {
        final c = worldToGrid(g.cam);
        final spot = decorSpot(g.grid, math.Point(c.$1.floor(), c.$2.floor()), g.decor);
        if (spot == null) {
          _toast('島上暫時沒有空格子，先收著', warn: true);
          return;
        }
        cue(Cue.toggle);
        await repo.place(d, spot.x, spot.y);
      }
      await _syncBonds();
    });
  }

  Future<void> _tapDecor(DecorItem d) async {
    final action = await showDecorSheet(context, d, _decorName(d));
    if (action == null || !mounted) return;
    final repo = DecorRepo(store.db);
    switch (action) {
      case DecorAction.flip:
        await repo.place(d, d.x!, d.y!, flipped: !d.flipped);
      case DecorAction.putAway:
        await repo.putAway(d);
      case DecorAction.move:
        _carrying = d;
        _toast('點一下想放的空格子');
        return;
    }
    await _syncBonds();
  }

  Future<void> _setDown(DecorItem d, Offset at) async {
    _carrying = null;
    final g = _game!, c = g.cellAt(at);
    if (c == null || !decorFits(g.grid, c.x, c.y) || g.decor.any((o) => o.id != d.id && o.x == c.x && o.y == c.y)) {
      _toast('這裡放不下，先留在原處', warn: true);
      return;
    }
    cue(Cue.move);
    await DecorRepo(store.db).place(d, c.x, c.y);
    await _syncBonds();
  }

  /// The island's own seed, so that its weather is the same after a restart.
  Future<int> _weatherSeed() async {
    final rows = await store.db.query('economy_state', columns: ['value'], where: 'key = ?', whereArgs: ['seed']);
    return rows.isEmpty ? 7 : (rows.first['value'] as num).toInt();
  }

  void _toggleAmbience() {
    final on = !store.prefs.ambienceOn;
    final audio = Services.audio;
    unawaited(audio?.setAmbienceOn(on) ?? store.prefs.setAmbienceOn(on));
    _toast(on ? '環境音打開了' : '環境音關掉了，音樂和音效照常');
  }

  /// Lays out every sign the friends may use, once, so that the letters are there in time.
  void _fetchLetters() {
    final signs = {
      for (final l in [...everyLine, for (final a in keeperActs.values) ...a.lines, ...noelEveryLine, ..._contextLines(), for (final c in creatures) ...?_lore?.linesOfAll(c.id)]) ...l.runes,
    };
    TextPainter(text: TextSpan(text: String.fromCharCodes(signs), style: const TextStyle(fontSize: 12)), textDirection: TextDirection.ltr)
      ..layout(maxWidth: 1000)
      ..dispose();
  }

  void _onGameChange() {
    if (mounted) setState(() {});
  }

  @visibleForTesting
  IslandGame get gameForTest => _game!;

  // ------------------------------------------------------------ light management

  void _onLife() {
    if (!mounted) return;
    _syncGame();
    unawaited(_syncKeepers());
    setState(() => _starlight = _life!.snap.stock[Res.starlight]);
  }

  /// Who minds which building. Read again after every trade: a building that
  /// was stored or left out of a new layout lets its keeper go.
  Future<void> _syncKeepers() async {
    try {
      final all = await loadKeepers(store.db);
      if (mounted) _game?.keepers = {for (final k in all.values) k.friend: k.placementId};
    } catch (e) {
      debugPrint('keepers: $e');
    }
  }

  void _syncGame() {
    final l = _life!, g = _game!;
    g
      ..showFinds(l.snap.finds)
      ..harvests = l.ready
      ..auraRange = kAuraRange + (l.crew.has('vera') ? 1 : 0);
  }

  /// Reminder times of today that are still open: around them the friends hold
  /// their little scenes.
  List<DateTime> _due = const [];
  Future<void> _lookAhead() async {
    final now = store.clock();
    _due = [for (final o in await store.today()) if (o.status(now) == OccStatus.pending) o.at];
    _game?.holdTheatre = () {
      final t = store.clock();
      return _due.any((at) => at.difference(t).abs() < const Duration(minutes: 2));
    };
  }

  Future<void> _arrive({bool greet = false}) async {
    final l = _life;
    if (l == null || !mounted) return;
    // the clock may have crossed into dusk or morning while the island was open
    final game = _game;
    if (game != null && (ModalRoute.of(context)?.isCurrent ?? true)) unawaited(Services.audio?.scene(game.phase.name));
    try {
      await _lookAhead();
      final r = await l.arrive();
      if (!mounted) return;
      final news = [
        if (r.finds > 0) '${r.finds} 個發光的小東西（收在星光籃）',
        if (r.gifts > 0) '${r.gifts} 份驚喜小禮',
        if (r.letters > 0) '${r.letters} 封漂浮信件',
      ];
      if (r.letters > 0) cue(Cue.mail);
      if (news.isNotEmpty) _toast('雲海飄來了${news.join('、')}');
      await _syncBonds();
      if (greet) await showLevelUp(context, l);
    } catch (e) {
      debugPrint('island: $e');
    }
  }

  /// One trade with friendly words when it is not possible yet.
  Future<T?> _trade<T>(Future<T> Function(EconomyRepo r) f) async {
    try {
      final v = await _life!.act(f);
      if (mounted) await showLevelUp(context, _life!);
      return v;
    } on NotEnough catch (e) {
      cue(Cue.invalid);
      _toast('$e，慢慢收集就好', warn: true);
    } on IslandError catch (e) {
      cue(Cue.invalid);
      _toast(e.message, warn: true);
    }
    return null;
  }

  Res _mainRes(Bundle b) => Res.values.lastWhere((r) => b[r] > 0, orElse: () => Res.starlight);
  String _plus(Bundle b) => [
        for (final r in Res.values)
          if (b[r] > 0) '${resNames[r]} +${b[r]}',
      ].join('　');

  Future<void> _harvest(int id) async {
    final b = await _trade((r) => r.collect(id));
    if (b == null || b.isEmpty) return;
    cue(Cue.harvest);
    _game?.popAtPlacement(id, _plus(b), _mainRes(b));
  }

  /// 星光籃／收成魔法陣: one tap brings in every find, everything the friends
  /// are keeping and, once the circle is learnt, every ready building.
  Future<void> _collectBasket() async {
    final l = _life!, g = _game!;
    final circle = l.level >= kHarvestCircleLevel;
    final kept = l.snap.finds.isNotEmpty;
    final each = circle ? l.ready : const <int, Bundle>{};
    if (!kept && each.isEmpty) {
      if (circle) return _toast('大家都還在努力，等等再來收成');
      cue(Cue.invalid);
      return _toast('學院 Lv.$kHarvestCircleLevel 就會學會一鍵收成魔法陣，現在先點建築上的泡泡收成吧');
    }
    final box = _basketKey.currentContext?.findRenderObject() as RenderBox?;
    final from = box?.localToGlobal(box.size.center(Offset.zero)) ?? MediaQuery.sizeOf(context).center(Offset.zero);
    var sum = Bundle.empty;
    if (kept) sum += await _trade((r) => r.emptyBasket()) ?? Bundle.empty;
    if (each.isNotEmpty) {
      final b = await _trade((r) => r.collectAll());
      if (b != null && !b.isEmpty) {
        sum += b;
        for (final e in each.entries.take(12)) {
          g.popAtPlacement(e.key, _plus(e.value), _mainRes(e.value));
        }
      }
    }
    if (sum.isEmpty || !mounted) return;
    cue(Cue.harvest);
    _starsToBar(from, sum);
    _toast('收進星光籃：${_plus(sum)}');
  }

  /// Soft arcs of light from [from] into the matching places of the resource bar.
  void _starsToBar(Offset from, Bundle got) {
    final bar = _barKey.currentContext?.findRenderObject() as RenderBox?;
    if (bar == null || !bar.hasSize) return;
    flyStars(context, from: from, calm: store.prefs.reducedMotion, to: [
      for (final (i, r) in Res.values.indexed)
        if (got[r] > 0) (at: bar.localToGlobal(Offset(bar.size.width * (i + 0.5) / Res.values.length, bar.size.height / 2)), color: resColors[r]!),
    ]);
  }

  /// One tap on a friend: everything it kept, a happy hop and a thank you.
  Future<void> _takeFrom(CreatureActor a) async {
    final g = _game!;
    touch(Feel.light);
    unawaited(g.pet(a));
    final b = await _trade((r) => r.pickUpFrom(a.id));
    if (b == null || b.isEmpty) return;
    cue(Cue.catchStar);
    g.popAtFriend(a, _plus(b), _mainRes(b));
  }

  final _basketKey = GlobalKey(), _barKey = GlobalKey();

  Future<void> _upgrade(int id) async {
    final l = await _trade((r) => r.upgrade(id));
    if (l == null) return;
    cue(Cue.upgrade);
    final g = _game!, old = g.grid.placements[id];
    if (old != null) g.grid.placements[id] = old.withLevel(l);
    g.popAtPlacement(id, 'Lv.$l ${levelSparkle[l - 1]}', Res.shard);
  }

  Future<void> _assign(String friend, bool working) async {
    final done = await _trade((r) => r.setWorking(friend, working).then((_) => true));
    if (done != true) return;
    voiceCue(friend, 'happy');
    final name = friendSpecs[friend]!.nameZh;
    _toast(working ? '$name 開心地去幫忙了' : '$name 去散步了，想牠幫忙再叫牠就好');
  }

  // ------------------------------------------------------------ first visit
  bool get _touring => _tour < Prefs.tourDone;

  FirstStep get _first => _life?.snap.first ?? FirstStep.none;

  /// The guide of a new game: one round of play, with only what it needs on screen.
  bool get _quiet => _touring && _first.running;

  /// Moves the guide on when the thing it talks about has happened.
  void _tourDid(int step) {
    // the first round follows what has happened in the game, not these steps
    if (_tour != step || (step > 0 && _first.running)) return;
    _setTour(step + 1);
    cue(step + 1 == Prefs.tourDone ? Cue.levelUp : Cue.craftDone);
    if (step + 1 == Prefs.tourDone) _toast('引導完成！這座島是你的了，慢慢玩就好');
  }

  void _setTour(int step) {
    unawaited(store.prefs.setTourStep(step));
    setState(() => _tour = step);
  }

  Future<void> _claimWelcome() async {
    final b = await _trade((r) => r.claimWelcome());
    if (!mounted) return;
    setState(() => _welcome = false);
    if (b != null && !b.isEmpty) {
      cue(Cue.gift);
      _toast('收下見面禮：${_plus(b)}');
    }
    _tourDid(0);
  }

  void _visitFriend() {
    final g = _game!, c = worldToGrid(g.cam);
    final near = g.actors.toList()
      ..sort((a, b) => ((a.x - c.$1).abs() + (a.y - c.$2).abs()).compareTo((b.x - c.$1).abs() + (b.y - c.$2).abs()));
    if (near.isNotEmpty) g.flyTo(near.first.x, near.first.y);
  }

  int? get _house {
    for (final p in _game!.grid.placements.values) {
      if (p.defId == 'cream_cloud_house') return p.id;
    }
    return null;
  }

  Future<void> _harvestFirst() async {
    final id = _house;
    if (id == null) return;
    _game!.showBuilding(id);
    await _harvest(id);
  }

  /// Build mode with the spare house already held over a free spot.
  void _placeFirst() {
    final def = _catalog!['cream_cloud_house']!, g = _game!;
    _setBuild(true);
    final c = worldToGrid(g.cam);
    final cx = c.$1.floor(), cy = c.$2.floor();
    for (var r = 0; r < 14; r++) {
      for (var dy = -r; dy <= r; dy++) {
        for (var dx = -r; dx <= r; dx++) {
          if (math.max(dx.abs(), dy.abs()) != r || g.grid.check(def, cx + dx, cy + dy) != PlaceProblem.none) continue;
          g.setGhost(def, x: cx + dx, y: cy + dy);
          setState(() {});
          return;
        }
      }
    }
    g.setGhost(def);
    setState(() {});
  }

  Future<void> _firstRoundDone() async {
    await _life!.act((r) => r.firstPlaced());
    if (!mounted) return;
    _setBuild(false);
    _setTour(Prefs.tourDone);
    cue(Cue.levelUp);
    celebrate(context, title: '第一顆雲朵糖，完成！');
    _toast('這座島是你的了，慢慢玩就好');
  }

  Widget _skipCard(int step, List<(String, Key, VoidCallback)> actions) => TourCard(
        steps: loopSteps,
        step: step,
        onSkip: _skipTour,
        actions: actions,
      );

  Widget _loopCard() => switch (_first) {
        FirstStep.harvest => _skipCard(1, [('幫我收成', const Key('loop-harvest'), () => unawaited(_harvestFirst()))]),
        FirstStep.craft || FirstStep.making => _skipCard(2, [('打開工坊', const Key('loop-workshop'), () => unawaited(_openWorkshop()))]),
        FirstStep.deliver => _skipCard(3, [('打開訂單板', const Key('loop-orders'), () => unawaited(_openWorkshop(tab: 1)))]),
        _ => _skipCard(4, [('帶我去擺放', const Key('loop-place'), _placeFirst)]),
      };

  void _skipTour() {
    cue(Cue.closeSheet);
    _setTour(Prefs.tourDone);
    _toast('好的，想再看一次可以到「設定」重播引導');
  }

  Widget _tourCard() => _tour > 0 && _first.running
      ? _loopCard()
      : TourCard(
        steps: _first.running ? loopSteps : tourSteps,
        step: _tour,
        gift: _tour == 0 && _welcome == true,
        onSkip: _skipTour,
        actions: switch (_tour) {
          0 => [(_welcome == true ? '收下見面禮' : '開始逛逛', const Key('tour-claim'), () => unawaited(_claimWelcome()))],
          1 => [('帶我去擺放', const Key('tour-build'), () => _setBuild(true))],
          2 => [('帶我去找牠', const Key('tour-friend'), _visitFriend)],
          _ => [
              ('手札', const Key('tour-notes'), () => unawaited(_openNotes())),
              ('訂單板', const Key('tour-orders'), () => unawaited(_openWorkshop(tab: 1))),
            ],
        },
      );

  Future<void> _openNotes() async {
    _tourDid(3);
    await Navigator.of(context).push(fadeRoute(const NotesScreen()));
  }

  // ------------------------------------------------------------ small wishes
  WishRepo? _wishes;

  /// The page of a wish is open, or its friend is being kept company.
  bool _wishing = false;

  /// For a wish of a picture: whether one was taken once the camera is put away.
  Completer<bool>? _picture;
  bool _shot = false;

  /// Once each time the island opens a friend may drop by; not during the guide.
  Future<void> _welcomeWish() async {
    try {
      final repo = _wishes = WishRepo(_life!.repo, await WishBook.load());
      _showWishers(_touring ? await repo.waiting() : await repo.arrive());
    } catch (e) {
      debugPrint('wishes: $e');
    }
  }

  void _showWishers(List<Visit> visits) {
    if (mounted) _game?.wishers = {for (final v in visits) v.wish.friend};
  }

  Future<void> _openWishes() async {
    final repo = _wishes;
    if (repo == null || _wishing) return;
    _wishing = true;
    cue(Cue.openSheet);
    final g = _game!;
    try {
      await showWishSheet(
        context,
        repo: repo,
        onWalk: (id, friend) async {
          final a = g.actor(friend);
          if (a != null) g.walkToBuilding(a, id);
          g.showBuilding(id);
          await Future<void>.delayed(_together);
        },
        onSit: (friend) async {
          final a = g.actor(friend);
          if (a != null) {
            g.flyTo(a.x, a.y);
            a.show(Sign.heart, 2);
          }
          await Future<void>.delayed(_together);
        },
        onPlay: _playForWish,
        onPhoto: () {
          _picture = Completer<bool>();
          _shot = false;
          _openCamera();
          return _picture!.future;
        },
        onChanged: () => _wishesChanged(repo),
      );
    } catch (e) {
      debugPrint('wish: $e');
    } finally {
      _wishing = false;
    }
  }

  /// A moment side by side before the postcard comes.
  static const _together = Duration(milliseconds: 2200);

  Future<void> _wishesChanged(WishRepo repo) async {
    if (!mounted) return;
    store.bonds = {for (final b in await store.db.query('creature_bonds')) b['creature'] as String: b['affinity'] as int};
    store.touch();
    _showWishers(await repo.waiting());
    if (!mounted) return;
    await _life?.refresh();
    await _syncBonds();
  }

  /// Any of the little games will do; true once a round was played.
  Future<bool> _playForWish() async {
    if (!mounted) return false;
    final pick = await showModalBottomSheet<Minigame>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Lumi.cream,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('玩哪一個好呢？', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Lumi.ink)),
            const SizedBox(height: 10),
            for (final m in Minigame.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  key: Key('wish-play-${m.name}'),
                  style: OutlinedButton.styleFrom(foregroundColor: Lumi.ink, minimumSize: const Size(0, 48)),
                  onPressed: () => Navigator.pop(c, m),
                  child: Text(minigameNames[m]!),
                ),
              ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return false;
    final before = await _rounds(pick);
    await _play(pick);
    return await _rounds(pick) > before;
  }

  /// Rounds ever played of [g].
  Future<int> _rounds(Minigame g) async {
    final rows = await store.db.query('minigame_records', columns: ['plays'], where: 'game = ?', whereArgs: [g.name]);
    return rows.isEmpty ? 0 : rows.first['plays'] as int;
  }

  // ------------------------------------------------------------ more to do
  Future<void> _play(Minigame g) async {
    cue(Cue.openSheet);
    await Navigator.of(context).push(fadeRoute(switch (g) {
      Minigame.stargaze => StargazeScreen(life: _life!),
      Minigame.greenhouse => GreenhouseScreen(life: _life!),
      Minigame.starfishing => StarFishingScreen(life: _life!),
    }));
    if (mounted) _syncGame();
  }

  Future<void> _openMarket() async {
    cue(Cue.openSheet);
    await Navigator.of(context).push(fadeRoute(const MarketScreen()));
    await _backHome();
  }

  Future<void> _openRoom(String friend) async {
    cue(Cue.openSheet);
    await Navigator.of(context).push(fadeRoute(FriendRoomScreen(id: friend)));
    await _backHome();
  }

  /// After pages that may have spent starlight or moved an ornament.
  Future<void> _backHome() async {
    if (!mounted) return;
    await _life?.refresh();
    await _syncBonds();
  }

  Future<void> _openBlueprints() async {
    cue(Cue.openSheet);
    if (_build) _setBuild(false);
    final changed = await Navigator.of(context).push<bool>(fadeRoute(BlueprintScreen(life: _life!, unlocked: {..._game!.grid.unlocked})));
    if (changed != true || !mounted) return;
    final snap = await _repo!.load();
    if (!mounted) return;
    _game!.rebuild(snap.placements, ground: snap.ground);
    setState(() => _inv = {...snap.inventory});
    await _life!.refresh();
  }

  void _openCamera() {
    cue(Cue.openSheet);
    if (_build) _setBuild(false);
    ScaffoldMessenger.of(context).removeCurrentSnackBar(); // the picture is only the island
    final g = _game!;
    g
      ..following = false
      ..selectedPlacement = null
      ..photoMode = true;
    setState(() {
      _selected = null;
      _photo = true;
    });
  }

  /// Frames collected so far; anyone who already earned one gets it here too.
  Future<List<Frame>> _myFrames() async {
    final life = _life;
    if (life == null) return const [];
    final demos = DemoRepo(BlueprintRepo(life.repo));
    await demos.award();
    final mine = await demos.earned();
    return [
      for (final f in allFrames)
        if (mine.contains(f.key)) f,
    ];
  }

  void _closeCamera() {
    cue(Cue.closeSheet);
    _game!
      ..posing(null)
      ..photoMode = false
      ..weatherShown = store.prefs.weatherShown
      ..forcedPhase = _phaseOf(_time);
    setState(() => _photo = false);
    _picture?.complete(_shot);
    _picture = null;
  }

  /// Things waiting for the star basket.
  int get _pending {
    final l = _life;
    if (l == null || !l.loaded) return 0;
    return l.snap.finds.length + (l.level >= kHarvestCircleLevel ? l.ready.length : 0);
  }

  void _toggleMinimap() {
    cue(Cue.toggle);
    unawaited(store.prefs.setMinimapOpen(!store.prefs.minimapOpen));
    setState(() {});
  }

  void _nextTime() {
    final keys = _phaseChoices.keys.toList(), v = keys[(keys.indexOf(_time) + 1) % keys.length];
    final game = _game!;
    store.prefs.setIslandTime(v);
    game.forcedPhase = _phaseOf(v);
    setState(() => _time = v);
    unawaited(Services.audio?.scene(game.phase.name, manual: true));
    _toast('時段：${_phaseChoices[v]}');
  }

  Future<void> _more() async {
    cue(Cue.openSheet);
    final l = _life!;
    final circle = l.level >= kHarvestCircleLevel;
    final now = store.clock(), festivals = store.prefs.festivalOn;
    // the card opens the room of the friend that stands on it
    final host = coversFor(now, festivals: festivals).firstWhere((v) => v.kind == CoverKind.room).friend;
    final pick = await showModalBottomSheet<VoidCallback>(
      context: context,
      backgroundColor: Lumi.cream,
      isScrollControlled: true,
      shape: const StudyBorder(cut: 14),
      builder: (c) => MoreSheet(
        header: Column(children: [
          CoverCards(
            now: now,
            festivals: festivals,
            onSeason: () => Navigator.pop<VoidCallback>(c, () => unawaited(Navigator.of(context).push(fadeRoute(const HandbookScreen(chapter: 6))))),
            onMarket: () => Navigator.pop<VoidCallback>(c, () => unawaited(_openMarket())),
            onRoom: () => Navigator.pop<VoidCallback>(c, () => unawaited(_openRoom(host))),
          ),
          const SizedBox(height: 10),
          LevelCard(
              life: l,
              zones: _game!.grid.unlocked.length,
              onTap: () {
                Navigator.pop(c);
                _levelHint();
              }),
        ]),
        sections: {
          '照顧小島': [
            MoreEntry('harvest-all', circle ? '收成魔法陣' : '星光籃', circle ? '建築、發現和夥伴保管的一次收好' : '收下發現和夥伴保管的；Lv.$kHarvestCircleLevel 起連建築一起收',
                Icons.auto_fix_high_rounded, const Color(0xFF6F8F6A), () => unawaited(_collectBasket()), badge: _pending),
            MoreEntry('open-workshop', '工坊', '合成小禮物', Icons.science_rounded, const Color(0xFFB27650), () => unawaited(_openWorkshop()), badge: l.finishedJobs),
            MoreEntry('open-orders', '訂單板', '把做好的交出去', Icons.assignment_rounded, const Color(0xFF6F869C), () => unawaited(_openWorkshop(tab: 1)), badge: l.deliverable),
            MoreEntry('open-mailbox', '漂浮信箱', '信件與小禮', Icons.markunread_mailbox_rounded, const Color(0xFFB0705F), () => unawaited(_openMailbox()),
                badge: l.snap.newLetters + l.snap.gifts.length),
            MoreEntry('open-friends', '夥伴', '看看大家正在做什麼', Icons.pets_rounded, const Color(0xFF8A84C9), () => unawaited(_openFriends())),
            MoreEntry('open-wishes', '來坐坐的朋友', _game!.wishers.isEmpty ? '椅子空著，曬著太陽' : '有朋友來坐坐，聽聽牠想做什麼',
                Icons.chair_rounded, const Color(0xFFC9788F), () => unawaited(_openWishes())),
            MoreEntry('open-blueprints', '空島藍圖', '三組擺設，一鍵切換', Icons.dashboard_customize_rounded, const Color(0xFF6F869C), () => unawaited(_openBlueprints())),
          ],
          '玩一下': [
            MoreEntry('play-starfishing', minigameNames[Minigame.starfishing]!, '慢慢釣・星光與漂流瓶', Icons.phishing_rounded, const Color(0xFF6D7FB8), () => unawaited(_play(Minigame.starfishing))),
            MoreEntry('play-stargaze', '接流星', '約一分鐘・星光與碎片', Icons.auto_awesome_rounded, const Color(0xFF8A6242), () => unawaited(_play(Minigame.stargaze))),
            MoreEntry('play-greenhouse', '晨露澆水', '約一分鐘・星露與花瓣', Icons.local_florist_rounded, const Color(0xFF6CB394), () => unawaited(_play(Minigame.greenhouse))),
            MoreEntry('open-camera', '明信片相機', '拍一張拍立得', Icons.photo_camera_rounded, const Color(0xFFB0705F), _openCamera),
            MoreEntry('share-island', '分享我的空島', '產生觀光分享碼', Icons.ios_share_rounded, const Color(0xFF6F869C), () => unawaited(_shareIsland())),
            MoreEntry('visit-island', '拜訪朋友的島', '貼上分享碼去逛逛', Icons.travel_explore_rounded, const Color(0xFF6CB394), () => unawaited(_visitIsland())),
          ],
          '收藏': [
            MoreEntry('open-market', '雲海小市集', '擺飾和樂譜，一直都在架上', Icons.storefront_rounded, const Color(0xFFB27650), () => unawaited(_openMarket())),
            MoreEntry('decor-shelf', '小擺飾櫃', '紀念品與市集帶回來的擺飾', Icons.inventory_2_outlined, const Color(0xFF8A6242), () => unawaited(_openShelf())),
            MoreEntry('visit-book', '來訪紀念簿', '收下朋友的回饋碼', Icons.favorite_rounded, const Color(0xFFC9788F), () => unawaited(_visitBook())),
            MoreEntry('open-achievements', '成就牆', '一起走過的里程碑', Icons.emoji_events_rounded, const Color(0xFFE0A33E),
                () => unawaited(Navigator.of(context).push(fadeRoute(const AchievementScreen())))),
          ],
          '設定': [
            MoreEntry('toggle-minimap', '小地圖', store.prefs.minimapOpen ? '顯示中・點一下收起' : '已收起・點一下打開', Icons.map_rounded, const Color(0xFF6F869C), _toggleMinimap),
            MoreEntry('island-time', '時段', '${_phaseChoices[_time]}・點一下換下一個', Icons.wb_sunny_rounded, const Color(0xFFE0A33E), _nextTime),
            MoreEntry('toggle-look', kSnowyName, store.prefs.islandLook == IslandLook.snowyChristmas ? '下雪中・點一下收起' : '披上雪景・隨時可以收起',
                Icons.ac_unit_rounded, const Color(0xFF8A84C9), () => unawaited(_toggleLook())),
            MoreEntry('toggle-ambience', '環境音', store.prefs.ambienceOn ? '風聲雨聲・點一下關掉' : '已關掉・點一下打開',
                store.prefs.ambienceOn ? Icons.graphic_eq_rounded : Icons.volume_off_rounded, const Color(0xFF6F869C), _toggleAmbience),
          ],
        },
      ),
    );
    if (mounted) pick?.call();
  }

  Future<void> _openFriends() async {
    await Navigator.of(context).push(fadeRoute(const CodexScreen(tab: 1)));
    // hearts, posts and ornaments may have changed meanwhile
    await _backHome();
  }

  /// 0..1: the cream mist that hides the island while it changes clothes.
  double _veil = 0;
  static const _veilIn = Duration(milliseconds: 350), _veilOut = Duration(milliseconds: 600);

  Future<void> _toggleLook() async {
    final on = store.prefs.islandLook == IslandLook.none, next = on ? IslandLook.snowyChristmas : IslandLook.none;
    await store.prefs.setIslandLook(next);
    final game = _game;
    if (!mounted || game == null) return;
    if (on) {
      cue(Cue.festival);
      unawaited(_learnSnow());
    }
    if (store.prefs.reducedMotion) {
      game.look = store.prefs.islandLook;
      setState(() {});
      return;
    }
    setState(() => _veil = 1);
    await Future<void>.delayed(_veilIn);
    if (!mounted) return;
    // whatever was chosen last, also after two quick taps
    game.look = store.prefs.islandLook;
    setState(() => _veil = 0);
  }

  /// The first snow teaches hot cocoa and the snow lantern.
  Future<void> _learnSnow() async {
    try {
      final fresh = await _life?.act((r) => r.learnSnow()) ?? const <Recipe>[];
      if (mounted && fresh.isNotEmpty) _toast('學會了${fresh.map((r) => '「${r.nameZh}」').join('和')}，工坊隨時能做');
    } catch (e) {
      // the next visit learns them (EconomyRepo.arrive)
      debugPrint('snow recipes: $e');
    }
  }

  VisitsRepo get _visits => VisitsRepo(store.db, clock: store.clock);

  Future<void> _shareIsland() async {
    final g = _game!, visits = _visits;
    final profile = await visits.profile();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => ShareIslandDialog(
        profile: profile,
        rename: visits.rename,
        renewUid: visits.renewUid,
        codeFor: (uid, name) => encodeTour(TourIsland(
          uid: uid,
          name: name,
          unlocked: g.grid.unlocked,
          ground: g.grid.ground,
          placements: g.grid.placements.values.toList(),
          friends: {for (final a in g.actors) a.id: math.Point(a.x.floor(), a.y.floor())},
          time: _time,
          weather: store.prefs.weatherMode,
          look: store.prefs.islandLook,
        )),
      ),
    );
  }

  Future<void> _visitBook() async {
    final visits = _visits, hearts = await _visits.received();
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (_) => VisitBookDialog(hearts: hearts, receive: visits.receive));
  }

  Future<void> _visitIsland() async {
    final catalog = _catalog!, visits = _visits, saved = await _visits.saved();
    if (!mounted) return;
    final pick = await showDialog<VisitPick>(context: context, builder: (_) => VisitCodeDialog(catalog: catalog, saved: saved, forget: visits.forget));
    if (pick == null || !mounted) return;
    final json = widget.catalogJson;
    await openVisit(Navigator.of(context),
        island: pick.island,
        code: pick.code,
        catalog: catalog,
        visits: visits,
        prefs: store.prefs,
        friend: _game!.companionId ?? kTourFriends.first,
        home: (_) => IslandScreen(catalogJson: json));
  }

  Future<void> _openWorkshop({int tab = 0}) async {
    cue(Cue.openSheet);
    if (tab == 1) _tourDid(3);
    await Navigator.of(context).push(fadeRoute(WorkshopScreen(life: _life!, tab: tab)));
    if (!mounted) return;
    // a note from the workshop must not lie over the guide's button
    if (_quiet) ScaffoldMessenger.of(context).removeCurrentSnackBar();
    _syncGame();
  }

  Future<void> _openMailbox() async {
    cue(Cue.openSheet);
    await Navigator.of(context).push(fadeRoute(MailboxScreen(
      life: _life!,
      lore: _lore,
      onOpenOrders: () => Navigator.of(context).pushReplacement(fadeRoute(WorkshopScreen(life: _life!, tab: 1))),
    )));
    if (mounted) _syncGame();
  }

  @override
  void dispose() {
    unawaited(Services.audio?.stopScene());
    _picture?.complete(false);
    Perf.extra = null;
    _tick?.cancel();
    _ears?.cancel();
    _life
      ?..removeListener(_onLife)
      ..dispose();
    _cameraSave?.cancel();
    _game?.changes.removeListener(_onGameChange);
    final g = _game;
    final r = _repo;
    if (g != null && r != null) {
      g.skipOpening(); // never remember a place half way down
      final c = worldToGrid(g.cam);
      unawaited(r.saveCamera(c.$1, c.$2, g.zoom));
    }
    super.dispose();
  }

  List<String> _contextLines() {
    final open = store.reminders.where((r) => r.active).length;
    final name = store.prefs.nickname;
    return [
      if (name.isNotEmpty) '$name，今天也要好好照顧自己喔',
      if (open > 0) '星光委託所裡有 $open 件委託在陪著你',
      '星光是完成委託時攢下來的，慢慢來就好',
    ];
  }

  bool _napping(String id) => _game?.napping(id) ?? false;

  Future<bool> _interact(String id, String kind) async {
    final r = _repo;
    if (r == null) return false;
    switch (kind) {
      case 'pet':
        voiceCue(id, _napping(id) ? 'sleep' : 'pet');
        // a sleeping friend is left to its breathing; a reminder about to ring keeps quiet too
        if (!_napping(id) && !_photo && !(_game?.holdTheatre?.call() ?? false)) motifCue(id, MotifMoment.pet);
        _tourDid(2);
      case 'snack':
        cue(Cue.feedToss);
        cue(Cue.feedEat);
      case 'building':
        voiceCue(id, _napping(id) ? 'sleep' : 'happy');
    }
    final bonded = await r.interact(id);
    if (bonded) {
      store.bonds[id] = (store.bonds[id] ?? 0) + 1;
      store.touch();
    }
    return bonded;
  }

  Future<void> _refreshStarlight() async {
    await _life?.refresh();
    if (_life == null) {
      final s = await IslandRepo.starlightOf(store.db);
      if (mounted) setState(() => _starlight = s);
    }
  }

  void _toast(String text, {bool warn = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        // never on top of the guide and its buttons
        margin: _touring ? EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.sizeOf(context).height * 0.42 + 24) : null,
        backgroundColor: warn ? const Color(0xFFF59AB5) : Lumi.deepLavender,
        content: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
        duration: const Duration(seconds: 2),
      ));
  }

  /// Not enough starlight: say exactly how much is missing and offer the way
  /// to earn it. The balance is never allowed to go below zero.
  Future<void> _shortfall(int needed) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Lumi.cream,
        shape: const StudyBorder(cut: 8, side: BorderSide(color: Wood.line)),
        title: const Text('星光還不夠喔', style: TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const CompanionFace(creature: 'chichiro', expression: 'curious', size: 64),
          const SizedBox(height: 12),
          Text('需要 $needed 星光，現在有 $_starlight，\n還差 ${needed - _starlight} 星光。',
              textAlign: TextAlign.center, style: const TextStyle(color: Lumi.inkSoft, height: 1.5)),
          const SizedBox(height: 6),
          const Text('收成、交訂單或完成星光委託所的委託都能攢星光，不用急～',
              textAlign: TextAlign.center, style: TextStyle(color: Lumi.inkSoft, fontSize: 13)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('好的')),
          FilledButton(
            key: const Key('go-notice'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB0705F)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('去星光委託所'),
          ),
        ],
      ),
    );
    if (go == true && mounted) {
      await Navigator.of(context).push(fadeRoute(const StarryNoticeScreen()));
      await _refreshStarlight();
    }
  }

  Future<void> _unlockDialog(String zone) async {
    final game = _game!;
    if (!zoneNames.containsKey(zone)) return;
    final cost = zoneCost(zone, game.grid.unlocked);
    final can = canUnlockZone(zone, game.grid.unlocked);
    final grant = _catalog!.zoneGrants[zone];
    final grantName = grant == null ? null : _catalog![grant]?.nameZh;
    final corner = zoneTier(zone) == ZoneTier.secret;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Lumi.cream,
        shape: const StudyBorder(cut: 8, side: BorderSide(color: Wood.line)),
        title: Text(zoneNames[zone] ?? zone, style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(corner ? '秘境・雲海深處' : '新的土地・12 × 12 格',
              style: const TextStyle(color: Lumi.inkSoft, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Text('吹散雲海需要 $cost 星光（目前 $_starlight）', style: const TextStyle(color: Lumi.ink)),
          if (grantName != null) ...[
            const SizedBox(height: 6),
            Text('${corner ? '稀有' : '主題'}建築獎勵：$grantName', style: const TextStyle(color: Lumi.ink)),
          ],
          if (!can) ...[
            const SizedBox(height: 10),
            const Text('要先解鎖相鄰的區域，雲海才散得開喔', style: TextStyle(color: Color(0xFFD9708F))),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('再想想')),
          if (can)
            FilledButton(
              key: const Key('unlock-zone'),
              style: FilledButton.styleFrom(backgroundColor: Lumi.deepLavender),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('吹散雲海'),
            ),
        ],
      ),
    );
    if (ok != true) return;
    if (_starlight < cost) return _shortfall(cost);
    try {
      final granted = await _repo!.unlockZone(zone);
      game.unlockZone(zone);
      cue(Cue.zone);
      if (mounted) celebrate(context, title: '「${zoneNames[zone]}」的雲海散開了', color: const Color(0xFFD9C9F2));
      if (granted != null) _inv[granted] = (_inv[granted] ?? 0) + 1;
      await _refreshStarlight();
      _toast(granted == null
          ? '「${zoneNames[zone]}」的雲海散開了！'
          : '「${zoneNames[zone]}」的雲海散開了！獲得 ${_catalog![granted]?.nameZh}');
    } on InsufficientStarlight catch (e) {
      await _refreshStarlight();
      await _shortfall(e.needed);
    } on IslandError catch (e) {
      _toast(e.message, warn: true);
    }
  }

  Future<void> _buy(BuildingDef d) async {
    if (_starlight < d.cost) return _shortfall(d.cost);
    try {
      await _repo!.buy(d.id);
      _inv[d.id] = (_inv[d.id] ?? 0) + 1;
      await _refreshStarlight();
      _toast('${d.nameZh} 收進收藏了');
      setState(() => _shelf = _Shelf.owned);
    } on InsufficientStarlight catch (e) {
      await _refreshStarlight();
      await _shortfall(e.needed);
    } on IslandError catch (e) {
      _toast(e.message, warn: true);
    }
  }

  int _available(String id) => (_inv[id] ?? 0) - (_game?.grid.placedCount(id) ?? 0);

  Future<void> _confirmPlace() async {
    final g = _game!;
    final d = g.ghostDef;
    if (d == null) return;
    if (g.ghostProblem != PlaceProblem.none) {
      cue(Cue.invalid);
      _toast(placeProblemText[g.ghostProblem]!, warn: true);
      return;
    }
    try {
      final moving = g.movingPlacement;
      if (moving != null) {
        await _repo!.move(moving, g.ghostX, g.ghostY, flipped: g.ghostFlip);
        final old = g.grid.placements[moving]!;
        g.applyPlacement(old.moved(g.ghostX, g.ghostY, flip: g.ghostFlip), isMove: true);
      } else {
        final p = await _repo!.place(d.id, g.ghostX, g.ghostY, flipped: g.ghostFlip);
        g.applyPlacement(p);
      }
      g.setGhost(null);
      g.selectedPlacement = null;
      cue(moving == null ? Cue.place : Cue.move);
      if (moving == null && _quiet && _first == FirstStep.place) {
        await _firstRoundDone();
      } else if (moving == null && _tour == 1) {
        // back to the island, where the next step of the guide waits
        _setBuild(false);
        _tourDid(1);
      }
      await _life?.refresh();
      if (mounted) setState(() {});
    } on IslandError catch (e) {
      _toast(e.message, warn: true);
    }
  }

  Future<void> _storePlacement(int id) async {
    await _repo!.store(id);
    _game!
      ..removePlacement(id)
      ..selectedPlacement = null;
    cue(Cue.recall);
    await _life?.refresh();
    _toast('收回收藏了，等級會留著，隨時可以再擺');
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------ ground editor

  void _pickBrush(GroundBrush? b) {
    cue(Cue.select);
    _game!
      ..setGhost(null)
      ..selectedPlacement = null
      ..brush = b;
    setState(() {});
  }

  /// Writes the finished stroke down; the island already shows it.
  Future<void> _commitStroke() async {
    final g = _game!, done = g.endStroke();
    if (done.isEmpty) {
      _tellProblem();
      return;
    }
    cue(Cue.paint);
    await _storeStroke(done);
  }

  void _tellProblem() {
    final problem = _game!.strokeProblem;
    if (problem == GroundProblem.none) return;
    cue(Cue.invalid);
    _toast(groundProblemText[problem]!, warn: true);
  }

  Future<void> _applyZone() async {
    final done = _game!.applyZone();
    setState(() {});
    if (done.isEmpty) return _tellProblem();
    cue(Cue.paint);
    await _storeStroke(done);
  }

  Future<void> _undoStroke({bool redo = false}) async {
    final g = _game!, back = redo ? g.redoStroke() : g.undoStroke();
    setState(() {});
    if (g.strokeProblem != GroundProblem.none) _toast(groundProblemText[g.strokeProblem]!, warn: true);
    if (back.isEmpty) return;
    cue(Cue.recall);
    await _storeStroke(back);
  }

  /// Strokes are written one after the other, in the order they were made.
  Future<void> _writes = Future.value();
  int _writeTurn = 0;

  Future<void> _storeStroke(Map<int, GroundCell> cells) {
    final turn = _writeTurn;
    return _writes = _writes.then((_) async {
      if (turn != _writeTurn) return; // an earlier one failed: dropped with it
      try {
        await _repo!.paint(cells);
        await _life?.refresh();
      } catch (e) {
        // nothing more is written, and the island shows what is really stored
        _writeTurn++;
        final snap = await _repo!.load();
        if (!mounted) return;
        _game!.reloadGround(snap.ground!);
        _toast(e is IslandError ? e.message : '這一筆沒有存成功，已經還原', warn: true);
      }
      if (mounted) setState(() {});
    });
  }

  Future<void> _buyStyle(PathStyle p) async {
    if (_starlight < p.price) return _shortfall(p.price);
    try {
      await _repo!.buyStyle(p);
      await _refreshStarlight();
      if (!mounted) return;
      setState(() => _styles = {..._styles, p});
      cue(Cue.craftDone);
      _toast('學會鋪「${p.nameZh}」了，可以一直鋪');
      _pickBrush(GroundBrush(path: p));
    } on InsufficientStarlight catch (e) {
      await _refreshStarlight();
      await _shortfall(e.needed);
    } on IslandError catch (e) {
      _toast(e.message, warn: true);
    }
  }

  // ------------------------------------------------------------ opening square

  Future<void> _laySquare() async {
    try {
      await StarterLayout.apply(_repo!);
      final snap = await _repo!.load();
      if (!mounted) return;
      _game!.rebuild(snap.placements, ground: snap.ground);
      cue(Cue.levelUp);
      setState(() {
        _inv = {...snap.inventory};
        _offerSquare = false;
      });
      final o = StarterLayout.originOf(_game!.grid.unlocked);
      _game!.flyTo(23.5 + o.$1, 23.5 + o.$2);
      await _life?.refresh();
      _toast('學院小廣場佈置好了，建築都送給你，想怎麼改都可以');
    } on IslandError catch (e) {
      if (mounted) setState(() => _offerSquare = false);
      _toast(e.message, warn: true);
    }
  }

  void _setBuild(bool on) {
    cue(Cue.toggle);
    unawaited(Services.audio?.setBuilding(on));
    final g = _game!;
    g.buildMode = on;
    g.brush = null;
    g.setGhost(null);
    g.selectedPlacement = null;
    setState(() {
      _build = on;
      _selected = null;
    });
  }

  // ------------------------------------------------------------ gestures

  void _onScaleStart(ScaleStartDetails d) {
    if (_game!.inOpening) _game!.skipOpening();
    final g = _game!
      ..stopSkit()
      ..stopGlide();
    _zoomAtStart = g.zoom;
    _lastFocal = d.localFocalPoint;
    _draggingGhost = false;
    if (_build && _mode.drags && g.brush != null && d.pointerCount == 1) {
      _painting = true;
      g
        ..beginStroke()
        ..strokeTo(d.localFocalPoint);
      return;
    }
    if (_build && g.ghostDef != null && d.pointerCount == 1) {
      final c = g.screenToGround(d.localFocalPoint);
      final def = g.ghostDef!;
      _draggingGhost = c.$1 >= g.ghostX - 0.5 &&
          c.$1 <= g.ghostX + def.w + 0.5 &&
          c.$2 >= g.ghostY - 0.5 &&
          c.$2 <= g.ghostY + def.h + 0.5;
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final g = _game!;
    if (_painting) {
      if (d.pointerCount == 1) {
        g.strokeTo(d.localFocalPoint);
        return;
      }
      // a second finger: the stroke is finished, from now on the picture moves
      _painting = false;
      _zoomAtStart = g.zoom;
      _lastFocal = d.localFocalPoint;
      unawaited(_commitStroke());
    }
    if (_draggingGhost) {
      g.moveGhostTo(d.localFocalPoint);
      return;
    }
    if (d.pointerCount >= 2 && d.scale != 1) g.zoomAt(_zoomAtStart * d.scale, d.localFocalPoint);
    g.panBy(d.localFocalPoint - _lastFocal);
    _lastFocal = d.localFocalPoint;
  }

  void _onScaleEnd(ScaleEndDetails d) {
    _draggingGhost = false;
    if (_painting) {
      _painting = false;
      unawaited(_commitStroke());
      return;
    }
    _game?.persistCamera();
  }

  void _onTap(TapUpDetails d) {
    if (_photo) return;
    if (_game!.inOpening) return _game!.skipOpening();
    final g = _game!..stopSkit();
    final p = d.localPosition;
    if (_build) {
      if (g.brush != null) {
        if (_mode == BrushMode.zone) {
          g.planZone(p);
          if (g.zonePlan == null) _tellProblem();
          setState(() {});
          return;
        }
        g
          ..beginStroke()
          ..strokeTo(p);
        unawaited(_commitStroke());
        return;
      }
      if (g.ghostDef != null) {
        g.moveGhostTo(p);
        return;
      }
      final pid = g.placementAt(p);
      if (pid != null) {
        g.selectedPlacement = pid;
        setState(() {});
        return;
      }
      final z = g.lockedZoneAt(p);
      if (z != null) unawaited(_unlockDialog(z));
      g.selectedPlacement = null;
      setState(() {});
      return;
    }
    final carrying = _carrying;
    if (carrying != null) {
      unawaited(_setDown(carrying, p));
      return;
    }
    // the little lights first, then the friends, then what stands on the ground
    final light = g.keeperAt(p);
    if (light == null && g.wisherAt(p) != null) {
      unawaited(_openWishes());
      return;
    }
    final ready = light == null ? g.readyAt(p) : null;
    if (ready != null) {
      unawaited(_harvest(ready));
      return;
    }
    final keeper = light ?? g.creatureAt(p);
    if (keeper != null && g.keptBy(keeper.id) > 0) {
      unawaited(_takeFrom(keeper));
      return;
    }
    final a = g.creatureAt(p);
    if (a != null) {
      touch(Feel.light);
      unawaited(g.pet(a));
      g.selectedPlacement = null;
      setState(() => _selected = a.id);
      return;
    }
    final ornament = g.decorAt(p);
    if (ornament != null && !g.following) {
      unawaited(_tapDecor(ornament));
      return;
    }
    final pid = g.placementAt(p);
    if (pid != null && !g.following) {
      openBuilding(pid);
      return;
    }
    final z = g.lockedZoneAt(p);
    if (z != null) {
      unawaited(_unlockDialog(z));
      return;
    }
    if (g.following) {
      final c = g.cellAt(p);
      if (c != null) g.followTo(c.x, c.y);
      return;
    }
    g.selectedPlacement = null;
    setState(() => _selected = null);
  }

  /// Opens the management drawer of a building (harvest, level, resonance, friend).
  @visibleForTesting
  void openBuilding(int id) {
    cue(Cue.select);
    _game!
      ..selectedPlacement = id
      ..showBuilding(id);
    setState(() => _selected = null);
  }

  void _onLongPressStart(LongPressStartDetails d) {
    final g = _game!;
    if (_build || _photo) return;
    final a = g.creatureAt(d.localPosition);
    if (a == null) return;
    touch();
    _held = a;
    voiceCue(a.id, 'pickup');
    g.pickUp(a, d.localPosition);
    setState(() => _selected = a.id);
  }

  void _onLongPressMove(LongPressMoveUpdateDetails d) {
    final a = _held;
    if (a != null) _game!.drag(a, d.localPosition);
  }

  void _onLongPressEnd(LongPressEndDetails d) {
    final a = _held;
    _held = null;
    if (a != null) unawaited(_game!.drop(a, d.localPosition));
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final game = _game
      ?..textScale = MediaQuery.textScalerOf(context).scale(14) / 14
      // the window may move to a screen of another density, or the page may be zoomed
      ..pixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
    return Scaffold(
      backgroundColor: const Color(0xFFCFE6F5),
      body: game == null
          ? _loadingOrError()
          : RestingGame(game: game, child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(key: _view, child: GameWidget(game: game)),
              // holding is only about picking up a friend: a finger that rests
              // anywhere else must still be able to move and zoom the island
              RawGestureDetector(
                gestures: {
                  _FriendHold: GestureRecognizerFactoryWithHandlers<_FriendHold>(
                    () => _FriendHold((at) => !_build && !_photo && _game?.creatureAt(at) != null),
                    (r) => r
                      ..onLongPressStart = _onLongPressStart
                      ..onLongPressMoveUpdate = _onLongPressMove
                      ..onLongPressEnd = _onLongPressEnd,
                  ),
                },
                // the brush shows what it would do while the finger rests
                child: Listener(
                  onPointerDown: (e) {
                    if (_build) game.previewAt(e.localPosition);
                  },
                  onPointerUp: (_) => game.previewAt(null),
                  onPointerCancel: (_) => game.previewAt(null),
                  child: GestureDetector(
                    key: const Key('island-surface'),
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: _onScaleStart,
                    onScaleUpdate: _onScaleUpdate,
                    onScaleEnd: _onScaleEnd,
                    onTapUp: _onTap,
                  ),
                ),
              ),
              // above the picture, below every button and word
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _veil,
                    duration: _veil > 0 ? _veilIn : _veilOut,
                    child: const ColoredBox(key: Key('look-veil'), color: Lumi.cream),
                  ),
                ),
              ),
              if (_photo)
                IslandCamera(game: game, view: _view, clock: store.clock, onClose: _closeCamera, onShot: () => _shot = true, frames: _myFrames)
              else if (!game.inOpening)
                SafeArea(
                  child: Column(children: [
                    if (!_build || MediaQuery.viewInsetsOf(context).bottom == 0) _topBar(game),
                    Expanded(
                      child: Stack(children: [
                        if (!_drawerOpen(game) && !_quiet && store.prefs.minimapOpen)
                          Align(
                            alignment: Alignment.topLeft,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 0, 0),
                              child: Minimap(
                                game: game,
                                open: store.prefs.minimapOpen,
                                onToggle: _toggleMinimap,
                                onFly: game.flyTo,
                                onAtlas: () => AtlasScreen.open(context, unlocked: game.grid.unlocked, catalog: _catalog),
                              ),
                            ),
                          ),
                        if (!_build && !_drawerOpen(game))
                          Align(
                            alignment: Alignment.topRight,
                            child: DevSandbox.freeBuild ? Padding(padding: const EdgeInsets.only(top: 30), child: _hints()) : _hints(),
                          ),
                        if (DevSandbox.freeBuild) const Align(alignment: Alignment.topRight, child: _TestModeBadge()),
                      ]),
                    ),
                    _bottom(game),
                  ]),
                ),
            ])),
    );
  }

  Widget _loadingOrError() => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CompanionFace(creature: 'nimo', expression: 'sleepy', size: 72),
              const SizedBox(height: 14),
              Text(_error == null ? '雲海正在散開…' : '空島暫時打不開，資料都還在喔\n$_error',
                  textAlign: TextAlign.center, style: const TextStyle(color: Lumi.inkSoft)),
              const SizedBox(height: 14),
              RoundBack(onTap: () => Navigator.of(context).pop()),
            ]),
          ),
        ),
      );

  bool _drawerOpen(IslandGame game) => game.selectedPlacement != null && game.grid.placements[game.selectedPlacement] != null;

  /// Under the resource bar: the basket when something waits in it, and during
  /// the first round only the door the guide is talking about.
  Widget _hints() {
    final l = _life;
    if (l == null || !l.loaded) return const SizedBox.shrink(); // never flashes empty numbers
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 12, 0),
      child: _quiet
          ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (_first == FirstStep.craft || _first == FirstStep.making)
                IslandButton(
                    key: const Key('open-workshop'),
                    icon: Icons.science_rounded,
                    label: '工坊',
                    badge: l.finishedJobs,
                    color: const Color(0xFFB27650),
                    onTap: _openWorkshop),
              if (_first == FirstStep.deliver)
                IslandButton(
                    key: const Key('open-orders'),
                    icon: Icons.assignment_rounded,
                    label: '訂單',
                    badge: l.deliverable,
                    color: const Color(0xFF6F869C),
                    onTap: () => _openWorkshop(tab: 1)),
            ])
          : _pending == 0
              ? const SizedBox.shrink()
              : KeyedSubtree(
                  key: _basketKey,
                  child: Material(
                    color: Wood.paper.withValues(alpha: 0.9),
                    shape: const StadiumBorder(side: BorderSide(color: Wood.line)),
                    child: InkWell(
                      key: const Key('star-basket'),
                      customBorder: const StadiumBorder(),
                      onTap: _collectBasket,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.auto_awesome_rounded, size: 18, color: Color(0xFFC98F2E)),
                          const SizedBox(width: 6),
                          Text('星光籃 $_pending', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Lumi.ink)),
                        ]),
                      ),
                    ),
                  ),
                ),
    );
  }

  void _levelHint() {
    final l = _life!;
    if (l.level >= kAcademyMax) return _toast('學院已經是 Lv.$kAcademyMax，整座空島都在發光');
    var next = l.level + 1;
    while (next < kAcademyMax && unlocksAt(next).isEmpty) {
      next++;
    }
    final news = unlocksAt(next);
    _toast('再 ${l.xpToNext} 經驗升到 Lv.${l.level + 1}${news.isEmpty ? '' : '；Lv.$next 會有${news.join('、')}'}');
  }

  Widget _topBar(IslandGame game) {
    final life = _life;
    final loaded = life != null && life.loaded;
    final news = loaded ? life.finishedJobs + life.deliverable + life.snap.newLetters + life.snap.gifts.length : 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          RoundBack(onTap: () => Navigator.of(context).pop()),
          const Spacer(),
          if (!_quiet || _build || _first == FirstStep.place) Material(
            color: _build ? Lumi.deepLavender : Colors.white.withValues(alpha: 0.85),
            shape: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
            child: InkWell(
              key: const Key('build-toggle'),
              customBorder: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
              onTap: () => _setBuild(!_build),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(_build ? Icons.check_rounded : Icons.home_work_rounded,
                    color: _build ? Colors.white : Lumi.inkSoft),
              ),
            ),
          ),
          if (!_quiet && !_build && loaded) ...[
            const SizedBox(width: 4),
            Badge(
              isLabelVisible: news > 0,
              label: Text(news > 99 ? '99+' : '$news'),
              child: IconButton.filledTonal(
                key: const Key('open-more'),
                tooltip: '更多',
                style: IconButton.styleFrom(backgroundColor: Wood.paper.withValues(alpha: 0.85)),
                icon: const Icon(Icons.apps_rounded, color: Lumi.inkSoft),
                onPressed: _more,
              ),
            ),
          ],
          const SizedBox(width: 4),
          if (!_quiet) BookButton(onClosed: () => unawaited(_backHome())),
        ]),
        const SizedBox(height: 6),
        // nothing is shown before it is known: a zero would look like a loss
        if (loaded) KeyedSubtree(key: _barKey, child: ResourceBar(life.snap.stock)) else const SizedBox(height: 34),
      ]),
    );
  }

  Widget _bottom(IslandGame game) {
    if (_build) {
      if (game.ghostDef != null) return _ghostPanel(game);
      if (game.selectedPlacement != null && game.grid.placements[game.selectedPlacement] != null) {
        return _placementPanel(game);
      }
      return _shelfPanel(game);
    }
    if (_drawerOpen(game)) return _placementPanel(game);
    final a = _selected == null ? null : game.actor(_selected!);
    if (a != null) return _creaturePanel(game, a);
    if (_touring && _welcome != null) return _tourCard();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_offerSquare) ...[
          Material(
            color: Wood.paper.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: TextButton.icon(
                  key: const Key('lay-square'),
                  onPressed: () => unawaited(_laySquare()),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('幫我佈置新手小鎮', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
              IconButton(
                key: const Key('no-square'),
                tooltip: '不用了，我想自己擺',
                onPressed: () => setState(() => _offerSquare = false),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ]),
          ),
          const SizedBox(height: 8),
        ],
        if (game.following) HintBubble(text: '點草地，${creatureById(game.companionId ?? 'doris').zh}會陪你散步過去；點毛球可以摸摸'),
      ]),
    );
  }

  Widget _panel({required Widget child}) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: SoftCard(padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), color: Wood.paper.withValues(alpha: 0.9), child: child),
      );

  Widget _creaturePanel(IslandGame game, CreatureActor a) {
    final c = a.creature;
    final isCompanion = game.following && game.companionId == c.id;
    return _panel(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          CompanionFace(creature: c.id, expression: 'happy', size: 46),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.zh, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Lumi.ink)),
              Text('好感 ${store.bonds[c.id] ?? 0}・${a.hasMoveFrames ? (a.moveKind == 'float' ? '會飄來飄去' : '會走來走去') : '在原地陪你'}',
                  style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
            ]),
          ),
          IconButton(
              tooltip: '關閉',
              onPressed: () => setState(() => _selected = null),
              icon: const Icon(Icons.close_rounded, color: Lumi.inkSoft)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          _action('摸摸', Icons.back_hand_rounded, () {
            touch(Feel.light);
            game.pet(a);
          }, key: const Key('act-pet')),
          _action('餵點心', Icons.cake_rounded, () => game.feed(a), key: const Key('act-feed')),
          _action(isCompanion ? '停止散步' : '一起散步', Icons.directions_walk_rounded, () async {
            if (isCompanion) {
              game.following = false;
            } else {
              game.companionId = c.id;
              game.following = true;
              await _repo!.setCompanion(c.id);
              a.say(a.hasMoveFrames ? '好呀，點草地我們就出發！' : '我陪在這裡看你走～', 2.4);
            }
            setState(() {});
          }, key: const Key('act-follow')),
          _action('找朋友玩', Icons.favorite_rounded, () => game.playWithFriend(a), key: const Key('act-friend')),
          if (game.snowy) _action('交換禮物', Icons.redeem_rounded, () => _exchangeGift(a), key: const Key('act-gift')),
        ]),
      ]),
    );
  }

  /// 雪絨聖誕: one thing from the workshop for an ornament that is still missing.
  Future<void> _exchangeGift(CreatureActor a) async {
    final life = _life;
    if (life == null) return;
    final id = await showGiftSheet(context, a.creature.zh, {
      for (final e in life.spare.entries)
        if (noelTradable(e.key)) e.key: e.value,
    });
    if (id == null || !mounted) return;
    final NoelOrnament? got;
    try {
      got = await life.act((_) => NoelRepo(store.db, clock: store.clock).exchange(a.id, id));
    } on NotEnough catch (e) {
      if (mounted) _toast('$e', warn: true);
      return;
    }
    if (got == null) {
      store.bonds[a.id] = (store.bonds[a.id] ?? 0) + noelThanksAffinity;
      store.touch();
    }
    if (!mounted) return;
    cue(Cue.festival);
    final cocoa = id == noelCocoaRecipe ? noelCocoaLines[a.id] : null;
    if (cocoa != null) a.say(cocoa, 6);
    _toast(got == null ? '$noelThanksLine（好感 +$noelThanksAffinity）' : '收到「${got.name}」，放進小擺飾櫃了');
    await _syncBonds();
  }

  Widget _action(String label, IconData icon, FutureOr<void> Function() onTap, {Key? key}) => ActionChip(
        key: key,
        avatar: Icon(icon, size: 18, color: Lumi.deepLavender),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: Lumi.ink)),
        backgroundColor: Lumi.cream,
        side: const BorderSide(color: Lumi.lavender, width: 1.5),
        shape: const StudyBorder(cut: 8, side: BorderSide(color: Wood.line)),
        onPressed: () => onTap(),
      );

  Widget _ghostPanel(IslandGame game) {
    final d = game.ghostDef!;
    final problem = game.ghostProblem;
    final ok = problem == PlaceProblem.none;
    return _panel(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Text(game.movingPlacement != null ? '移動「${d.nameZh}」' : '擺放「${d.nameZh}」',
                style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
          ),
          Text('${d.w} × ${d.h} 格', style: const TextStyle(color: Lumi.inkSoft, fontSize: 12)),
        ]),
        const SizedBox(height: 4),
        Text(ok ? '拖曳或點地面調整位置，綠色代表可以放' : placeProblemText[problem]!,
            key: const Key('place-problem'),
            style: TextStyle(
                color: ok ? Lumi.inkSoft : const Color(0xFFD9708F), fontWeight: ok ? FontWeight.w500 : FontWeight.w800)),
        if (_resonanceHint(game, d) case final String hint) ...[
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.flare_rounded, size: 16, color: Color(0xFF6CB394)),
            const SizedBox(width: 4),
            Expanded(
              child: Text(hint,
                  key: const Key('resonance-hint'),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF3F9A78))),
            ),
          ]),
        ],
        const SizedBox(height: 8),
        Row(children: [
          _action('翻轉', Icons.flip_rounded, () {
            cue(Cue.flip);
            game.ghostFlip = !game.ghostFlip;
            setState(() {});
          }),
          const SizedBox(width: 8),
          _action('取消', Icons.close_rounded, () {
            game.setGhost(null);
            setState(() {});
          }),
          const Spacer(),
          FilledButton(
            key: const Key('confirm-place'),
            style: FilledButton.styleFrom(backgroundColor: ok ? Lumi.deepLavender : const Color(0xFFF59AB5)),
            onPressed: _confirmPlace,
            child: const Text('放這裡'),
          ),
        ]),
      ]),
    );
  }

  /// Tells what the spot under the ghost is worth, before anything is placed.
  String? _resonanceHint(IslandGame game, BuildingDef d) {
    final l = _life;
    if (l == null) return null;
    final r = l.preview(d, game.ghostX, game.ghostY, moving: game.movingPlacement);
    return switch (categoryRole[d.category]) {
      Role.aura => r.served == 0 ? '放在會產出的建築旁邊 $kAuraRange 格內，它們會產得更多' : '這裡能讓 ${r.served} 座建築產得更多',
      Role.fun => null,
      _ => r.bonus > 0 ? '這裡的景觀共鳴 +${(r.bonus * 100).round()}%' : '旁邊擺步道、燈飾或水景，產量會更好',
    };
  }

  Widget _placementPanel(IslandGame game) {
    final p = game.grid.placements[game.selectedPlacement]!;
    final d = _catalog![p.defId]!;
    final life = _life;
    if (life == null) return const SizedBox.shrink();
    return _panel(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.56),
        child: BuildingDrawer(
          key: const Key('building-drawer'),
          life: life,
          placement: p,
          def: d,
          building: _build,
          onClose: () {
            cue(Cue.closeSheet);
            game.selectedPlacement = null;
            setState(() {});
          },
          onHarvest: () => unawaited(_harvest(p.id)),
          onUpgrade: () => unawaited(_upgrade(p.id)),
          onAssign: _assign,
          onMove: () {
            if (!_build) _setBuild(true);
            game.ghostFlip = p.flipped;
            game.setGhost(d, x: p.x, y: p.y, moving: p.id);
            setState(() {});
          },
          onStore: () => unawaited(_storePlacement(p.id)),
          onPlay: switch (d.category) {
            'observatory' => () => unawaited(_play(Minigame.stargaze)),
            'garden' => () => unawaited(_play(Minigame.greenhouse)),
            _ => null,
          },
        ),
      ),
    );
  }

  Widget _shelfPanel(IslandGame game) {
    final cat = _catalog!;
    final ground = _shelf == _Shelf.terrain || _shelf == _Shelf.paths;
    final all = _shelf == _Shelf.owned
        ? cat.defs.where((d) => DevSandbox.freeBuild || (_inv[d.id] ?? 0) > 0).toList()
        : cat.defs.where((d) => !d.isZoneReward && (_shopCategory == null || d.category == _shopCategory)).toList();
    final counts = <ThemeSeries, int>{};
    for (final d in all) {
      final t = ThemeSeries.of(d.series);
      counts[t] = (counts[t] ?? 0) + 1;
    }
    final series = counts.containsKey(_series) ? _series : null;
    final list = series == null ? all : all.where((d) => d.series == series.id).toList();
    final categories = <String, String>{for (final d in cat.defs) d.category: d.categoryZh};
    Widget tab(String key, _Shelf s, String label) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: SoftChoice(
              key: Key(key),
              label: label,
              selected: _shelf == s,
              onTap: () {
                game.brush = null;
                setState(() => _shelf = s);
              }),
        );
    // with the keyboard up only the search and its results have room
    final typing = !ground && MediaQuery.viewInsetsOf(context).bottom > 0;
    return _panel(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!typing) SizedBox(
          height: 36,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            tab('shelf-owned', _Shelf.owned, '我的收藏'),
            tab('shelf-shop', _Shelf.shop, '建築商店'),
            tab('shelf-terrain', _Shelf.terrain, '地形'),
            tab('shelf-paths', _Shelf.paths, '步道'),
          ]),
        ),
        if (!typing) const SizedBox(height: 8),
        if (ground)
          BrushBar(
            mode: _mode,
            canUndo: game.canUndo,
            canRedo: game.canRedo,
            zone: game.zonePlan == null ? null : (game.zonePlan!.change, game.zonePlan!.skip),
            onMode: (m) => setState(() {
              _mode = m;
              game
                ..zonePlan = null
                ..brushSize = m == BrushMode.big ? 3 : 1;
            }),
            onUndo: () => unawaited(_undoStroke()),
            onRedo: () => unawaited(_undoStroke(redo: true)),
            onApply: () => unawaited(_applyZone()),
            onCancel: () => setState(() => game.zonePlan = null),
          )
        else if (!typing) ...[
          SeriesFilter(selected: series, counts: counts, onPick: (t) => setState(() => _series = t)),
          const SizedBox(height: 6),
          MaterialFilter(selected: _material, counts: MaterialIndex(list).counts, onPick: (m) => setState(() => _material = m)),
          if (_shelf == _Shelf.shop) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 36,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final e in {null: '全部種類', ...categories}.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: SoftChoice(
                        key: Key('category-${e.key ?? 'all'}'),
                        label: e.value,
                        color: Lumi.mint,
                        selected: _shopCategory == e.key,
                        onTap: () => setState(() => _shopCategory = e.key)),
                  ),
              ]),
            ),
          ],
        ],
        if (!typing) const SizedBox(height: 8),
        if (!ground)
          ShopShelf(
            key: const ValueKey('shop-shelf'),
            height: typing ? 88 : 128,
            visible: byMaterial(list, _material),
            all: byMaterial(_shelf == _Shelf.owned ? all : cat.defs.where((d) => !d.isZoneReward), _material),
            material: _material == null ? null : resNames[_material],
            placements: game.grid.placements.values,
            card: (d) => _shelfCard(game, d),
          )
        else
          SizedBox(height: 128, child: switch (_shelf) {
            _Shelf.terrain => TerrainShelf(brush: game.brush, onPick: _pickBrush),
            _ => PathShelf(brush: game.brush, owned: _styles, starlight: _starlight, onPick: _pickBrush, onBuy: (p) => unawaited(_buyStyle(p))),
          }),
      ]),
    );
  }

  Widget _shelfCard(IslandGame game, BuildingDef d) {
    final free = DevSandbox.freeBuild; // the shop sets down as well, for nothing
    final owned = free || _shelf == _Shelf.owned;
    // test buildings can outnumber the owned ones; never show a negative count
    final avail = math.max(0, _available(d.id));
    final band = bandOf(d.id, d.w);
    final closed = !owned && !bandOpen(band, game.grid.unlocked);
    return GestureDetector(
      key: Key('shelf-${d.id}'),
      onTap: () {
        if (owned) {
          if (avail <= 0 && !free) {
            _toast('${d.nameZh} 都擺在島上了', warn: true);
            return;
          }
          game.ghostFlip = false;
          game.setGhost(d);
          setState(() {});
        } else if (closed) {
          cue(Cue.invalid);
          _toast(band == PriceBand.legend ? '開拓任一處秘境，就能買到${d.nameZh}' : '再開拓一塊雲海，就能買到${d.nameZh}');
        } else {
          _buy(d);
        }
      },
      child: Container(
        width: 96,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Lumi.cream,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Lumi.lavender, width: 1.5),
        ),
        child: Column(children: [
          Expanded(
            child: Stack(alignment: Alignment.topLeft, children: [
              Center(child: BuildingThumb(d, 64)),
              SeriesBadge(ThemeSeries.of(d.series)),
            ]),
          ),
          Text(d.nameZh,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Lumi.ink)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
                free
                    ? '無限・${d.w}×${d.h}'
                    : owned
                    ? '可擺 $avail・${d.w}×${d.h}'
                    : closed
                        ? (band == PriceBand.legend ? '開拓秘境後出現' : '開拓雲海後出現')
                        : '${d.cost} 星光',
                key: closed ? Key('closed-${d.id}') : null,
                style: TextStyle(
                    fontSize: 11,
                    color: !owned && !closed && d.cost > _starlight ? const Color(0xFFD9708F) : Lumi.inkSoft,
                    fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}

/// Quiet reminder that the tester's free building is on.
class _TestModeBadge extends StatelessWidget {
  const _TestModeBadge();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          key: const Key('test-mode-badge'),
          margin: const EdgeInsets.fromLTRB(0, 6, 12, 0),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: Lumi.cream.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(10)),
          child: const Text('測試模式', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Lumi.inkSoft)),
        ),
      );
}

/// A long press that only takes part when the finger is on a friend.
class _FriendHold extends LongPressGestureRecognizer {
  _FriendHold(this.onFriend);
  final bool Function(Offset local) onFriend;

  @override
  bool isPointerAllowed(PointerDownEvent event) => onFriend(event.localPosition) && super.isPointerAllowed(event);
}
