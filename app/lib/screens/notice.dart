import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/audio_service.dart' show MotifMoment;
import '../core/cues.dart';
import '../core/agenda.dart';
import '../core/models.dart';
import '../core/quick_time.dart';
import '../core/reminder_extras.dart';
import '../core/scheduler.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../data.dart';
import '../widgets/fx.dart';
import '../widgets/notice_ui.dart';
import '../widgets/notif_permission.dart';
import '../widgets/occurrence_tile.dart';
import '../widgets/smart_list_bar.dart';
import '../widgets/status_mark.dart';
import '../widgets/sprite.dart';
import '../widgets/swipe_row.dart';
import '../widgets/undo_bar.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'editor.dart';
import 'notes.dart';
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
  /// 這次開 App 做過的動作，「放回待辦」時連星光一起收回。
  static final _receipts = Expando<Map<String, ActReceipt>>();

  final _fx = GlobalKey<FxLayerState>();
  final _bannerKey = GlobalKey();
  final _swipes = SwipeGroup();
  final _undo = UndoController();

  /// Null 是紀錄頁。
  late SmartList? _list = switch (widget.initialTab) { 1 => SmartList.all, 2 => null, _ => SmartList.today };
  SmartData _data = const SmartData();
  String? _filter; // category key for the "all" list
  bool _showFinished = false, _showOlder = false;
  int _doneLimit = kDonePage;
  int _load = 0;
  final _busy = <String>{};
  DateTime? _celebrated;
  _Reaction? _reaction;
  int _reactionId = 0;

  AppStore get store => Services.store;
  Map<String, ActReceipt> get _mine => _receipts[store] ??= {};

  static String _key(int reminderId, DateTime at) => '$reminderId|${occKey(at)}';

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
    _swipes.dispose();
    _undo.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final load = ++_load;
    final data = await SmartData.load(store, doneLimit: _doneLimit);
    // 舊的讀取比較晚回來時不蓋掉新的
    if (mounted && load == _load) setState(() => _data = data);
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

  void _show(SmartList? list) {
    _swipes.closeAll();
    setState(() => _list = list);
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

  void _react(Reminder r, OccStatus s, {DateTime? until}) {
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
    final later = until == null ? '${r.snoozeMinutes} 分鐘' : '到 ${quickTimeWhen(until, store.clock())}';
    final reaction = switch (s) {
      OccStatus.done => _Reaction(r.companion, 'happy', '$who：完成「${r.title}」了！收下一顆星光～', hop: true),
      OccStatus.snoozed => _Reaction(r.companion, 'curious', '$who：好～我在這裡等你 $later'),
      OccStatus.skipped => _Reaction(r.companion, 'shy', '$who：沒關係，照自己的步調就好'),
      _ => _Reaction(r.companion, 'default', ''),
    };
    final id = ++_reactionId;
    setState(() => _reaction = reaction);
    if (s == OccStatus.done) _sparkle();
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted && id == _reactionId) setState(() => _reaction = null);
    });
  }

  /// 連續完成時只有第一件放完整光圈，其餘只有小星塵。
  void _sparkle() {
    final now = DateTime.now();
    final again = _celebrated != null && now.difference(_celebrated!) < const Duration(seconds: 2);
    _celebrated = now;
    if (!again) celebrate(context);
    final box = _bannerKey.currentContext?.findRenderObject() as RenderBox?;
    final at = box != null
        ? box.localToGlobal(Offset(56, box.size.height / 2))
        : MediaQuery.sizeOf(context).center(Offset.zero);
    _fx.currentState?.burst(at, scale: again ? 0.6 : 1.1);
  }

  // ---------------------------------------------------------------- actions

  Future<void> _act(Occurrence o, OccStatus s, {DateTime? until}) async {
    final r = o.reminder;
    final key = _key(r.id!, o.at);
    if (!_busy.add(key)) return;
    try {
      final receipt = await store.act(r, o.at, s, until: until);
      _mine[key] = receipt;
      if (!mounted) return;
      _react(r, s, until: until);
      final today = sameDay(o.at, store.clock());
      _undo.show(UndoNotice(
        switch (s) {
          OccStatus.done => today ? '完成了「${r.title}」' : '${o.at.month}/${o.at.day} 這次先完成了',
          OccStatus.skipped => '好，這封先收起來。',
          _ => '好，晚一點再提醒「${r.title}」',
        },
        onUndo: () => store.undoAct(receipt),
      ));
    } finally {
      _busy.remove(key);
    }
  }

  Future<void> _putBack(Reminder r, DateTime at) async {
    final key = _key(r.id!, at);
    if (!_busy.add(key)) return;
    try {
      final receipt = _mine.remove(key);
      if (receipt == null || !await store.undoAct(receipt)) await store.undo(r, at);
    } finally {
      _busy.remove(key);
    }
  }

  Future<void> _snooze(Occurrence o) async {
    final r = o.reminder;
    final now = store.clock();
    final single = r.repeat == Repeat.once && r.times.length == 1;
    final next = single ? null : nextOpen(r, o.at.isAfter(now) ? o.at : now, const {});
    final until = await askSnooze(context, r, now, before: next);
    if (until == null || !mounted) return;
    // 藥物保留原定時間，只延後這一次
    if (single && r.med == null) {
      await _move(o, until);
    } else {
      await _act(o, OccStatus.snoozed, until: until);
    }
  }

  /// 單次且只有一個時間：直接改日期與時間，不留下舊日期的影子。
  Future<void> _move(Occurrence o, DateTime to) async {
    final old = o.reminder;
    final log = o.log;
    await store.saveReminder(old.copyWith(startDate: dateOnly(to), times: [to.hour * 60 + to.minute], clearEndDate: true));
    if (log != null) await store.undo(old, o.at);
    if (!mounted) return;
    _react(old, OccStatus.snoozed, until: to);
    _undo.show(UndoNotice('改到 ${quickTimeWhen(to, store.clock(), sayToday: true)} 了', onUndo: () async {
      await store.saveReminder(old);
      if (log?.status == OccStatus.snoozed && log!.snoozeUntil != null) {
        await store.act(old, o.at, OccStatus.snoozed, until: DateTime.fromMillisecondsSinceEpoch(log.snoozeUntil!));
      }
    }));
  }

  Future<void> _flag(Reminder r) async {
    await ReminderExtras(store.prefs).setFlag(r.uid, !_data.flagged.contains(r.uid));
    store.touch();
  }

  /// 14 天以前的一次收好，可以整批復原。
  Future<void> _setAllDown(List<Occurrence> older) async {
    if (!_busy.add('all-down')) return;
    try {
      final receipts = <ActReceipt>[];
      for (final o in older) {
        receipts.add(await store.act(o.reminder, o.at, OccStatus.skipped));
      }
      if (!mounted) return;
      cue(Cue.noticeSkip);
      _undo.show(UndoNotice('都收好了，桌面空出來了。', onUndo: () async {
        for (final receipt in receipts.reversed) {
          await store.undoAct(receipt);
        }
      }));
    } finally {
      _busy.remove('all-down');
    }
  }

  Future<void> _menu(Reminder r, Occurrence? o) async {
    final open = o != null && isOpen(o);
    final picked = await pickFromSheet<String>(context, title: r.title, items: [
      if (open) ('done', '完成', Icons.check_rounded),
      if (o != null && !open) ('back', '放回待辦', Icons.undo_rounded),
      if (open) ('snooze', '延後', Icons.hourglass_top_rounded),
      if (!r.deleted) ('flag', _data.flagged.contains(r.uid) ? '取消標記' : '標記', Icons.flag_rounded),
      if (open) ('skip', '略過', Icons.redo_rounded),
      if (!r.deleted) ('edit', '編輯', Icons.edit_rounded),
      if (!r.deleted) ('delete', '刪除', Icons.delete_outline_rounded),
    ]);
    if (picked == null || !mounted) return;
    switch (picked) {
      case 'done':
        await _act(o!, OccStatus.done);
      case 'back':
        await _putBack(r, o!.at);
      case 'snooze':
        await _snooze(o!);
      case 'flag':
        await _flag(r);
      case 'skip':
        await _act(o!, OccStatus.skipped);
      case 'edit':
        await _openEditor(r);
      case 'delete':
        if (await confirmDelete(context, r)) await store.deleteReminder(r);
    }
  }

  Future<void> _openEditor([Reminder? r, String? categoryKey]) async {
    _swipes.closeAll();
    await Navigator.of(context).push(fadeRoute(ReminderEditor(
      reminder: r,
      categoryKey: categoryKey ?? (_filter ?? 'custom'),
    )));
  }

  // ---------------------------------------------------------------- page

  @override
  Widget build(BuildContext context) {
    final now = store.clock();
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.lavender,
        child: Stack(children: [
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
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
                  _headerButton('手札', () => Navigator.of(context).push(fadeRoute(const NotesScreen()))),
                  _headerButton('紀錄', () => _show(null), selected: _list == null),
                ]),
              ),
              const NotifOffBar(),
              SmartListBar(
                selected: _list,
                onSelected: _show,
                todayOpen: _data.today.where(isOpen).length,
                hasTidy: _data.tidy.isNotEmpty,
              ),
              Expanded(
                child: switch (_list) {
                  SmartList.today => _todayView(now),
                  SmartList.tidy => _tidyView(now),
                  SmartList.scheduled => _scheduledView(now),
                  SmartList.all => _allView(now),
                  SmartList.flagged => _flaggedView(now),
                  SmartList.done => _doneView(now),
                  null => const RecordsView(),
                },
              ),
              UndoBar(controller: _undo),
              if (_list != null)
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

  Widget _headerButton(String label, VoidCallback onTap, {bool selected = false}) => TextButton(
        key: Key('header-$label'),
        style: TextButton.styleFrom(
          foregroundColor: Lumi.ink,
          backgroundColor: selected ? Wood.paperDeep : null,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        onPressed: onTap,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      );

  Widget _page(List<Widget> children) =>
      ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), children: children);

  Widget _empty(String text, {VoidCallback? onTap}) => NoteCard(
        tint: Lumi.lavender,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: SizedBox(
            width: double.infinity,
            child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Lumi.inkSoft, height: 1.5)),
          ),
        ),
      );

  // ---------------------------------------------------------------- rows

  Widget _swipe(Object key, Widget child, {Reminder? r, Occurrence? o}) {
    final open = o != null && isOpen(o);
    final snooze = SwipeAction(label: '延後', icon: Icons.hourglass_top_rounded, onPressed: () => _snooze(o!));
    final flag = r == null || r.deleted
        ? null
        : SwipeAction(
            label: _data.flagged.contains(r.uid) ? '取消標記' : '標記',
            icon: Icons.flag_rounded,
            color: Lumi.lavender,
            onPressed: () => _flag(r),
          );
    return Padding(
      key: ValueKey(key),
      padding: const EdgeInsets.only(bottom: Wood.gap),
      child: SwipeRow(
        group: _swipes,
        leftSwipe: o == null
            ? null
            : SwipeSide(
                full: open
                    ? SwipeAction(label: '完成', icon: Icons.check_rounded, color: const Color(0xFFD9EBDD), onPressed: () => _act(o, OccStatus.done))
                    : SwipeAction(label: '放回待辦', icon: Icons.undo_rounded, onPressed: () => _putBack(o.reminder, o.at)),
              ),
        rightSwipe: flag == null ? null : SwipeSide(buttons: [if (open) snooze, flag], full: open ? snooze : null),
        child: child,
      ),
    );
  }

  String _subtitle(Reminder r) =>
      r.med != null ? r.med!.summary : (r.description.isNotEmpty ? r.description : store.categoryOf(r.categoryId).name);

  /// 一次要發生的委託。[when] 是左邊顯示的時間。
  Widget _occurrence(Occurrence o, DateTime now, {required String when, Widget? footer}) {
    final r = o.reminder;
    final st = o.status(now);
    final done = st == OccStatus.done;
    String? chipText;
    if (st == OccStatus.snoozed && o.log?.snoozeUntil != null) {
      final t = whenOf(o);
      chipText = '已延後至 ${hm(t.hour * 60 + t.minute)}';
    }
    return _swipe(
      _key(r.id!, o.at),
      r: r,
      o: o,
      OccurrenceTile(
        title: r.title,
        when: when,
        subtitle: _subtitle(r),
        color: store.categoryOf(r.categoryId).color,
        companion: r.companion,
        expression: switch (st) {
          OccStatus.done => 'happy',
          OccStatus.snoozed => 'curious',
          OccStatus.skipped => 'shy',
          _ => 'default',
        },
        checked: done,
        faded: done || st == OccStatus.skipped,
        flagged: _data.flagged.contains(r.uid),
        marks: [
          if (r.med != null) const MedMark(),
          if (st != OccStatus.pending) StatusChip(st, text: chipText),
        ],
        onCheck: () => done ? _putBack(r, o.at) : _act(o, OccStatus.done),
        onTap: r.deleted ? null : () => _openEditor(r),
        onLongPress: () => _menu(r, o),
        footer: footer,
      ),
    );
  }

  /// 一個提醒本身（全部、已標記）；圓圈完成最近一次還沒處理的。
  Widget _reminder(Reminder r, {bool toggle = false}) {
    final o = _data.targets[r.id];
    final finished = _data.finished.contains(r.id);
    final cat = store.categoryOf(r.categoryId);
    return _swipe(
      'r${r.id}',
      r: r,
      o: o,
      OccurrenceTile(
        title: r.title,
        subtitle: '${r.scheduleText}・${r.med != null ? r.med!.summary : cat.name}',
        color: cat.color,
        companion: toggle ? null : r.companion,
        checked: finished,
        faded: !r.enabled || finished,
        flagged: _data.flagged.contains(r.uid),
        marks: [
          if (r.med != null) const MedMark(),
          if (!r.enabled) const Text('暫停中', style: TextStyle(fontSize: 12, color: Color(0xFF8A6440))),
        ],
        onCheck: o == null ? null : () => _act(o, OccStatus.done),
        onTap: () => _openEditor(r),
        onLongPress: () => _menu(r, o),
        trailing: !toggle
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: [
                Switch(
                  value: r.enabled,
                  activeThumbColor: Colors.white,
                  activeTrackColor: Lumi.deepLavender,
                  onChanged: (v) => store.setEnabled(r, v),
                ),
                IconButton(
                  tooltip: '更多',
                  icon: const Icon(Icons.more_vert_rounded, color: Lumi.inkSoft),
                  onPressed: () => _menu(r, o),
                ),
              ]),
      ),
    );
  }

  // ------------------------------------------------------------------ today

  Widget _banner(DateTime now) {
    final today = _data.today;
    final pending = today.where(isOpen).toList();
    final done = today.where((o) => o.status(now) == OccStatus.done).length;
    final name = store.prefs.nickname.isEmpty ? '' : '${store.prefs.nickname}，';
    String creature, expr, text;
    var hop = false;
    if (_reaction != null) {
      creature = _reaction!.creature;
      expr = _reaction!.expression;
      text = _reaction!.text;
      hop = _reaction!.hop;
    } else if (today.isEmpty) {
      creature = store.prefs.defaultCompanion;
      expr = 'sleepy';
      text = '$name今天沒有委託，好好放鬆吧。想到什麼再寫給我就好～';
    } else if (pending.isEmpty) {
      creature = store.prefs.defaultCompanion;
      expr = 'love';
      text = '$name今天的星光信都處理好了，謝謝你好好照顧自己！';
    } else {
      final next = pending.first;
      final at = shownAt(next);
      creature = next.reminder.companion;
      expr = 'curious';
      text = '$name下一封是「${next.reminder.title}」，${hm(at.hour * 60 + at.minute)} 的時候我會來找你。';
    }
    final c = creatureById(creature);
    return Padding(
      key: _bannerKey,
      padding: const EdgeInsets.only(top: 2, bottom: 4),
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
              StatusChip(OccStatus.done, text: '完成 $done / ${today.length}'),
              if (pending.isNotEmpty) StatusChip(OccStatus.pending, text: '待處理 ${pending.length}'),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _todayView(DateTime now) {
    final today = _data.today;
    // 做完和放下的排在下面
    final rows = [...today.where(isOpen), ...today.where((o) => !isOpen(o))];
    return _page([
      _banner(now),
      SectionTitle('今天的星光信 ${now.month}/${now.day}（${weekdayNames[now.weekday - 1]}）'),
      ..._sameMinuteToday(now),
      if (today.isEmpty) _empty('今天還沒有委託。\n點這裡或下方按鈕，寫下第一封吧！', onTap: () => _openEditor()),
      for (final o in rows) _occurrence(o, now, when: hm(shownAt(o).hour * 60 + shownAt(o).minute)),
    ]);
  }

  /// A gentle line when several letters still to come share a minute.
  List<Widget> _sameMinuteToday(DateTime now) {
    final at = <int, int>{};
    for (final o in _data.today) {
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

  // ------------------------------------------------------------------ tidy

  Widget _tidyView(DateTime now) {
    final cut = DateTime(now.year, now.month, now.day - 14);
    final recent = _data.tidy.where((o) => !o.at.isBefore(cut)).toList();
    final older = _data.tidy.where((o) => o.at.isBefore(cut)).toList();
    return _page([
      if (_data.tidy.isEmpty)
        _empty('之後錯過時間的委託，會先在這裡等你。')
      else
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Text('時間過了也沒關係。想做的換個時間，不想做的就先放下。', style: TextStyle(height: 1.5, color: Lumi.inkSoft)),
        ),
      for (final o in recent) _tidyRow(o, now),
      if (older.isNotEmpty) ...[
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8, children: [
          TextButton.icon(
            key: const Key('tidy-older'),
            onPressed: () => setState(() => _showOlder = !_showOlder),
            icon: Icon(_showOlder ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            label: const Text('更早的'),
          ),
          TextButton(key: const Key('tidy-all-down'), onPressed: () => _setAllDown(older), child: const Text('都先放下')),
        ]),
        if (_showOlder)
          for (final o in older) _tidyRow(o, now),
      ],
    ]);
  }

  Widget _tidyRow(Occurrence o, DateTime now) {
    final med = o.reminder.med != null;
    return _occurrence(
      o,
      now,
      when: '${o.at.month}/${o.at.day} ${hm(o.at.hour * 60 + o.at.minute)}',
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 0, 0),
        child: SizedBox(
          width: double.infinity,
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 6, children: [
              TileButton(label: med ? '其實吃過了' : '其實完成了', filled: true, onTap: () => _act(o, OccStatus.done)),
              if (!med) TileButton(label: '換個時間', onTap: () => _snooze(o)),
              TileButton(label: '這次先放下', onTap: () => _act(o, OccStatus.skipped)),
            ]),
            if (med)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('漏掉的藥要不要補，請問醫師或藥師。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
              ),
          ]),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- scheduled

  Widget _scheduledView(DateTime now) {
    final today = dateOnly(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final nextMonday = DateTime(today.year, today.month, today.day + 8 - today.weekday);
    String group(Occurrence o) {
      final d = dateOnly(whenOf(o));
      if (d == today) return '今天';
      if (d == tomorrow) return '明天';
      return d.isBefore(nextMonday) ? '本週' : '之後';
    }

    final rows = <Widget>[];
    String? last;
    for (final o in _data.scheduled) {
      final g = group(o);
      if (g != last) rows.add(SectionTitle(last = g));
      final at = whenOf(o);
      rows.add(_occurrence(o, now,
          when: g == '今天' || g == '明天' ? hm(at.hour * 60 + at.minute) : quickTimeWhen(at, now)));
    }
    return _page([if (rows.isEmpty) _empty('還沒有排好的委託') else ...rows]);
  }

  // ------------------------------------------------------------ all, flagged

  int _firstTime(Reminder r) => r.times.firstOrNull ?? 0;

  Widget _allView(DateTime now) {
    final cats = store.categories;
    final inCategory = store.reminders
        .where((r) => _filter == null || store.categoryOf(r.categoryId).key == _filter)
        .toList()
      ..sort((a, b) => _firstTime(a).compareTo(_firstTime(b)));
    final finished = inCategory.where((r) => _data.finished.contains(r.id)).length;
    final list = [
      for (final r in inCategory)
        if (_showFinished || !_data.finished.contains(r.id)) r,
    ];
    return Column(children: [
      SizedBox(
        height: math.max(48, textRoom(context, 14) + 24),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          children: [
            SoftChoice(label: '所有分類', selected: _filter == null, onTap: () => setState(() => _filter = null)),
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
        child: _page([
          if (list.isEmpty) _empty('這裡還沒有委託'),
          for (final r in list) _reminder(r, toggle: true),
          if (finished > 0)
            TextButton(
              key: const Key('show-finished'),
              onPressed: () => setState(() => _showFinished = !_showFinished),
              child: Text(_showFinished ? '收起做完的單次委託' : '顯示做完的單次委託'),
            ),
        ]),
      ),
    ]);
  }

  Widget _flaggedView(DateTime now) {
    final list = store.reminders.where((r) => _data.flagged.contains(r.uid)).toList();
    DateTime when(Reminder r) {
      final o = _data.targets[r.id];
      return o == null ? DateTime(9999) : whenOf(o);
    }

    list.sort((a, b) => when(a).compareTo(when(b)));
    return _page([
      if (list.isEmpty) _empty('向右滑或長按一封委託，就能標記起來'),
      for (final r in list) _reminder(r),
    ]);
  }

  // ------------------------------------------------------------------ done

  Widget _doneView(DateTime now) {
    final rows = <Widget>[];
    String? last;
    for (final log in _data.done) {
      final r = store.reminderById(log.reminderId);
      if (r == null) continue;
      final acted = DateTime.fromMillisecondsSinceEpoch(log.actedAt);
      final day = sameDay(acted, now) ? '今天' : '${acted.year == now.year ? '' : '${acted.year}/'}${acted.month}/${acted.day}';
      if (day != last) rows.add(SectionTitle(last = day));
      final o = Occurrence(r, log.occurrence, log);
      rows.add(_swipe(
        'log${log.id}',
        o: o,
        OccurrenceTile(
          title: r.title,
          when: hm(acted.hour * 60 + acted.minute),
          subtitle: _subtitle(r),
          color: store.categoryOf(r.categoryId).color,
          companion: r.companion,
          expression: 'happy',
          checked: true,
          marks: [if (r.med != null) const MedMark()],
          onCheck: () => _putBack(r, log.occurrence),
          onTap: r.deleted ? null : () => _openEditor(r),
          onLongPress: () => _menu(r, o),
        ),
      ));
    }
    return _page([
      if (rows.isEmpty) _empty('完成的委託會收在這裡') else ...rows,
      if (_data.moreDone)
        TextButton(
          onPressed: () {
            _doneLimit += kDonePage;
            _reload();
          },
          child: const Text('再看更早的'),
        ),
    ]);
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
