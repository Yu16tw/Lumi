import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/island.dart';
import '../core/services.dart';
import '../core/tour_code.dart';
import '../core/visits.dart';
import '../core/weather.dart';
import '../data.dart';
import '../island/island_game.dart';
import '../island/resting_game.dart';
import '../widgets/minimap.dart';
import '../widgets/study.dart';
import '../widgets/visit_dialogs.dart';
import 'island_camera.dart';

/// The picture settings of this phone; all a visit needs to know about it.
class VisitPicture {
  final bool saver, farLowFps, calm, minimapOpen, weatherShown;
  final double particles;
  const VisitPicture({this.saver = false, this.farLowFps = true, this.calm = false, this.minimapOpen = false, this.weatherShown = true, this.particles = 1});
}

/// The only things a visit may write, handed in from outside.
class VisitActions {
  final Future<Heart?> Function() leftToday;
  final Future<Heart> Function(String sticker) leave;

  /// False when the shelf is full; then [saved] and [keep] with a replacement.
  final Future<bool> Function({String? replacing}) keep;
  final Future<List<SavedIsland>> Function() saved;
  const VisitActions({required this.leftToday, required this.leave, required this.keep, required this.saved});
}

/// Looking around somebody else's island.
///
/// This screen is given no database, store or preferences, and every write of
/// the game is an empty function. All it can store is what [actions] offers: a
/// heart and a bookmark of this island. The visitor's own save is out of reach.
class VisitScreen extends StatefulWidget {
  final TourIsland island;
  final BuildingCatalog catalog;
  final VisitPicture picture;
  final VisitActions? actions;
  final bool kept;

  /// Builds the visitor's own island again.
  final WidgetBuilder home;
  const VisitScreen({super.key, required this.island, required this.catalog, required this.home, this.picture = const VisitPicture(), this.actions, this.kept = false});

  @override
  State<VisitScreen> createState() => VisitScreenState();
}

@visibleForTesting
class VisitScreenState extends State<VisitScreen> {
  final _view = GlobalKey();
  late final IslandGame game;
  Timer? _music;
  bool _photo = false, _leaving = false;
  late bool _map = widget.picture.minimapOpen;
  double _zoomAtStart = 1;
  String? _left;
  late bool _kept = widget.kept;
  Offset _lastFocal = Offset.zero;

  DayPhase? get _theirPhase => DayPhase.values.asNameMap()[widget.island.time];

  @override
  void initState() {
    super.initState();
    final p = widget.picture;
    game = IslandGame(
      catalog: widget.catalog,
      snapshot: widget.island.snapshot(),
      onPersistCamera: (_, _, _) {},
      onCreatureMoved: (_, _, _) {},
      onInteract: (_, _) async => false,
    )
      ..sightseeing = true
      ..look = widget.island.look
      ..forcedPhase = _theirPhase
      ..weatherShown = p.weatherShown
      // their choice of sky; on "auto" each island has its own, from its number
      ..weatherOf = ((forced) => weatherAt(DateTime.now(), int.parse(widget.island.uid.substring(0, 4), radix: 16),
          choice: weatherChoiceOf(widget.island.weather), forced: forced))
      ..saver = p.saver
      ..farLowFps = p.farLowFps
      ..calm = p.calm
      ..particleDensity = p.particles;
    unawaited(widget.actions?.leftToday().then((h) {
      if (mounted && h != null) setState(() => _left = h.note.sticker);
    }));
    // after the island we came from has stopped its own sounds
    _music = Timer(const Duration(milliseconds: 300), () => unawaited(Services.audio?.scene(game.phase.name)));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    game.pixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
    game.textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
  }

  @override
  void dispose() {
    _music?.cancel();
    super.dispose();
  }

