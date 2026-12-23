import 'package:flutter/material.dart';

import '../core/atlas.dart';
import '../core/cues.dart';
import '../core/economy/rules.dart';
import '../core/island.dart';
import '../core/services.dart';
import '../core/themes.dart';
import '../data.dart';
import '../widgets/res_ui.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'island.dart' show kCatalogAsset;
import 'island_panels.dart' show BuildingThumb;

/// 《雲海圖鑑》: the island's shape first, then one leaf for each of its squares.
class AtlasScreen extends StatefulWidget {
  const AtlasScreen({super.key, this.pages, this.unlocked, this.catalog});

  /// Each is loaded from the app when not given.
  final List<AtlasPage>? pages;
  final Set<String>? unlocked;
  final BuildingCatalog? catalog;

  static void open(BuildContext context, {Set<String>? unlocked, BuildingCatalog? catalog}) {
    // two quick taps must not lay a second book on the first
    if (ModalRoute.of(context)?.isCurrent == false) return;
    cue(Cue.letter);
    Navigator.of(context).push(fadeRoute(AtlasScreen(unlocked: unlocked == null ? null : {...unlocked}, catalog: catalog)));
  }

  @override
  State<AtlasScreen> createState() => _AtlasScreenState();
}

class _AtlasScreenState extends State<AtlasScreen> {
  List<AtlasPage>? _pages;
  Set<String> _unlocked = const {};
  BuildingCatalog? _catalog;
  bool _failed = false, _asked = false;
  final _turner = PageController();

  /// 0 = the map, 1..26 = a leaf.
  int _at = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_asked) {
      _asked = true;
      _load();
    }
  }

  Future<void> _load() async {
    final bundle = DefaultAssetBundle.of(context);
    try {
      final pages = widget.pages ?? await loadAtlas(bundle);
      final unlocked = widget.unlocked ?? await IslandRepo.unlockedZonesIn(Services.store.db);
      final catalog = widget.catalog ?? BuildingCatalog.parse(await bundle.loadString(kCatalogAsset, cache: false));
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _unlocked = unlocked;
        _catalog = catalog;
      });
    } catch (e) {
      debugPrint('cloud atlas: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _turner.dispose();
    super.dispose();
  }

  void _turnTo(int page) {
    if (_pages == null || page < 0 || page > _pages!.length) return;
    cue(Cue.toggle);
    if (MediaQuery.disableAnimationsOf(context) || (page - _at).abs() > 1) {
      _turner.jumpToPage(page);
    } else {
      _turner.animateToPage(page, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    final lit = pages == null ? 0 : pages.where((p) => _unlocked.contains(p.zone)).length;
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.lavender,
        child: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(children: [
                RoundBack(onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('雲海圖鑑',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Lumi.ink)),
                    if (pages != null)
                      Text('已點亮 $lit / ${pages.length} 頁',
                          key: const Key('atlas-count'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Lumi.inkSoft)),
                  ]),
                ),
                IconButton(
                  key: const Key('atlas-toc'),
                  tooltip: '全島一覽',
                  icon: const Icon(Icons.map_rounded, color: Lumi.ink),
                  onPressed: () => _turnTo(0),
                ),
              ]),
            ),
            if (pages != null) ...[
              Expanded(
                child: PageView.builder(
                  key: const Key('atlas-pages'),
                  controller: _turner,
                  itemCount: pages.length + 1,
                  onPageChanged: (i) => setState(() => _at = i),
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                    child: SoftCard(
                      padding: const EdgeInsets.all(4),
                      child: Material(
                        type: MaterialType.transparency,
                        child: i == 0
                            ? _Contents(pages: pages, unlocked: _unlocked, onOpen: _turnTo)
                            : _Leaf(
                                page: pages[i - 1], no: i, unlocked: _unlocked, landmark: _catalog?[pages[i - 1].landmark]),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                child: Row(children: [
                  IconButton(
                      key: const Key('atlas-prev'),
                      tooltip: '上一頁',
                      onPressed: _at == 0 ? null : () => _turnTo(_at - 1),
                      icon: const Icon(Icons.chevron_left_rounded)),
                  Expanded(
                    child: Text(_at == 0 ? '目錄' : '第 $_at 頁，共 ${pages.length} 頁',
                        key: const Key('atlas-folio'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Lumi.inkSoft)),
                  ),
                  IconButton(
                      key: const Key('atlas-next'),
                      tooltip: '下一頁',
                      onPressed: _at == pages.length ? null : () => _turnTo(_at + 1),
                      icon: const Icon(Icons.chevron_right_rounded)),
                ]),
              ),
            ] else
              Expanded(child: Center(child: HintBubble(text: _failed ? '這本圖鑑暫時翻不開，晚點再來看看' : '正在翻開圖鑑…'))),
          ]),
        ),
      ),
    );
  }
}

const _body = TextStyle(fontSize: 14, height: 1.7, color: Lumi.ink);
const _soft = TextStyle(fontSize: 12.5, height: 1.5, color: Lumi.inkSoft);
const _head = TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Lumi.ink);

