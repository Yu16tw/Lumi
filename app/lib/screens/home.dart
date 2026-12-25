import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/agenda.dart';
import '../core/cues.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import '../widgets/book_button.dart';
import '../widgets/fx.dart';
import '../widgets/sprite.dart';
import '../widgets/welcome_back.dart';
import '../widgets/ui.dart';
import 'codex.dart';
import 'detail.dart';
import 'island.dart';
import 'notes.dart';
import 'notice.dart';
import 'settings.dart';
import '../widgets/study.dart';

/// Home: the floating academy island with the ten friends living on it.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _Spawn {
  final double x, y, unitH;
  _Spawn(this.x, this.y, this.unitH);
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _fx = GlobalKey<FxLayerState>();
  Map<String, _Spawn>? _spawns;
  double _creatureScale = 0.62;
  Size _img = const Size(1080, 2160);
  late final AnimationController _float =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat(reverse: true);


  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == !_float.isAnimating) return;
    still ? _float.stop() : _float.repeat(reverse: true);
  }

  /// The pointer at the handbook, shown on the very first visit only.
  late bool _bookHint = !Services.store.prefs.bookTourSeen;

  void _closeBookHint() {
    Services.store.prefs.setBookTourSeen();
    setState(() => _bookHint = false);
  }

  /// Set after a long while away, until the card is put away.
  ({String friend, String line})? _welcome;

  /// Greets after a long absence, then remembers this visit.
  void _seen() {
    final s = Services.store;
    final now = s.clock();
    if (shouldWelcomeBack(s.prefs.lastSeen, now)) _welcome = pickWelcome();
    s.prefs.setLastSeen(now);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(_seen);
    if (state == AppLifecycleState.paused) Services.store.prefs.setLastSeen(Services.store.clock());
  }

  String _hint = '點一點毛球們，牠們會開心地跳起來！長按可以看介紹';

  @override
  void initState() {
    super.initState();
    _load();
    _seen();
    WidgetsBinding.instance.addObserver(this);
    Services.store.addListener(_summary);
    _summary();
  }

  Future<void> _summary() async {
    final s = Services.store;
    final now = s.clock();
    final t = await agendaToday(s);
    final open = t.where((o) => o.status(now) == OccStatus.pending || o.status(now) == OccStatus.snoozed).length;
    final name = s.prefs.nickname.isEmpty ? '' : '${s.prefs.nickname}，';
    final h = t.isEmpty
        ? '$name歡迎來到雲上的魔法學院！到星光委託所寫下想被提醒的事吧'
        : open == 0
            ? '$name今天的 ${t.length} 封星光信都處理好了，毛球們很開心！'
            : '$name今天還有 $open 封星光信等你，點下方的星光委託所看看';
    if (mounted) setState(() => _hint = h);
  }

  Future<void> _load() async {
    final js = json.decode(await rootBundle.loadString('assets/world/home.json')) as Map<String, dynamic>;
    final sp = (js['spawns'] as Map<String, dynamic>).map((k, v) {
      final m = v as Map<String, dynamic>;
      return MapEntry(k, _Spawn((m['x'] as num).toDouble(), (m['y'] as num).toDouble(), (m['unit_h'] as num).toDouble()));
    });
    if (!mounted) return;
    setState(() {
      _spawns = sp;
      _creatureScale = (js['creature_scale'] as num).toDouble();
      _img = Size((js['width'] as num).toDouble(), (js['height'] as num).toDouble());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Services.store.removeListener(_summary);
    _float.dispose();
    super.dispose();
  }

  void _go(Widget screen) {
    Navigator.of(context).push(fadeRoute(screen));
  }

  void _open(Creature c) {
    cue(Cue.openSheet);
    Navigator.of(context).push(fadeRoute(DetailScreen(creature: c)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, box) {
        // BoxFit.cover geometry of the world image, so spawn spots line up.
        final scale = math.max(box.maxWidth / _img.width, box.maxHeight / _img.height);
        final dw = _img.width * scale, dh = _img.height * scale;
        final ox = (box.maxWidth - dw) / 2, oy = (box.maxHeight - dh) / 2;

        final placed = <Widget>[];
        if (_spawns != null) {
          final order = creatures.toList()
            ..sort((a, b) => (_spawns![a.id]?.y ?? 0).compareTo(_spawns![b.id]?.y ?? 0));
          for (var i = 0; i < order.length; i++) {
            final c = order[i];
            final s = _spawns![c.id];
            if (s == null) continue;
            final size = c.frameSize * s.unitH * dh * _creatureScale;
            final gx = ox + s.x * dw, gy = oy + s.y * dh;
            placed.add(Positioned(
              left: gx - size / 2,
              top: gy - size * c.groundFromTop,
              width: size,
              height: size,
              child: LivingCreature(
                creature: c,
                size: size,
                phase: i * 3,
                onLongPress: () => _open(c),
                onHappy: (p) {
                  voiceCue(c.id, 'pet');
                  _fx.currentState?.burst(p, scale: size / 160);
                },
              ),
            ));
          }
        }

        return AnimatedBuilder(
          animation: _float,
          builder: (context, child) {
            final dy = (Curves.easeInOut.transform(_float.value) - 0.5) * 10;
            return Stack(fit: StackFit.expand, children: [
              Positioned(
                left: ox,
                top: oy + dy,
                width: dw,
                height: dh,
                // its own layer: floating moves it without painting it again
                child: RepaintBoundary(child: Image.asset('assets/world/home.webp', fit: BoxFit.fill, filterQuality: FilterQuality.medium)),
              ),
              const AmbientMotes(),
              Transform.translate(offset: Offset(0, dy), child: Stack(children: placed)),
              FxLayer(key: _fx),
              child!,
              if (_welcome case final w?)
                WelcomeBackCard(
                  friend: w.friend,
                  line: w.line,
                  onClose: () => setState(() => _welcome = null),
                  onIsland: () {
                    setState(() => _welcome = null);
                    Navigator.of(context).push(fadeRoute(const IslandScreen()));
                  },
                ),
            ]);
          },
          child: RepaintBoundary(child: SafeArea(
            child: Column(children: [
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 14, 0),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton.filledTonal(
                      tooltip: '設定與收藏',
                      style: IconButton.styleFrom(backgroundColor: Wood.paper.withValues(alpha: 0.75)),
                      icon: const Icon(Icons.settings_rounded, color: Lumi.inkSoft),
                      onPressed: uiTap(() => _go(const SettingsScreen())),
                    ),
                    const SizedBox(width: 6),
                    BookButton(onOpen: () {
                      if (_bookHint) _closeBookHint();
                    }),
                  ]),
                ),
              ),
              const LumiTitle(),
              // below the title, never over it; scrolls if the room is short
              Expanded(
                child: _bookHint && _welcome == null
                    ? Align(
                        alignment: Alignment.topRight,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(left: 12, right: 10),
                          child: BookHint(
                            onLater: _closeBookHint,
                            onRead: () {
                              _closeBookHint();
                              BookButton.open(context);
                            },
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              HintBubble(text: _hint),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 10),
                child: Row(children: [
                  Expanded(
                    child: PuffyButton(
                      label: '星光委託所',
                      icon: Icons.mail_rounded,
                      color: const Color(0xFFB0705F),
                      onTap: () => _go(const StarryNoticeScreen()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PuffyButton(
                      key: const Key('home-notes'),
                      label: '星光手札',
                      icon: Icons.edit_note_rounded,
                      color: const Color(0xFFA9833F),
                      onTap: () => _go(const NotesScreen()),
                    ),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 22),
                child: Row(children: [
                  Expanded(
                    child: PuffyButton(
                      key: const Key('home-island'),
                      label: '前往空島',
                      icon: Icons.cloud_rounded,
                      color: const Color(0xFF6F869C),
                      onTap: () => _go(const IslandScreen()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PuffyButton(
                      label: '毛球圖鑑',
                      icon: Icons.auto_stories_rounded,
                      color: Lumi.deepLavender,
                      onTap: () => _go(const CodexScreen()),
                    ),
                  ),
                ]),
              ),
            ]),
          )),
        );
      }),
    );
  }
}
