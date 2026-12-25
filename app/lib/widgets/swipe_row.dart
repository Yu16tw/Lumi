/// A list row that can be pushed aside, the way rows on a phone can: half way
/// to show a few buttons, or all the way to do one thing at once.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../core/cues.dart';
import '../data.dart';
import 'study.dart';

/// One thing a swipe can do. Sounds are up to [onPressed].
class SwipeAction {
  const SwipeAction({required this.label, required this.icon, required this.onPressed, this.color = Wood.paperDeep, this.ink = Lumi.ink});

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Color color, ink;
}

/// What one direction of a swipe offers.
class SwipeSide {
  const SwipeSide({this.buttons = const [], this.full});

  /// Shown when the row is let go part way; the row stays open.
  final List<SwipeAction> buttons;

  /// Done when the row is let go past the threshold.
  final SwipeAction? full;
}

/// Rows that share a group keep only one of themselves open.
class SwipeGroup extends ChangeNotifier {
  Object? _open;

  void _claim(Object row) {
    if (_open == row) return;
    _open = row;
    notifyListeners();
  }

  void closeAll() {
    _open = null;
    notifyListeners();
  }
}

/// How wide one revealed button is.
const kSwipeButtonWidth = 72.0;

/// The part of the row's width a finger has to pass for [SwipeSide.full].
const kSwipeThreshold = 0.4;

class SwipeRow extends StatefulWidget {
  /// Give it a key that belongs to the item, so that an open row does not pass
  /// its offset on to the next item when one is removed.
  const SwipeRow({super.key, required this.group, required this.child, this.leftSwipe, this.rightSwipe});

  final SwipeGroup group;

