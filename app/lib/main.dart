import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/cues.dart';
import 'core/home_widget.dart';
import 'core/island.dart';
import 'core/services.dart';
import 'core/tour_code.dart';
import 'core/visits.dart';
import 'data.dart';
import 'screens/home.dart';
import 'screens/island.dart' show kCatalogAsset;
import 'screens/notes.dart';
import 'screens/notice.dart';
import 'screens/settings.dart';
import 'screens/visit_link.dart';
import 'widgets/comfort.dart';
import 'widgets/perf_hud.dart';
import 'widgets/screen_music.dart';
import 'widgets/study.dart';
import 'widgets/ui.dart';

final navKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  // read before the app starts: the navigator rewrites the address afterwards
  runApp(LumiApp(tourCode: kIsWeb ? tourCodeInLink(Uri.base.toString()) : null));
}

class LumiApp extends StatefulWidget {
  const LumiApp({super.key, this.tourCode});

  /// The code of a sightseeing link this page was opened with.
  final String? tourCode;

  @override
  State<LumiApp> createState() => _LumiAppState();
}

class _LumiAppState extends State<LumiApp> with WidgetsBindingObserver {
  final _music = ScreenMusic();
  Boot? _boot;
  late String? _tour = widget.tourCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Services.pendingTap.addListener(_onTap);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Services.pendingTap.removeListener(_onTap);
    super.dispose();
  }

  Future<void> _start() async {
    final b = await bootstrap();
    if (!mounted) return;
    setState(() => _boot = b);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (b.store != null) _music.start(); // the first screen was up before the sounds were
      _onTap();
      if (b.store != null) HomeWidget.onOpen(_fromWidget);
      unawaited(_openTour());
    });
  }

  /// Straight to the island of the link, read-only; "回到我的島" leads home.
  Future<void> _openTour() async {
    final code = _tour, store = _boot?.store, nav = navKey.currentState;
    if (code == null || store == null || nav == null) return;
    _tour = null;
    try {
      final catalog = BuildingCatalog.parse(await rootBundle.loadString(kCatalogAsset));
      final island = readTour(code, catalog);
      if (!nav.mounted) return;
      await openVisit(nav,
          island: island,
          code: code,
          catalog: catalog,
          visits: VisitsRepo(store.db, clock: store.clock),
          prefs: store.prefs,
          friend: store.prefs.defaultCompanion,
          home: (_) => const HomeScreen());
    } on TourError catch (e) {
      if (!nav.mounted) return;
      await showDialog<void>(
        context: nav.overlay!.context,
        builder: (c) => AlertDialog(
          key: const Key('tour-link-error'),
          title: const Text('這個觀光連結打不開'),
          content: Text('${e.message}\n\n聊天軟體有時會把長連結截斷。可以請朋友改傳分享碼，到空島的「更多」→「拜訪朋友的島」貼上。'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('好'))],
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _boot?.store != null) unawaited(onResume());
    if (state == AppLifecycleState.resumed || state == AppLifecycleState.paused) {
      unawaited(Services.audio?.setActive(state == AppLifecycleState.resumed));
    }
  }

  Future<void> _onTap() async {
    final t = Services.pendingTap.value;
    final nav = navKey.currentState;
    if (t == null || _boot?.store == null || nav == null) return;
    Services.pendingTap.value = null;
    final res = await handleTap(t);
    if (res == null) return;
    nav.popUntil((r) => r.isFirst);
    nav.push(fadeRoute(StarryNoticeScreen(focus: t.target, action: res == 'open' ? null : res)));
  }

  bool _touched = !kIsWeb;

  /// Browsers allow sound only after the first touch.
  void _firstTouch(PointerDownEvent _) {
    if (_touched) return;
    _touched = true;
    final a = Services.audio;
    if (a != null) unawaited(a.setActive(false).then((_) => a.setActive(true)));
  }

  Future<void> _doneFromWidget(String target) async {
    final store = _boot!.store!;
    final (result, o) = await HomeWidget.complete(store, target);
    if (result == WidgetDone.done) touch(Feel.medium);
    final nav = navKey.currentState;
    if (nav == null || !nav.mounted) return;
    if (result == WidgetDone.ask) {
      nav.popUntil((r) => r.isFirst);
      nav.push(fadeRoute(const StarryNoticeScreen()));
    }
    final text = switch (result) {
      WidgetDone.done => '「${o!.reminder.title}」記好了',
      WidgetDone.already => '「${o!.reminder.title}」之前就記好了',
      WidgetDone.ask => '這件是用藥，請看一眼再按完成',
      WidgetDone.nothing => null,
    };
    if (text == null) return;
    ScaffoldMessenger.maybeOf(nav.overlay!.context)?.showSnackBar(SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          action: result == WidgetDone.done ? SnackBarAction(label: '復原', onPressed: () => unawaited(store.undo(o!.reminder, o.at))) : null,
        ));
  }

  /// A button of the home screen widget.
  void _fromWidget(String target) {
    final nav = navKey.currentState;
    if (nav == null || _boot?.store == null) return;
    if (target.startsWith(HomeWidget.kDone)) {
      unawaited(_doneFromWidget(target));
      return;
    }
    final page = switch (target) { 'notes' => const NotesScreen(), 'notice' => const StarryNoticeScreen(), _ => null };
    if (page == null) return; // "home": the app is open, that is all
    nav.popUntil((r) => r.isFirst);
    nav.push(fadeRoute(page));
  }

  @override
  Widget build(BuildContext context) {
    final b = _boot;
    return MaterialApp(
      title: 'LUMI 雲上的魔法學院',
      navigatorKey: navKey,
      navigatorObservers: [_music],
      debugShowCheckedModeBanner: false,
      builder: (_, child) => Listener(onPointerDown: _firstTouch, child: PerfHud(child: Comfort(store: b?.store, child: child!))),
      theme: studyTheme(),
      home: b == null
          ? const Scaffold(body: SkyBackdrop(tint: Lumi.lavender, child: Center(child: LumiTitle())))
          : b.busy
              ? AnotherTabScreen(onRetry: () {
                  setState(() => _boot = null);
                  _start();
                })
              : b.store == null
              ? SafeModeScreen(
                  boot: b,
                  onRetry: () {
                    setState(() => _boot = null);
                    _start();
                  })
              : const HomeScreen(),
    );
  }
}
