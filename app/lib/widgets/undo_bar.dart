/// A strip at the foot of a page saying what was just done, with a way back.
/// Unlike a SnackBar it can carry a second button.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'study.dart';

/// How long the strip stays.
const kUndoStay = Duration(seconds: 6);

class UndoNotice {
  UndoNotice(this.text, {required this.onUndo, this.undoLabel = '復原', this.extraLabel, this.onExtra});

  final String text, undoLabel;
  final VoidCallback onUndo;

  /// A second button, shown when both are given.
  final String? extraLabel;
  final VoidCallback? onExtra;
}

/// Holds the one thing that can still be taken back. A new notice replaces the
/// old one; what the old one told of stays done.
class UndoController extends ChangeNotifier {
  UndoNotice? _now;
  UndoNotice? get current => _now;

  void show(UndoNotice notice) {
    _now = notice;
    notifyListeners();
  }

  void dismiss() {
    if (_now == null) return;
    _now = null;
    notifyListeners();
  }
}

/// Place it right above whatever sits at the bottom of the page. It takes no
/// room while there is nothing to undo.
class UndoBar extends StatefulWidget {
  const UndoBar({super.key, required this.controller});

  final UndoController controller;

  @override
  State<UndoBar> createState() => _UndoBarState();
}

class _UndoBarState extends State<UndoBar> {
  Timer? _timer;
  UndoNotice? _timed;
  bool _reader = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reader = MediaQuery.accessibleNavigationOf(context);
    if (reader != _reader) _timed = null;
    _reader = reader;
    _arm();
  }

  @override
  void didUpdateWidget(UndoBar old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _arm();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  void _changed() => setState(_arm);

  /// Starts the clock once for each notice. With a screen reader on, the strip
  /// waits until it is used.
  void _arm() {
    final n = widget.controller.current;
    if (n == _timed && n != null) return;
    _timer?.cancel();
    _timed = n;
    if (n != null && !_reader) {
      _timer = Timer(kUndoStay, () {
        if (widget.controller.current == n) widget.controller.dismiss();
      });
    }
  }

  void _press(UndoNotice n, VoidCallback then) {
    // a strip that is fading out no longer answers
    if (widget.controller.current != n) return;
    widget.controller.dismiss();
    then();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.controller.current;
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: Duration(milliseconds: still ? 0 : 220),
      transitionBuilder: (child, a) => FadeTransition(opacity: a, child: SizeTransition(sizeFactor: a, child: child)),
      child: n == null ? const SizedBox(width: double.infinity) : KeyedSubtree(key: ObjectKey(n), child: _strip(n)),
    );
  }

  Widget _strip(UndoNotice n) {
    final button = TextButton.styleFrom(foregroundColor: Wood.paper, minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 10));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Material(
          color: Wood.walnutDeep,
          elevation: 3,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Wood.buttonRadius))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
            // large letters push the buttons onto their own line
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(n.text, style: const TextStyle(color: Wood.paper, fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.4)),
                  ),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (n.extraLabel != null && n.onExtra != null)
                      TextButton(style: button, onPressed: () => _press(n, n.onExtra!), child: Text(n.extraLabel!)),
                    TextButton(style: button, onPressed: () => _press(n, n.onUndo), child: Text(n.undoLabel)),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
