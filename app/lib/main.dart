import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/cues.dart';
import 'core/home_widget.dart';
import 'core/services.dart';
import 'data.dart';
import 'screens/home.dart';
import 'screens/notes.dart';
import 'screens/notice.dart';
import 'screens/settings.dart';
import 'widgets/comfort.dart';
import 'widgets/perf_hud.dart';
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
  runApp(const LumiApp());
}

class LumiApp extends StatefulWidget {
  const LumiApp({super.key});

  @override
  State<LumiApp> createState() => _LumiAppState();
}

class _LumiAppState extends State<LumiApp> with WidgetsBindingObserver {
  Boot? _boot;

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
      _onTap();
      if (b.store != null) HomeWidget.onOpen(_fromWidget);
    });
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