/// The island seen from above: every square is a button to its leaf.
class _Contents extends StatelessWidget {
  const _Contents({required this.pages, required this.unlocked, required this.onOpen});
  final List<AtlasPage> pages;
  final Set<String> unlocked;
  final void Function(int page) onOpen;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
        children: [
          const Text('學院散在雲海上的故事，一區藏著一頁。走到哪裡，那一頁就亮起來。', style: _body),
          const SizedBox(height: 14),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: AspectRatio(
                aspectRatio: 1,
                child: Column(children: [
                  for (var zy = 0; zy < kZonesPerSide; zy++)
                    Expanded(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (var zx = 0; zx < kZonesPerSide; zx++) Expanded(child: _tile(zoneId(zx, zy))),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text('點一塊土地，翻到它那一頁。', textAlign: TextAlign.center, style: _soft),
        ],
      );

  Widget _tile(String zone) {
    final i = pages.indexWhere((p) => p.zone == zone);
    if (i < 0) return const SizedBox.shrink(); // sea
    final open = unlocked.contains(zone);
    final series = ThemeSeries.of(pages[i].series);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        button: true,
        label: '${pages[i].name}，${open ? '已點亮' : '還在雲裡'}',
        child: Material(
          color: open ? Color.lerp(series.color, Wood.paper, 0.55) : const Color(0xFFDCD5EC),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            key: Key('atlas-tile-$zone'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => onOpen(i + 1),
            child: Icon(open ? Icons.auto_stories_rounded : Icons.cloud_rounded,
                size: 20, color: open ? Lumi.ink : Colors.white),
          ),
        ),
      ),
    );
  }
}

class _Leaf extends StatelessWidget {
  const _Leaf({required this.page, required this.no, required this.unlocked, required this.landmark});
  final AtlasPage page;
  final int no;
  final Set<String> unlocked;
  final BuildingDef? landmark;

  @override
  Widget build(BuildContext context) {
    final open = unlocked.contains(page.zone);
    final series = ThemeSeries.of(page.series);
    final friend = friendSpecs[page.friend];
    return ListView(
      key: PageStorageKey(page.zone),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
      children: [
        Text('第 $no 頁', style: _soft),
        Text(page.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Lumi.ink)),
        const SizedBox(height: 8),
        _Plate(page: page, open: open, color: series.color, landmark: landmark),
        const SizedBox(height: 12),
        if (open) ...[
          const Text('代表風景', style: _head),
          Text(page.scene, style: _soft),
          const SizedBox(height: 10),
          Text(page.story, key: Key('atlas-story-${page.zone}'), style: _body),
          const Divider(height: 24),
          const Text('推薦主題系列', style: _head),
          Row(children: [
            Icon(Icons.circle, size: 12, color: series.color),
            const SizedBox(width: 8),
            Expanded(child: Text(series.nameZh, style: _body)),
          ]),
          const SizedBox(height: 10),
          const Text('常駐夥伴', style: _head),
          const SizedBox(height: 4),
          Row(children: [
            FriendFace(page.friend, size: 44),
            const SizedBox(width: 10),
            Expanded(child: Text(friend?.nameZh ?? page.friend, style: _body)),
          ]),
        ] else ...[
          Text(page.hint, key: Key('atlas-hint-${page.zone}'), style: _body),
          const SizedBox(height: 10),
          const Text('解鎖線索', style: _head),
          Text(unlockClue(page.zone, unlocked), key: Key('atlas-clue-${page.zone}'), style: _soft),
        ],
      ],
    );
  }
}

/// The picture of a square: its landmark on a floating piece of land, or only a
/// soft shadow of it while the clouds are there.
class _Plate extends StatelessWidget {
  const _Plate({required this.page, required this.open, required this.color, required this.landmark});
  final AtlasPage page;
  final bool open;
  final Color color;
  final BuildingDef? landmark;

  @override
  Widget build(BuildContext context) {
    final Widget house = landmark == null ? const SizedBox(width: 120, height: 120) : BuildingThumb(landmark!, 120);
    return Semantics(
      label: open ? '${page.name}的風景：${page.scene}' : '${page.name}還在雲裡',
      excludeSemantics: true,
      child: SizedBox(
        key: Key('atlas-${open ? 'picture' : 'shadow'}-${page.zone}'),
        height: 156,
        child: CustomPaint(
          painter: _PlatePainter(open ? color : const Color(0xFFB9B0CF)),
          child: Center(
            child: open
                ? house
                : Opacity(opacity: 0.45, child: ColorFiltered(colorFilter: const ColorFilter.mode(Color(0xFF8A80A8), BlendMode.srcIn), child: house)),
          ),
        ),
      ),
    );
  }
}

class _PlatePainter extends CustomPainter {
  const _PlatePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8));
    canvas
      ..save()
      ..clipRRect(frame)
      ..drawRect(
          Offset.zero & size,
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.lerp(color, Colors.white, 0.55)!, Wood.paper]).createShader(Offset.zero & size))
      ..drawOval(Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.82), width: size.width * 0.62, height: 30),
          Paint()..color = Color.lerp(color, const Color(0xFFBFE3B4), 0.6)!);
    final cloud = Paint()..color = Colors.white.withValues(alpha: 0.85);
    for (final (x, y, r) in const [(0.08, 0.92, 22.0), (0.18, 0.96, 16.0), (0.84, 0.94, 20.0), (0.94, 0.9, 26.0), (0.85, 0.2, 12.0), (0.9, 0.22, 9.0)]) {
      canvas.drawCircle(Offset(size.width * x, size.height * y), r, cloud);
    }
    canvas
      ..restore()
      ..drawRRect(frame.deflate(0.6), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = Wood.line);
  }

  @override
  bool shouldRepaint(covariant _PlatePainter old) => old.color != color;
}