  void _goHome() {
    if (_leaving) return;
    _leaving = true;
    cue(Cue.closeSheet);
    // no transition: only one island is ever in memory
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(transitionDuration: Duration.zero, pageBuilder: (c, _, _) => widget.home(c)));
  }

  void _closeCamera() {
    cue(Cue.closeSheet);
    game
      ..posing(null)
      ..photoMode = false
      ..forcedPhase = _theirPhase;
    setState(() => _photo = false);
  }

  Future<void> _sticker() async {
    final a = widget.actions!;
    cue(Cue.openSheet);
    // already left one today: show it again, never a second one
    var heart = await a.leftToday();
    if (heart == null) {
      if (!mounted) return;
      final pick = await showDialog<String>(
        context: context,
        builder: (c) => SimpleDialog(backgroundColor: Lumi.cream, title: const Text('貼一張貼紙'), children: [
          for (final e in stickerLooks.entries)
            SimpleDialogOption(
              key: Key('sticker-${e.key}'),
              onPressed: () => Navigator.pop(c, e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [Icon(e.value.$2, color: e.value.$3), const SizedBox(width: 12), Text(e.value.$1)]),
              ),
            ),
        ]),
      );
      if (pick == null) return;
      heart = await a.leave(pick);
    }
    if (!mounted) return;
    setState(() => _left = heart!.note.sticker);
    await showDialog<void>(context: context, builder: (_) => HeartSentDialog(note: heart!.note));
  }

  Future<void> _keep() async {
    final a = widget.actions!;
    cue(Cue.toggle);
    var done = await a.keep();
    if (!done) {
      final all = await a.saved();
      if (!mounted) return;
      final out = await showDialog<String>(context: context, builder: (_) => ReplaceIslandDialog(saved: all));
      if (out == null) return;
      done = await a.keep(replacing: out);
    }
    if (mounted && done) setState(() => _kept = true);
  }

  void _onTap(TapUpDetails d) {
    if (_photo) return;
    final a = (game..stopSkit()).creatureAt(d.localPosition);
    if (a != null) unawaited(game.pet(a));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _photo ? _closeCamera() : _goHome();
        },
        child: Scaffold(
          backgroundColor: const Color(0xFFCFE6F5),
          body: RestingGame(game: game, child: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(key: _view, child: GameWidget(game: game)),
            GestureDetector(
              key: const Key('visit-surface'),
              behavior: HitTestBehavior.opaque,
              onScaleStart: (d) {
                game.stopSkit();
                _zoomAtStart = game.zoom;
                _lastFocal = d.localFocalPoint;
              },
              onScaleUpdate: (d) {
                if (d.pointerCount >= 2 && d.scale != 1) game.zoomAt(_zoomAtStart * d.scale, d.localFocalPoint);
                game.panBy(d.localFocalPoint - _lastFocal);
                _lastFocal = d.localFocalPoint;
              },
              onTapUp: _onTap,
            ),
            if (_photo)
              IslandCamera(game: game, view: _view, clock: DateTime.now, onClose: _closeCamera, caption: widget.island.name)
            else
              SafeArea(child: _controls()),
          ])),
        ),
      );

  Widget _controls() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            key: const Key('visit-banner'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: studyPaper(color: Wood.paper.withValues(alpha: 0.92)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('正在拜訪：${widget.island.name}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: Lumi.ink)),
              Text(
                widget.island.skipped == 0 ? '只能看看，不會改到任何一座島' : '有 ${widget.island.skipped} 樣東西要更新 App 後才看得到',
                style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          Minimap(
            game: game,
            open: _map,
            onToggle: () {
              cue(Cue.toggle);
              setState(() => _map = !_map);
            },
            onFly: game.flyTo,
          ),
          const Spacer(),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(key: const Key('visit-home'), onPressed: _goHome, icon: const Icon(Icons.home_rounded), label: const Text('回到我的島')),
            if (widget.actions != null) ...[
              FilledButton.tonalIcon(
                key: const Key('visit-sticker'),
                onPressed: _sticker,
                icon: Icon(stickerLooks[_left]?.$2 ?? Icons.favorite_border_rounded),
                label: Text(_left == null ? '貼貼紙' : '今天貼的${stickerLooks[_left]?.$1 ?? '貼紙'}'),
              ),
              FilledButton.tonalIcon(
                key: const Key('visit-keep'),
                onPressed: _kept ? null : _keep,
                icon: Icon(_kept ? Icons.bookmark_rounded : Icons.bookmark_border_rounded),
                label: Text(_kept ? '已收藏' : '收藏這座島'),
              ),
            ],
            FilledButton.tonalIcon(
              key: const Key('visit-camera'),
              onPressed: () {
                cue(Cue.openSheet);
                game.photoMode = true;
                setState(() => _photo = true);
              },
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('拍照'),
            ),
          ]),
        ]),
      );
}
