/// The row of quick time chips. It wraps onto more lines when the letters are
/// large, and never takes the focus away from a field being typed in.
library;

import 'package:flutter/material.dart';

import '../core/quick_time.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import 'study.dart';

/// Asks for a date and then a time. Null when either is cancelled.
Future<DateTime?> askDateAndTime(BuildContext context, DateTime now) async {
  final day = await showDatePicker(
    context: context,
    initialDate: now,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: DateTime(2100),
    helpText: '選擇日期',
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
    helpText: '選擇提醒時間',
    builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
  );
  if (time == null) return null;
  return DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

class QuickTimeChips extends StatelessWidget {
  const QuickTimeChips({super.key, required this.now, required this.selected, required this.onSelected, this.chooseTime = askDateAndTime});

  final DateTime now;
  final QuickPick? selected;
  final ValueChanged<QuickPick> onSelected;

  /// What '選時間' opens. A time already past is passed on as it is; whoever
  /// saves it decides what that means.
  final Future<DateTime?> Function(BuildContext context, DateTime now) chooseTime;

  Future<void> _tap(BuildContext context, QuickTime kind) async {
    if (kind != QuickTime.pick) return onSelected(QuickPick(kind, resolveQuickTime(kind, now)!));
    final at = await chooseTime(context, now);
    if (at != null && context.mounted) onSelected(QuickPick(QuickTime.pick, at));
  }

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in quickTimesAt(now))
              _Chip(
                key: ValueKey(kind),
                label: quickTimeLabel(kind, now, picked: selected?.kind == QuickTime.pick ? selected!.at : null),
                selected: selected?.kind == kind,
                onTap: () => _tap(context, kind),
              ),
          ],
        ),
      );
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? Wood.walnut : Wood.paper,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(Wood.chip + Wood.round)),
            side: BorderSide(color: selected ? Wood.walnutDeep : Wood.line),
          ),
          child: InkWell(
            // no system click on top of ours
            enableFeedback: false,
            onTap: uiTap(onTap, UiSound.toggle),
            canRequestFocus: false,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, height: 1.3, color: selected ? Wood.paper : Lumi.ink)),
                ),
              ),
            ),
          ),
        ),
      );
}
