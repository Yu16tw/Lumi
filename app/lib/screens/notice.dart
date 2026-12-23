import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/audio_service.dart' show MotifMoment;
import '../core/cues.dart';
import '../core/models.dart';
import '../core/scheduler.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../data.dart';
import '../widgets/fx.dart';
import '../widgets/notice_ui.dart';
import '../widgets/notif_permission.dart';
import '../widgets/status_mark.dart';
import '../widgets/sprite.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'editor.dart';
import 'records.dart';
import '../widgets/study.dart';

/// 星光委託所 Starry Notice — where all of the user's life reminders live.
class StarryNoticeScreen extends StatefulWidget {
  final int initialTab;
  final NotifTarget? focus;
  final String? action;
  const StarryNoticeScreen({super.key, this.initialTab = 0, this.focus, this.action});

  @override
  State<StarryNoticeScreen> createState() => _StarryNoticeScreenState();
}

class _Reaction {
  final String creature, expression, text;
  final bool hop;
  _Reaction(this.creature, this.expression, this.text, {this.hop = false});
}

class _StarryNoticeScreenState extends State<StarryNoticeScreen> {
  final _fx = GlobalKey<FxLayerState>();
  final _bannerKey = GlobalKey();
  late int _tab = widget.initialTab;
  List<Occurrence> _today = [];
  String? _filter; // category key for the "all" tab
  _Reaction? _reaction;
  int _reactionId = 0;

  AppStore get store => Services.store;

