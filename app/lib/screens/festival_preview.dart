import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/festival.dart';
import '../core/island.dart';
import '../core/services.dart';
import '../data.dart';
import '../island/day_phase.dart';
import '../island/island_game.dart';
import '../island/resting_game.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'island.dart' show kCatalogAsset;

/// How long a preview stays before it goes back by itself.
const kPreviewSeconds = 60;

/// Looks only: the player's island dressed for a festival. It learns no recipe,
/// sends no order and saves nothing, not even where the camera went.
class FestivalPreviewScreen extends StatefulWidget {
  const FestivalPreviewScreen({super.key, required this.festival, this.catalogJson});
  final Festival festival;

  /// For tests: a catalog to use instead of the bundled one.
  final String? catalogJson;

  @override
  State<FestivalPreviewScreen> createState() => _FestivalPreviewScreenState();
}

class _FestivalPreviewScreenState extends State<FestivalPreviewScreen> {
  IslandGame? _game;
  Timer? _leave;
  String? _error;
  double _zoomAtStart = 1;
  Offset _lastFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final store = Services.store;
      final catalog = BuildingCatalog.parse(widget.catalogJson ?? await rootBundle.loadString(kCatalogAsset));
      final snapshot = await IslandRepo(store.db, catalog, clock: store.clock).load();
      if (!mounted) return;
      final calm = store.prefs.reducedMotion;
      final game = IslandGame(
        catalog: catalog,
        snapshot: snapshot,
        onPersistCamera: (_, _, _) {},
        onCreatureMoved: (_, _, _) {},
        onInteract: (_, _) async => false,
      )
        ..pixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3
        // fireflies and lanterns want an evening sky
        ..forcedPhase = widget.festival == Festival.summer ? DayPhase.night : null
        ..saver = store.prefs.qualityMode == 'saver'
        ..farLowFps = store.prefs.farLowFps
        ..calm = calm
        ..particleDensity = store.prefs.particles / 100 * (calm ? 0.15 : 1)
        ..festival = widget.festival
        ..look = store.prefs.islandLook
        ..textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      setState(() => _game = game);
      _leave = Timer(const Duration(seconds: kPreviewSeconds), () {
        if (mounted) Navigator.of(context).maybePop();
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    _leave?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = _game, f = widget.festival;
    return Scaffold(
      backgroundColor: const Color(0xFFCFE6F5),
      body: Stack(fit: StackFit.expand, children: [
        if (game != null) ...[
          RestingGame(game: game, child: GameWidget(game: game)),
          GestureDetector(
            key: const Key('preview-surface'),
            behavior: HitTestBehavior.opaque,
            onScaleStart: (d) {
              _zoomAtStart = game.zoom;
              _lastFocal = d.localFocalPoint;
            },
            onScaleUpdate: (d) {
              if (d.pointerCount >= 2 && d.scale != 1) game.zoomAt(_zoomAtStart * d.scale, d.localFocalPoint);
              game.panBy(d.localFocalPoint - _lastFocal);
              _lastFocal = d.localFocalPoint;
            },
          ),
        ] else
          Center(child: HintBubble(text: _error == null ? '正在掛上節慶佈置…' : '暫時看不到預覽：$_error')),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Align(
              alignment: Alignment.topLeft,
              child: Row(children: [
                RoundBack(onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 10),
                Expanded(
                  child: SoftCard(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('預覽・${f.nameZh}', style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
                      Text('只換外觀，不會改動任何東西。${f.returnText}。', style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