  /// The finger moving left, and moving right.
  final SwipeSide? leftSwipe, rightSwipe;
  final Widget child;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))..addListener(_tick);

  /// A little past the mark and back, gently.
  static const _bounce = Cubic(0.34, 1.3, 0.64, 1);

  ScrollPosition? _scroll;
  double _offset = 0, _finger = 0, _from = 0, _to = 0;

  /// The side being shown: -1 for [SwipeRow.leftSwipe], 1 for the right one.
  int _sign = 0;
  bool _dragging = false, _armed = false, _ignored = false;

  SwipeSide? _side(int sign) => sign < 0 ? widget.leftSwipe : (sign > 0 ? widget.rightSwipe : null);

  double get _width => context.size!.width;
  double _reveal(SwipeSide s) => s.buttons.length * kSwipeButtonWidth;

  /// Never closer to the buttons than a finger can tell apart.
  double _threshold(SwipeSide s) => math.min(math.max(_width * kSwipeThreshold, _reveal(s) + 32), _width * 0.9);

  @override
  void initState() {
    super.initState();
    widget.group.addListener(_others);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll?.isScrollingNotifier.removeListener(_scrolled);
    _scroll = Scrollable.maybeOf(context)?.position;
    _scroll?.isScrollingNotifier.addListener(_scrolled);
  }

  @override
  void didUpdateWidget(SwipeRow old) {
    super.didUpdateWidget(old);
    if (old.group != widget.group) {
      old.group.removeListener(_others);
      widget.group.addListener(_others);
    }
  }

  @override
  void dispose() {
    widget.group.removeListener(_others);
    _scroll?.isScrollingNotifier.removeListener(_scrolled);
    _anim.dispose();
    super.dispose();
  }

  void _others() {
    if (widget.group._open != this) _close();
  }

  void _scrolled() {
    if (_scroll!.isScrollingNotifier.value) _close();
  }

  void _close() {
    if (_offset != 0 || _anim.isAnimating) _settle(0);
  }

  void _tick() => setState(() => _offset = _from + (_to - _from) * (_to == 0 ? _bounce : Curves.easeOutCubic).transform(_anim.value));

  void _settle(double to) {
    _from = _offset;
    _to = to;
    _armed = false;
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.stop();
      setState(() => _offset = to);
    } else {
      _anim.forward(from: 0);
    }
  }

  void _run(SwipeAction a) {
    _close();
    a.onPressed();
  }

  void _down(DragDownDetails d) {
    // the edges belong to the phone's own back gesture
    final edge = MediaQuery.systemGestureInsetsOf(context);
    final x = d.globalPosition.dx;
    _ignored = x < edge.left || x > MediaQuery.sizeOf(context).width - edge.right;
  }

  void _start(DragStartDetails d) {
    if (_ignored) return;
    _anim.stop();
    _dragging = true;
    _finger = _offset;
    widget.group._claim(this);
  }

  void _update(DragUpdateDetails d) {
    if (!_dragging) return;
    _finger += d.delta.dx;
    final sign = _finger.sign.toInt();
    final side = _side(sign);
    var offset = 0.0;
    if (side == null || (side.full == null && side.buttons.isEmpty)) {
      _finger = 0;
    } else {
      var far = math.min(_finger.abs(), _width);
      // with nothing further on, the row drags its feet past the buttons
      if (side.full == null && far > _reveal(side)) far = _reveal(side) + (far - _reveal(side)) * 0.25;
      offset = far * sign;
    }
    final armed = side?.full != null && offset.abs() >= _threshold(side!);
    if (armed && !_armed) touch(Feel.tick);
    setState(() {
      if (sign != 0) _sign = sign;
      _offset = offset;
      _armed = armed;
    });
  }

  void _end(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    final side = _side(_offset.sign.toInt());
    if (side == null) return _settle(0);
    if (_armed) return _run(side.full!);
    if (side.buttons.isEmpty) return _settle(0);
    final flick = (d.primaryVelocity ?? 0) * _sign;
    final open = flick > -300 && (flick > 300 || _offset.abs() > _reveal(side) / 2);
    _settle(open ? _reveal(side) * _sign : 0);
  }

  void _cancel() {
    if (!_dragging) return;
    _dragging = false;
    _settle(0);
  }

  @override
  Widget build(BuildContext context) {
    final open = _offset != 0 && !_dragging;
    // a screen reader gets every action by name, without any swiping
    final actions = <CustomSemanticsAction, VoidCallback>{
      for (final s in [widget.leftSwipe, widget.rightSwipe].nonNulls)
        for (final a in [...s.buttons, ?s.full]) CustomSemanticsAction(label: a.label): () => _run(a),
    };
    final side = _side(_sign);
    final shown = math.max(0.0, _offset * _sign);
    return Semantics(
      container: true,
      customSemanticsActions: actions.isEmpty ? null : actions,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onHorizontalDragDown: _down,
        onHorizontalDragStart: _start,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: _end,
        onHorizontalDragCancel: _cancel,
        child: Stack(children: [
          if (side != null && shown > 0)
            Positioned(
              top: 0,
              bottom: 0,
              left: _sign > 0 ? 0 : null,
              right: _sign < 0 ? 0 : null,
              width: shown,
              child: _under(side),
            ),
          Transform.translate(
            offset: Offset(_offset, 0),
            // a tap on an open row only closes it
            child: GestureDetector(
              excludeFromSemantics: true,
              onTap: open ? _close : null,
              child: AbsorbPointer(absorbing: open, child: widget.child),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _under(SwipeSide side) {
    final full = side.full;
    if (full != null && (_armed || side.buttons.isEmpty)) {
      // pale until letting go would do it
      return _Panel(full, faint: !_armed);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final a in side.buttons) Expanded(child: _Panel(a, onTap: () => _run(a))),
    ]);
  }
}

class _Panel extends StatelessWidget {
  const _Panel(this.action, {this.onTap, this.faint = false});

  final SwipeAction action;
  final VoidCallback? onTap;
  final bool faint;

  @override
  Widget build(BuildContext context) {
    final ink = faint ? action.ink.withValues(alpha: 0.6) : action.ink;
    // the row's own semantic actions already name these
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ColoredBox(
          color: faint ? Color.lerp(action.color, Wood.paper, 0.5)! : action.color,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(action.icon, size: 22, color: ink),
                const SizedBox(height: 2),
                Text(action.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, height: 1.25, color: ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