  @override
  void initState() {
    super.initState();
    store.addListener(_reload);
    _reload();
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleFocus());
  }

  @override
  void dispose() {
    store.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final t = await store.today();
    if (mounted) setState(() => _today = t);
    final a = store.justUnlocked;
    if (a != null && mounted) {
      store.justUnlocked = null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Lumi.deepLavender,
        content: Text('獲得星光徽章「${a.name}」：${a.desc}'),
      ));
    }
  }

  Future<void> _handleFocus() async {
    final f = widget.focus;
    if (f == null) return;
    final r = store.reminderById(f.reminderId);
    if (r == null) return;
    if (widget.action == 'done') {
      _react(r, OccStatus.done);
    } else if (widget.action == 'snooze') {
      _react(r, OccStatus.snoozed);
    } else {
      final log = (await store.occurrences(dateOnly(f.occurrence), dateOnly(f.occurrence).add(const Duration(days: 1))))
          .where((o) => o.reminder.id == r.id && occKey(o.at) == occKey(f.occurrence))
          .firstOrNull;
      if (!mounted) return;
      await showReminderMoment(context, log ?? Occurrence(r, f.occurrence, null), onAct: _act);
    }
  }

  void _react(Reminder r, OccStatus s) {
    switch (s) {
      case OccStatus.done:
        cue(r.med != null ? Cue.medTaken : Cue.noticeDone);
        voiceCue(r.companion, 'happy');
        motifCue(r.companion, MotifMoment.commission);
      case OccStatus.snoozed:
        cue(Cue.noticeSnooze);
      case OccStatus.skipped:
        cue(Cue.noticeSkip);
      default:
    }
    final c = creatureById(r.companion);
    final who = c.zh;
    final reaction = switch (s) {
      OccStatus.done => _Reaction(r.companion, 'happy', '$who：完成「${r.title}」了！收下一顆星光～', hop: true),
      OccStatus.snoozed => _Reaction(r.companion, 'curious', '$who：好～我在這裡等你 ${r.snoozeMinutes} 分鐘'),
      OccStatus.skipped => _Reaction(r.companion, 'shy', '$who：沒關係，照自己的步調就好'),
      _ => _Reaction(r.companion, 'default', ''),
    };
    final id = ++_reactionId;
    setState(() => _reaction = reaction);
    if (s == OccStatus.done) {
      celebrate(context);
      final box = _bannerKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null) {
        _fx.currentState?.burst(box.localToGlobal(Offset(56, box.size.height / 2)), scale: 1.1);
      }
    }
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted && id == _reactionId) setState(() => _reaction = null);
    });
  }

  Future<void> _act(Occurrence o, OccStatus s) async {
    await store.act(o.reminder, o.at, s);
    if (mounted) _react(o.reminder, s);
  }

  Future<void> _openEditor([Reminder? r, String? categoryKey]) async {
    await Navigator.of(context).push(fadeRoute(ReminderEditor(
      reminder: r,
      categoryKey: categoryKey ?? (_filter ?? 'custom'),
    )));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.lavender,
        child: Stack(children: [
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('星光委託所', style: Wood.pageTitle),
                      Text('Starry Notice・寄給生活的小小星光信',
                          style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
                    ]),
                  ),
                  const Icon(Icons.mail_rounded, color: Lumi.deepLavender, size: 30),
                ]),
              ),
              const NotifOffBar(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: PillTabs(
                    labels: const ['今日', '全部委託', '紀錄'],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i)),
              ),
              Expanded(
                child: switch (_tab) {
                  0 => _todayView(),
                  1 => _allView(),
                  _ => const RecordsView(),
                },
              ),
              if (_tab < 2)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 14),
                  child: PuffyButton(
                    label: '寫一封新委託',
                    icon: Icons.edit_note_rounded,
                    color: const Color(0xFFB0705F),
                    onTap: () => _openEditor(),
                  ),
                ),
            ]),
          ),
          IgnorePointer(child: FxLayer(key: _fx)),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------ today

  Widget _banner() {
    final now = store.clock();
    final pending = _today.where((o) {
      final s = o.status(now);
      return s == OccStatus.pending || s == OccStatus.snoozed;
    }).toList();
    final done = _today.where((o) => o.status(now) == OccStatus.done).length;
    final name = store.prefs.nickname.isEmpty ? '' : '${store.prefs.nickname}，';
    String creature, expr, text;
    var hop = false;
    if (_reaction != null) {
      creature = _reaction!.creature;
      expr = _reaction!.expression;
      text = _reaction!.text;
      hop = _reaction!.hop;
    } else if (_today.isEmpty) {
      creature = store.prefs.defaultCompanion;
      expr = 'sleepy';
      text = '$name今天沒有委託，好好放鬆吧。想到什麼再寫給我就好～';
    } else if (pending.isEmpty) {
      creature = store.prefs.defaultCompanion;
      expr = 'love';
      text = '$name今天的星光信都處理好了，謝謝你好好照顧自己！';
    } else {
      final next = pending.first;
      creature = next.reminder.companion;
      expr = 'curious';
      text = '$name下一封是「${next.reminder.title}」，${hm(next.at.hour * 60 + next.at.minute)} 的時候我會來找你。';
    }
    final c = creatureById(creature);
    return Padding(
      key: _bannerKey,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        SizedBox(
          width: 104,
          height: 104,
          child: hop
              ? SpriteAnimation(key: ValueKey(_reactionId), frames: c.frames(clips[1]), fps: 12, loop: true, lively: true)
              : CompanionFace(creature: creature, expression: expr, size: 96),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: SpeechBubble(text, key: ValueKey(text))),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              StatusChip(OccStatus.done, text: '完成 $done / ${_today.length}'),
              if (pending.isNotEmpty) StatusChip(OccStatus.pending, text: '待處理 ${pending.length}'),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _todayView() {
    final now = store.clock();
    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        _banner(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: [
            SectionTitle('今天的星光信 ${now.month}/${now.day}（${weekdayNames[now.weekday - 1]}）'),
            ..._sameMinuteToday(now),
            if (_today.isEmpty)
              NoteCard(
                tint: Lumi.lavender,
                onTap: () => _openEditor(),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text('今天還沒有委託。\n點這裡或下方按鈕，寫下第一封吧！',
                      textAlign: TextAlign.center, style: TextStyle(color: Lumi.inkSoft, height: 1.5)),
                ),
              ),
            for (final o in _today) _OccurrenceCard(o: o, now: now, onAct: _act, onOpen: () => _openEditor(o.reminder)),
          ]),
        ),
      ],
    );
  }

  /// A gentle line when several letters still to come share a minute.
  List<Widget> _sameMinuteToday(DateTime now) {
    final at = <int, int>{};
    for (final o in _today) {
      if (o.reminder.active && o.status(now) == OccStatus.pending && o.at.isAfter(now)) {
        final m = o.at.hour * 60 + o.at.minute;
        at[m] = (at[m] ?? 0) + 1;
      }
    }
    final busy = [for (final e in at.entries) if (e.value > 1) '${hm(e.key)} 有 ${e.value} 封'];
    if (busy.isEmpty) return const [];
    return [
      Padding(
        key: const Key('same-minute'),
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text('${busy.join('、')}會一起抵達。想分開的話，點開其中一封改時間就好。',
            style: const TextStyle(fontSize: 12.5, height: 1.5, color: Lumi.inkSoft)),
      ),
    ];
  }

  // ------------------------------------------------------------------ all

  Widget _allView() {
    final cats = store.categories;
    final list = store.reminders
        .where((r) => _filter == null || store.categoryOf(r.categoryId).key == _filter)
        .toList()
      ..sort((a, b) => (a.times.firstOrNull ?? 0).compareTo(b.times.firstOrNull ?? 0));
    return Column(children: [
      SizedBox(
        height: math.max(48, textRoom(context, 14) + 24),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          children: [
            SoftChoice(label: '全部', selected: _filter == null, onTap: () => setState(() => _filter = null)),
            for (final c in cats)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: SoftChoice(
                  label: c.name,
                  color: Color(c.color),
                  leading: Icon(iconFor(c.icon), size: 16, color: deepen(Color(c.color), 0.5)),
                  selected: _filter == c.key,
                  onTap: () => setState(() => _filter = c.key),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? const Center(
                child: Text('這裡還沒有委託', style: TextStyle(color: Lumi.inkSoft)),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                children: [for (final r in list) _reminderTile(r)],
              ),
      ),
    ]);
  }

  Widget _reminderTile(Reminder r) {
    final cat = store.categoryOf(r.categoryId);
    return NoteCard(
      tint: Color(cat.color),
      faded: !r.enabled,
      onTap: () => _openEditor(r),
      child: Row(children: [
        IconBubble(icon: r.icon, color: cat.color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Lumi.ink)),
            const SizedBox(height: 2),
            Text(r.scheduleText, style: const TextStyle(color: Lumi.inkSoft, fontSize: 13)),
            const SizedBox(height: 4),
            Row(children: [
              CompanionFace(creature: r.companion, size: 22),
              const SizedBox(width: 6),
              if (r.med != null) ...[const MedMark(), const SizedBox(width: 4)],
              Flexible(
                child: Text(
                  r.med != null ? r.med!.summary : cat.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Lumi.inkSoft),
                ),
              ),
              if (!r.enabled) ...[
                const SizedBox(width: 6),
                const Text('暫停中', style: TextStyle(fontSize: 12, color: Color(0xFFB98A5E))),
              ],
            ]),
          ]),
        ),
        Switch(
          value: r.enabled,
          activeThumbColor: Colors.white,
          activeTrackColor: Lumi.deepLavender,
          onChanged: (v) => store.setEnabled(r, v),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, color: Lumi.inkSoft),
          onSelected: (v) async {
            if (v == 'edit') _openEditor(r);
            if (v == 'delete' && await confirmDelete(context, r)) await store.deleteReminder(r);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('編輯')),
            PopupMenuItem(value: 'delete', child: Text('刪除')),
          ],
        ),
      ]),
    );
  }
}

