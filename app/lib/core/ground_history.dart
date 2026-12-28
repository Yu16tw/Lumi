import 'ground.dart';

/// One finished change of the ground: the cells before and after, by number.
typedef GroundStep = ({Map<int, GroundCell> before, Map<int, GroundCell> after});

/// What can be taken back and done again. Lives only in memory.
class GroundHistory {
  static const depth = 30;
  final List<GroundStep> _undo = [], _redo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// A new change: what had been taken back is gone.
  void push(Map<int, GroundCell> before, Map<int, GroundCell> after) {
    _redo.clear();
    _undo.add((before: before, after: after));
    if (_undo.length > depth) _undo.removeAt(0);
  }

  GroundStep? takeUndo() => _undo.isEmpty ? null : _undo.removeLast();
  GroundStep? takeRedo() => _redo.isEmpty ? null : _redo.removeLast();
  void undone(GroundStep s) => _redo.add(s);
  void redone(GroundStep s) => _undo.add(s);

  void clear() {
    _undo.clear();
    _redo.clear();
  }
}
