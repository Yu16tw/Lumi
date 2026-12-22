import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/services.dart';
import 'data.dart';
import 'screens/home.dart';
import 'screens/notice.dart';
import 'screens/settings.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _onTap());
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

  @override
  Widget build(BuildContext context) {
    final b = _boot;
    return MaterialApp(
      title: 'LUMI 雲上的魔法學院',
      navigatorKey: navKey,
      debugShowCheckedModeBanner: false,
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