Future<bool> confirmDelete(BuildContext context, Reminder r) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('刪除這封委託？'),
        content: Text('「${r.title}」之後不會再提醒你。\n已經完成的紀錄會保留在紀錄頁。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('先不要')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('刪除')),
        ],
      ),
    ) ??
    false;

class _OccurrenceCard extends StatelessWidget {
  final Occurrence o;
  final DateTime now;
  final Future<void> Function(Occurrence, OccStatus) onAct;
  final VoidCallback onOpen;
  const _OccurrenceCard({required this.o, required this.now, required this.onAct, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final store = Services.store;
    final r = o.reminder;
    final cat = store.categoryOf(r.categoryId);
    final st = o.status(now);
    final open = st == OccStatus.pending || st == OccStatus.snoozed || st == OccStatus.unconfirmed;
    final sub = r.med != null ? r.med!.summary : (r.description.isNotEmpty ? r.description : cat.name);
    String? chipText;
    if (st == OccStatus.snoozed && o.log?.snoozeUntil != null) {
      final t = DateTime.fromMillisecondsSinceEpoch(o.log!.snoozeUntil!);
      chipText = '已延後至 ${hm(t.hour * 60 + t.minute)}';
    }
    return NoteCard(
      tint: Color(cat.color),
      faded: st == OccStatus.done || st == OccStatus.skipped,
      onTap: onOpen,
      child: Column(children: [
        Row(children: [
          // the hour stays on one line at every letter size
          SizedBox(
            width: 58,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(hm(o.at.hour * 60 + o.at.minute),
                  maxLines: 1, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Lumi.ink)),
            ),
          ),
          IconBubble(icon: r.icon, color: cat.color, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: Lumi.ink,
                    decoration: st == OccStatus.done ? TextDecoration.lineThrough : null,
                    decorationColor: Lumi.inkSoft,
                  )),
              Text(sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [
                if (r.med != null) const MedMark(),
                StatusChip(st, text: chipText),
              ]),
            ]),
          ),
          CompanionFace(
              creature: r.companion,
              size: 34,
              expression: switch (st) {
                OccStatus.done => 'happy',
                OccStatus.snoozed => 'curious',
                OccStatus.skipped => 'shy',
                _ => 'default',
              }),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 6, children: [
            if (open) ...[
              _SmallButton(label: '稍後', icon: Icons.hourglass_top_rounded, onTap: () => onAct(o, OccStatus.snoozed)),
              _SmallButton(label: '略過', icon: Icons.redo_rounded, onTap: () => onAct(o, OccStatus.skipped)),
              _SmallButton(label: '完成', icon: Icons.check_rounded, filled: true, onTap: () => onAct(o, OccStatus.done)),
            ] else
              TextButton(
                onPressed: () => store.undo(r, o.at),
                child: const Text('復原', style: TextStyle(color: Lumi.inkSoft)),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _SmallButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;
  const _SmallButton({required this.label, required this.icon, required this.onTap, this.filled = false});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? Lumi.deepLavender : Wood.paper,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: filled ? null : Border.all(color: const Color(0xFFCBB083), width: 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: filled ? Colors.white : Lumi.inkSoft),
            const SizedBox(width: 3),
            Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 13.5, color: filled ? Colors.white : Lumi.inkSoft)),
          ]),
        ),
      ),
    );
  }
}

