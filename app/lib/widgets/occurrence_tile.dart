/// 清單裡的一列，以及長按、延後用的選單。
library;

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/quick_time.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import 'notice_ui.dart';
import 'quick_time_chips.dart';
import 'study.dart';

/// 左邊 48 dp 的圓圈完成，點其他地方打開表單，長按出選單。
/// 外距由清單給，滑開時底下的按鈕才會和卡片一樣高。
class OccurrenceTile extends StatelessWidget {
  const OccurrenceTile({
    super.key,
    required this.title,
    required this.color,
    required this.checked,
    required this.onCheck,
    this.when,
    this.subtitle,
    this.companion,
    this.expression = 'default',
    this.flagged = false,
    this.faded = false,
    this.marks = const [],
    this.trailing,
    this.footer,
    this.onTap,
    this.onLongPress,
  });

  final String title;
  final String? when, subtitle, companion;
  final String expression;
  final int color;
  final bool checked, flagged, faded;

  /// Null 時圓圈不能按（例如暫停中的提醒）。
  final VoidCallback? onCheck;
  final List<Widget> marks;
  final Widget? trailing, footer;
  final VoidCallback? onTap, onLongPress;

  @override
  Widget build(BuildContext context) {
    final tint = Color(color);
    return Opacity(
      opacity: faded ? 0.72 : 1,
      child: Container(
        decoration: studyPaper(color: Color.lerp(tint, Wood.main, 0.72)!),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const StudyBorder(),
            enableFeedback: false,
            onTap: uiTap(onTap, UiSound.tap),
            onLongPress: onLongPress,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 10, 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  _circle(tint),
                  const SizedBox(width: 4),
                  Expanded(child: _text()),
                  if (companion != null) ...[
                    const SizedBox(width: 6),
                    CompanionFace(creature: companion!, size: 34, expression: expression),
                  ],
                  ?trailing,
                ]),
                ?footer,
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _circle(Color tint) => Semantics(
        button: true,
        enabled: onCheck != null,
        label: checked ? '把「$title」放回待辦' : '完成「$title」',
        child: InkResponse(
          key: const Key('tile-check'),
          enableFeedback: false,
          onTap: onCheck,
          radius: 26,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                size: 28, color: onCheck == null ? Wood.line : deepen(tint, 0.5)),
          ),
        ),
      );

  Widget _text() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(
          TextSpan(children: [
            if (when != null) TextSpan(text: '$when  ', style: const TextStyle(fontWeight: FontWeight.w900)),
            TextSpan(
              text: title,
              style: TextStyle(decoration: checked ? TextDecoration.lineThrough : null, decorationColor: Lumi.inkSoft),
            ),
          ]),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Lumi.ink),
        ),
        if (subtitle != null)
          Text(subtitle!,
              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
        if (marks.isNotEmpty || flagged) ...[
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (flagged) const Icon(Icons.flag_rounded, size: 18, color: Lumi.deepLavender, semanticLabel: '已標記'),
            ...marks,
          ]),
        ],
      ]);
}

/// 列上的小按鈕（待整理的三個動作）。
class TileButton extends StatelessWidget {
  const TileButton({super.key, required this.label, required this.onTap, this.filled = false});

  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: filled ? Lumi.deepLavender : Wood.paper,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: filled ? null : Border.all(color: Wood.line, width: 1.5),
            ),
            child: Text(label,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: filled ? Colors.white : Lumi.inkSoft)),
          ),
        ),
      );
}

/// 長按選單與延後選單共用：回傳點到的那一項。
Future<T?> pickFromSheet<T>(BuildContext context, {required String title, required List<(T, String, IconData)> items}) =>
    showModalBottomSheet<T>(
      context: context,
      backgroundColor: Lumi.cream,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Lumi.ink)),
            ),
            for (final (value, label, icon) in items)
              ListTile(
                leading: Icon(icon, color: Lumi.deepLavender),
                title: Text(label, style: const TextStyle(color: Lumi.ink)),
                onTap: () => Navigator.pop(ctx, value),
              ),
          ]),
        ),
      ),
    );

/// 延後到什麼時候；取消回傳 null。
///
/// 藥物只給原本的幾個分鐘數。重複（或一天多次）的提醒，[before] 是下一次的時間，
/// 晚於它的選項不顯示。
Future<DateTime?> askSnooze(BuildContext context, Reminder r, DateTime now, {DateTime? before}) async {
  bool fits(DateTime t) => before == null || t.isBefore(before);
  final items = <(int, String, IconData)>[];
  final times = <DateTime?>[];
  void offer(String label, DateTime? at, IconData icon) {
    if (at != null && !fits(at)) return;
    items.add((times.length, label, icon));
    times.add(at);
  }

  DateTime after(int minutes) => now.add(Duration(minutes: minutes));
  if (r.med != null) {
    for (final m in snoozeChoices) {
      offer('$m 分鐘後', after(m), Icons.hourglass_top_rounded);
    }
  } else {
    offer('${r.snoozeMinutes} 分鐘後', after(r.snoozeMinutes), Icons.hourglass_top_rounded);
    if (r.snoozeMinutes != 60) offer('1 小時後', after(60), Icons.schedule_rounded);
    for (final k in [QuickTime.tonight, QuickTime.tomorrowMorning]) {
      final at = resolveQuickTime(k, now);
      if (at != null) offer(quickTimeLabel(k, now), at, k == QuickTime.tonight ? Icons.bedtime_rounded : Icons.wb_sunny_rounded);
    }
    offer('選時間', null, Icons.event_rounded);
  }
  if (items.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('下一次很快就到了，到時再提醒你')));
    return null;
  }
  final picked = await pickFromSheet<int>(context, title: '晚一點再提醒', items: items);
  if (picked == null || !context.mounted) return null;
  if (times[picked] case final at?) return at;
  final at = await askDateAndTime(context, now);
  if (at == null || !context.mounted) return null;
  if (!at.isAfter(now) || !fits(at)) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(at.isAfter(now) ? '這個時間超過下一次了，換早一點的吧' : '這個時間已經過了，換晚一點的吧')));
    return null;
  }
  return at;
}
