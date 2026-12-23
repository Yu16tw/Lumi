import 'dart:math' as math;
import 'dart:ui' as ui;

/// Playing the building loops within a fixed amount of picture memory.
///
/// A loop is watched in a circle. When all visible loops together are larger than
/// the cache, "least recently seen" throws away exactly the picture that is needed
/// next, over and over, and the lights go out while it is decoded again. So the
/// size is decided before: every loop gets a plan (picture scale and frame step),
/// and all plans together always fit.
class LoopNeed {
  final String id;
  final int res, frames;

  /// Has a light layer that is shown now.
  final bool lit;

  /// Size this loop needs on the screen (1, 2, 4); null: the same as everything else.
  final int? down;

  /// Has to move even when loops are off, e.g. somebody who is walking.
  final bool moving;
  const LoopNeed(this.id, this.res, this.frames, {this.lit = false, this.down, this.moving = false});

  bool sameAs(LoopNeed o) => res == o.res && frames == o.frames && lit == o.lit && down == o.down && moving == o.moving;
}

class LoopPlan {
  /// 1 = full size, 2 = half, 4 = quarter.
  final int down;

  /// Every n-th frame; [frames] or more means one still picture.
  final int step;
  const LoopPlan(this.down, this.step);

  /// The light layer is soft anyway: half the size of the picture is enough.
  int get lightDown => math.min(4, down * 2);

  int bytes(LoopNeed n) {
    int px(int d) => (n.res ~/ d) * (n.res ~/ d) * 4;
    final f = (n.frames / step).ceil();
    return f * (px(down) + (n.lit ? px(lightDown) : 0));
  }

  @override
  bool operator ==(Object other) => other is LoopPlan && other.down == down && other.step == step;
  @override
  int get hashCode => down * 100 + step;
  @override
  String toString() => '1/$down size, every $step';
}

/// The smallest decode (4, 2 or 1) that is still as fine as the screen: [density]
/// picture pixels per world unit, against `zoom * dpr` screen pixels. Going
/// smaller than [was] asks for a little headroom, so that pinching does not
/// reload the same pictures over and over.
int needDown(double density, double zoom, double dpr, {int was = 1}) {
  final screen = zoom * dpr;
  for (final d in const [4, 2]) {
    if (density / d >= (d > was ? 1.0 : 0.9) * screen) return d;
  }
  return 1;
}

/// Plans for everything on screen, at most [budget] bytes in total. The most
/// expensive loop gives way first, in steps that are hard to notice. With
/// [sharp] frames are given up before sharpness: a calm, crisp house looks
/// better than a moving, blurred one.
Map<String, LoopPlan> planLoops(Iterable<LoopNeed> needs, int budget, {int down = 1, int step = 1, bool still = false, bool sharp = false}) {
  final all = needs.toList()..sort((a, b) => a.id.compareTo(b.id));
  final all0 = down;
  List<LoopPlan> ladder(LoopNeed n) {
    final down = n.down ?? all0;
    if (still && !n.moving) return [LoopPlan(down, n.frames), LoopPlan(math.min(4, down * 2), n.frames), LoopPlan(4, n.frames)];
    final d2 = math.min(4, down * 2);
    if (sharp) {
      return {
        LoopPlan(down, step),
        LoopPlan(down, step * 2),
        LoopPlan(down, step * 3),
        // somebody who is walking never stops moving its legs
        if (!n.moving) LoopPlan(down, n.frames),
        if (n.moving) LoopPlan(d2, step * 2) else LoopPlan(d2, n.frames),
        LoopPlan(4, step * 2),
        LoopPlan(4, step * 4),
        if (!n.moving) LoopPlan(4, n.frames),
      }.toList();
    }
    return {
      LoopPlan(down, step),
      LoopPlan(d2, step),
      LoopPlan(d2, step * 2),
      LoopPlan(4, step),
      LoopPlan(4, step * 2),
      LoopPlan(4, step * 4),
      LoopPlan(4, n.frames),
    }.toList();
  }

  final ladders = {for (final n in all) n.id: ladder(n)};
  final at = {for (final n in all) n.id: 0};
  int cost(LoopNeed n) => ladders[n.id]![at[n.id]!].bytes(n);
  var total = all.fold(0, (s, n) => s + cost(n));
  while (total > budget) {
    LoopNeed? worst;
    for (final n in all) {
      if (at[n.id]! + 1 >= ladders[n.id]!.length) continue;
      if (worst == null || cost(n) > cost(worst)) worst = n;
    }
    if (worst == null) break; // one small still picture each: nothing left to save
    total -= cost(worst);
    at[worst.id] = at[worst.id]! + 1;
    total += cost(worst);
  }
  return {for (final n in all) n.id: ladders[n.id]![at[n.id]!]};
}

