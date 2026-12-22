import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/home_widget.dart';
import 'core/services.dart';
import 'data.dart';
import 'screens/home.dart';
import 'screens/notes.dart';
import 'screens/notice.dart';
import 'screens/settings.dart';
import 'widgets/comfort.dart';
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

  /// A button of the home screen widget.
  void _fromWidget(String target) {
    final nav = navKey.currentState;
    if (nav == null || _boot?.store == null) return;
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
      builder: (_, child) => Listener(onPointerDown: _firstTouch, child: Comfort(store: b?.store, child: child!)),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Lumi.deepLavender, surface: Lumi.cream),
        scaffoldBackgroundColor: Lumi.cream,
        textTheme: ThemeData.light().textTheme.apply(bodyColor: Lumi.ink, displayColor: Lumi.ink),
      ),
      home: b == null
          ? const Scaffold(body: SkyBackdrop(tint: Lumi.lavender, child: Center(child: LumiTitle())))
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
