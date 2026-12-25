import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'island_game.dart';

/// How long after the last touch the island calms down.
const kIdleAfter = Duration(seconds: 3);

/// Wait after a calm frame before the next is asked for. It lies between one and
/// two beats of 60 Hz, so the next frame lands on every other beat: 30 a second.
const kIdleWait = Duration(milliseconds: 25);

enum GameRest {
  /// Every frame of the screen.
  full,

  /// Half as many: nothing is touched and nothing quick happens.
  calm,

  /// Covered by another page, or the app is away: no frames at all.
  stopped,
}

/// Runs the island only as hard as what is seen needs. Flame's own loop has a
/// ticker that a covering page does not mute, so it is stopped from here.
///
/// Put it around the game and everything laid over it, so that every touch wakes
/// the island.
class RestingGame extends StatefulWidget {
  const RestingGame({super.key, required this.game, required this.child});
  final IslandGame game;
  final Widget child;

  @override
  State<RestingGame> createState() => RestingGameState();
}

class RestingGameState extends State<RestingGame> with WidgetsBindingObserver {
  GameRest rest = GameRest.full;
  bool _covered = false, _away = false, _idle = false;
  Timer? _quiet, _next;
  int? _frame;
  Duration? _last;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _away = _isAway(WidgetsBinding.instance.lifecycleState);
    _adopt();
  }

  void _adopt() {
    // one place decides when the loop runs
    widget.game.pauseWhenBackgrounded = false;
    _stir();
  }

  @override
  void didUpdateWidget(RestingGame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game != widget.game) {
      rest = GameRest.full;
      _adopt();
      _apply();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // false under a page that hides this one; dialogs and drawers leave it true
    final covered = !TickerMode.valuesOf(context).enabled;
    // coming back into view counts as a touch: full rate at once
    if (_covered && !covered) _stir();
    _covered = covered;
    widget.game.makeWay(covered);
    _apply();
  }

  /// A browser window that only lost the focus is still being looked at.
  static bool _isAway(AppLifecycleState? s) => switch (s) {
        AppLifecycleState.paused || AppLifecycleState.hidden || AppLifecycleState.detached => true,
        AppLifecycleState.inactive => !kIsWeb,
        AppLifecycleState.resumed || null => false,
      };

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = _isAway(state);
    if (_away && !away) _stir();
    _away = away;
    _apply();
  }

  /// Something was touched: full speed, and calm again a while later.
  void _stir() {
    _idle = false;
    _quiet?.cancel();
    _quiet = Timer(kIdleAfter, () {
      _idle = true;
      _apply();
    });
  }

  void _touched(PointerEvent _) {
    _stir();
    _apply();
  }

  void _apply() {
    final game = widget.game;
    final want = _covered || _away ? GameRest.stopped : (_idle && game.isLoaded && !game.busy ? GameRest.calm : GameRest.full);
    if (want == rest) {
      // idle, but something quick is still going on: look again in a moment
      if (rest == GameRest.full && _idle && !(_quiet?.isActive ?? false)) {
        _quiet = Timer(const Duration(milliseconds: 500), _apply);
      }
      return;
    }
    final was = rest;
    rest = want;
    _stopBeats();
    game.resting = want == GameRest.stopped;
    if (was == GameRest.stopped) game.wake();
    if (want == GameRest.full) {
      game.resumeEngine();
      if (_idle) _quiet = Timer(const Duration(milliseconds: 500), _apply);
    } else {
      game.pauseEngine();
      if (want == GameRest.calm) _beat();
    }
  }

  void _beat() {
    _next = Timer(kIdleWait, () => _frame = SchedulerBinding.instance.scheduleFrameCallback(_step));
  }

  void _step(Duration at) {
    _frame = null;
    if (!mounted || rest != GameRest.calm) return;
    final last = _last;
    _last = at;
    final dt = last == null ? 1 / 30 : (at - last).inMicroseconds / Duration.microsecondsPerSecond;
    widget.game.stepEngine(stepTime: dt.clamp(0.0, 0.1));
    if (widget.game.busy) {
      _apply();
    } else {
      _beat();
    }
  }

  void _stopBeats() {
    _next?.cancel();
    final frame = _frame;
    if (frame != null) SchedulerBinding.instance.cancelFrameCallbackWithId(frame);
    _frame = null;
    _last = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _quiet?.cancel();
    _stopBeats();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _touched,
        onPointerMove: _touched,
        onPointerUp: _touched,
        onPointerSignal: _touched,
        child: widget.child,
      );
}