/// The in-app "reminder moment" opened from a notification: the companion
/// comes over with the letter. Calm, one sheet, three clear choices.
Future<void> showReminderMoment(BuildContext context, Occurrence o,
    {required Future<void> Function(Occurrence, OccStatus) onAct}) {
  final r = o.reminder;
  final c = creatureById(r.companion);
  final store = Services.store;
  final cat = store.categoryOf(r.categoryId);
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    // tall enough for large letters; scrolls when even that is not
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
      decoration: BoxDecoration(
        color: Lumi.cream,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [BoxShadow(color: Lumi.deepLavender.withValues(alpha: 0.3), blurRadius: 24)],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(height: 150, child: SpriteAnimation(frames: c.frames(clips[0]), fps: 10, loop: true)),
          Text('${c.zh}送來一封星光信', style: const TextStyle(color: Lumi.inkSoft, fontSize: 13)),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconBubble(icon: r.icon, color: cat.color, size: 34),
            const SizedBox(width: 8),
            Flexible(
              child: Text(r.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Lumi.ink)),
            ),
          ]),
          const SizedBox(height: 4),
          if (r.med != null) const Padding(padding: EdgeInsets.only(bottom: 4), child: MedMark()),
          Text(
            [
              hm(o.at.hour * 60 + o.at.minute),
              if (r.med != null) r.med!.summary,
              if (r.description.isNotEmpty) r.description,
            ].join('・'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Lumi.inkSoft),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  onAct(o, OccStatus.snoozed);
                },
                child: Text('${r.snoozeMinutes} 分鐘後'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  onAct(o, OccStatus.skipped);
                },
                child: const Text('這次略過'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Lumi.deepLavender),
                onPressed: () {
                  Navigator.pop(ctx);
                  onAct(o, OccStatus.done);
                },
                child: const Text('完成了'),
              ),
            ),
          ]),
        ])),
      ),
    ),
  );
}