/// Keeps the plans steady: a smaller plan is taken at once, a larger one only
/// when the view has been calm for a while, so scrolling does not reload pictures.
class LoopPlanner {
  LoopPlanner(this.budget);
  int budget;

  /// Keep pictures sharp and give up frames first (see [planLoops]).
  bool sharp = false;
  final Map<String, (LoopNeed, double)> _seen = {};
  Map<String, LoopPlan> _plans = {};
  double _better = 0, _checked = -1;
  int _down = 1, _step = 1;
  bool _still = false, _new = false;

  LoopPlan planOf(String id, {int? down}) => _plans[id] ?? LoopPlan(math.min(4, (down ?? _down) * 2), _step * 2);
  Map<String, LoopPlan> get plans => _plans;
  int get plannedBytes => _seen.values.fold(0, (s, e) => s + (_plans[e.$1.id]?.bytes(e.$1) ?? 0));

  /// Called for every loop that is drawn.
  void see(LoopNeed n, double now) {
    final was = _seen[n.id];
    if (was == null || !was.$1.sameAs(n)) _new = true;
    _seen[n.id] = (n, now);
  }

  /// Once per frame, after drawing.
  void update(double now, {required int down, required int step, required bool still, int reserved = 0}) {
    final changed = _new || down != _down || step != _step || still != _still;
    if (!changed && now - _checked < 0.5) return;
    final dt = _checked < 0 ? 0.0 : now - _checked;
    _checked = now;
    _new = false;
    _seen.removeWhere((_, e) => now - e.$2 > 3);
    _down = down;
    _step = step;
    _still = still;
    final next = planLoops([for (final e in _seen.values) e.$1], ((budget - reserved) * 0.85).round(), down: down, step: step, still: still, sharp: sharp);
    int size(Map<String, LoopPlan> p, LoopNeed n) => p[n.id]?.bytes(n) ?? 0;
    final needs = [for (final e in _seen.values) e.$1];
    final tooBig = needs.fold(0, (s, n) => s + math.max(size(_plans, n), 0)) > (budget - reserved) * 0.85;
    final missing = needs.any((n) => !_plans.containsKey(n.id));
    final richer = needs.any((n) => size(next, n) > size(_plans, n));
    if (tooBig || missing || still || !richer) {
      _plans = next;
      _better = 0;
    } else if (richer) {
      _better += dt;
      if (_better > 1.5) {
        _plans = next;
        _better = 0;
      }
    }
  }
}

/// What one kind of building shows right now. Picture and light always change
/// together, so a late light picture never leaves a dark frame.
class LoopShown {
  String? base, light;

  /// 0-1: the light fades in once, when its first picture has arrived.
  double glow = 0;
  double at = -1;
}

/// Fragment shaders are made once per thing that is drawn and used again in every
/// frame. (A new one per frame is never freed by the web version of the engine.)
class ShaderPool {
  final Map<Object, (ui.FragmentShader, int)> _pool = {};
  int _frame = 0;
  int get length => _pool.length;

  ui.FragmentShader of(Object key, ui.FragmentProgram program) {
    final s = _pool[key]?.$1 ?? program.fragmentShader();
    _pool[key] = (s, _frame);
    return s;
  }

  /// Once per frame; frees what has not been drawn for a long while.
  void sweep() {
    _frame++;
    if (_frame % 300 != 0) return;
    _pool.removeWhere((_, e) {
      if (_frame - e.$2 < 600) return false;
      e.$1.dispose();
      return true;
    });
  }

  void clear() {
    for (final e in _pool.values) {
      e.$1.dispose();
    }
    _pool.clear();
  }
}
