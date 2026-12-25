import 'dart:async';

import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/moods.dart';
import '../core/note_book.dart';
import '../core/notes.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import '../widgets/note_paper.dart';
import '../widgets/notice_ui.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'editor.dart';
import 'note_keepsake.dart';

/// What the editor hands back to the page that opened it.
typedef NoteReply = ({String friend, String line});

NoteBook noteBook(AppStore s) => NoteBook(s.prefs, s.notes);

/// Puts a note in the trash and offers to take it back.
Future<void> trashWithUndo(ScaffoldMessengerState messenger, AppStore store, int id) async {
  await noteBook(store).trash(id);
  store.touch();
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: const Text('收進暫存區了，7 天內都拿得回來。'),
      persist: false,
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
          label: '復原',
          textColor: Wood.paperDeep,
          onPressed: () async {
            await noteBook(store).restore(id);
            store.touch();
          }),
    ));
}

class NoteEditor extends StatefulWidget {
  final Note? note;
  const NoteEditor({super.key, this.note});

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> with WidgetsBindingObserver {
  AppStore get store => Services.store;
  late final NoteBook book = noteBook(store);

  late Note n = widget.note ?? const Note(moodCreatureId: 'lumia');
  late NoteMeta m = n.id == null ? const NoteMeta(tags: ['靈感'], paper: 'wood') : book.meta(n.id!);
  final _title = TextEditingController();
  final _content = TextEditingController();

  /// How things stood when last saved, to tell whether anything changed.
  late String _saved;
  bool _restored = false, _covered = false, _busy = false, _done = false;
  Timer? _draftTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _title.text = n.title;
    _content.text = n.content;
    _saved = _snapshot();
    final d = book.draft(n.id);
    if (d != null) {
      _apply(d);
      _restored = _snapshot() != _saved;
    }
    _covered = n.id != null && m.private;
    _title.addListener(_touched);
    _content.addListener(_touched);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _draftTimer?.cancel();
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _writeDraft();
  }

  Note get _current => n.copyWith(title: _title.text.trim(), content: _content.text);

  String _snapshot() => '${_draftNow().toJson()}';

  NoteDraft _draftNow() => NoteDraft(
        title: _title.text,
        content: _content.text,
        category: n.category,
        colorTag: n.colorTag,
        creature: n.moodCreatureId,
        pinned: n.isPinned,
        meta: m,
      );

  void _apply(NoteDraft d) {
    _title.text = d.title;
    _content.text = d.content;
    n = n.copyWith(
        category: d.category,
        colorTag: d.colorTag,
        moodCreatureId: d.creature,
        clearMood: d.creature == null,
        isPinned: d.pinned);
    m = d.meta;
  }

  void _touched() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), _writeDraft);
    if (mounted) setState(() {});
  }

  /// Keeps what is on the page, in case the app goes away before it is saved.
  void _writeDraft() {
    if (_done) return;
    final empty = n.id == null && _current.isEmpty;
    if (empty || _snapshot() == _saved) {
      book.clearDraft(n.id);
    } else {
      book.saveDraft(n.id, _draftNow());
    }
  }

  void _change(void Function() edit) {
    setState(edit);
    _touched();
  }

  void _dropDraft() {
    final was = widget.note ?? const Note(moodCreatureId: 'lumia');
    setState(() {
      n = was;
      m = was.id == null ? const NoteMeta(tags: ['靈感'], paper: 'wood') : book.meta(was.id!);
      _title.text = was.title;
      _content.text = was.content;
      _restored = false;
    });
    _draftTimer?.cancel();
    book.clearDraft(n.id);
  }

  bool _unchanged(Note cur) => cur.isEmpty || (n.id != null && _snapshot() == _saved);

  Future<int?> _save({bool pop = true}) async {
    if (_busy) return null;
    _busy = true;
    try {
      _draftTimer?.cancel();
      final cur = _current;
      final navigator = Navigator.of(context);
      if (_unchanged(cur)) {
        await book.clearDraft(n.id);
        if (pop) {
          _done = true;
          navigator.pop();
        }
        return n.id;
      }
      final reply = pickReply();
      m = m.copyWith(replyFriend: reply.friend, replyLine: reply.line);
      final wasNew = n.id == null;
      final id = await book.save(cur, m);
      await book.clearDraft(wasNew ? null : id);
      n = (await store.notes.byId(id))!;
      _saved = _snapshot();
      cue(Cue.notePin);
      store.touch();
      if (pop) {
        _done = true;
        navigator.pop<NoteReply>(reply);
      }
      return id;
    } finally {
      _busy = false;
    }
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// 一鍵轉提醒: opens the reminder editor pre-filled from this note; once the
  /// reminder is saved the note and the reminder point at each other.
  Future<void> _toReminder() async {
    final cur = _current;
    if (cur.isEmpty) return _say('先寫一點內容，再變成提醒吧');
    if (m.private) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('帶到提醒裡嗎？'),
          content: const Text('提醒的文字會出現在通知上，旁邊的人可能看得到。手札本身還是收在信封裡。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('先不要')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('帶過去')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final noteId = await _save(pop: false);
    if (noteId == null || !mounted) return;
    final body = cur.content.trim();
    final draft = store.draft(categoryKey: noteToReminderCategory[n.category] ?? 'custom').copyWith(
          title: cur.displayTitle.length > 30 ? cur.displayTitle.substring(0, 30) : cur.displayTitle,
          description: body.length > 120 ? '${body.substring(0, 120)}…' : body,
          companion: cur.moodCreatureId,
        );
    final id = await Navigator.of(context).push<int>(fadeRoute(ReminderEditor(reminder: draft)));
    if (id == null) return;
    await store.notes.link(noteId, id);
    n = (await store.notes.byId(noteId))!;
    if (!mounted) return;
    setState(() {});
    _say('已變成提醒，手札和提醒互相連結囉');
  }

  Future<void> _menu(String what) async {
    switch (what) {
      case 'archive':
        _change(() => n = n.copyWith(isArchived: !n.isArchived, isPinned: false));
        await _save();
      case 'trash':
        final messenger = ScaffoldMessenger.of(context);
        final navigator = Navigator.of(context);
        // what is on the page goes into the trash with it
        final id = await _save(pop: false);
        _done = true;
        _draftTimer?.cancel();
        if (id == null) {
          // nothing was written yet: only the half-page to forget
          await book.clearDraft(null);
        } else {
          await trashWithUndo(messenger, store, id);
        }
        navigator.pop();
    }
  }

  Future<void> _newTag() async {
    final text = await showDialog<String>(context: context, builder: (_) => const _TagDialog());
    final tag = await book.addTag(text ?? '');
    if (tag == null || !mounted) return;
    final tags = m.tagsFor(n);
    if (!tags.contains(tag)) _setTags([...tags, tag]);
  }

  Future<void> _dropTag(String tag) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('拿掉「$tag」這個標籤？'),
        content: const Text('手札都會留著，只是不再貼這張標籤。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('先不要')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('拿掉')),
        ],
      ),
    );
    if (ok != true) return;
    await book.removeTag(tag);
    if (mounted) _setTags(m.tagsFor(n).where((t) => t != tag).toList());
  }

  void _setTags(List<String> tags) => _change(() {
        m = m.copyWith(tags: tags);
        n = n.copyWith(category: NoteBook.categoryFor(tags, n.category));
      });

  void _useTemplate(NoteTemplate t) {
    if (_title.text.trim().isEmpty) _title.text = t.title;
    _content.text = t.content;
    final tags = m.tagsFor(n);
    _setTags([t.tag, ...tags.where((x) => x != t.tag && x != '靈感')]);
  }

  @override
  Widget build(BuildContext context) {
    final c = noteTint(n, m);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _save();
      },
      child: Scaffold(
        body: SkyBackdrop(
          tint: c,
          child: SafeArea(
            child: Column(children: [
              _header(),
              Expanded(
                child: _covered
                    ? _envelope()
                    : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: _page(c)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 4),
        child: Row(children: [
          // a saved note has its own sound
          RoundBack(sound: _unchanged(_current) ? UiSound.back : null, onTap: () => _save()),
          const SizedBox(width: 10),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(n.id == null ? '寫一篇手札' : '手札', style: Wood.pageTitle),
            ),
          ),
          if (!_covered) ...[
            IconButton(
              key: const Key('note-pin'),
              tooltip: n.isPinned ? '取消置頂' : '置頂',
              icon: Icon(n.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                  color: n.isPinned ? Wood.rose : Lumi.inkSoft),
              onPressed: () => _change(() => n = n.copyWith(isPinned: !n.isPinned)),
            ),
            IconButton(
              key: const Key('note-bookmark'),
              tooltip: m.bookmark ? '取下星光書籤' : '夾上星光書籤',
              icon: Icon(m.bookmark ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: m.bookmark ? Wood.brass : Lumi.inkSoft),
              onPressed: () => _change(() => m = m.copyWith(bookmark: !m.bookmark)),
            ),
            PopupMenuButton<String>(
              key: const Key('note-menu'),
              tooltip: '更多',
              onSelected: _menu,
              itemBuilder: (_) => [
                if (n.id != null) PopupMenuItem(value: 'archive', child: Text(n.isArchived ? '取消封存' : '封存')),
                const PopupMenuItem(value: 'trash', child: Text('丟進暫存區')),
              ],
            ),
          ],
        ]),
      );

  /// A note in its envelope shows nothing until it is opened.
  Widget _envelope() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: SoftCard(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.mail_lock_rounded, size: 56, color: Wood.walnut),
              const SizedBox(height: 10),
              const Text('已收進信封', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Lumi.ink)),
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('note-open-envelope'),
                onPressed: () => setState(() => _covered = false),
                child: const Text('拆開看看'),
              ),
            ]),
          ),
        ),
      );

  List<Widget> _page(Color c) {
    final tags = m.tagsFor(n);
    final custom = book.customTags;
    final extra = tags.where((t) => !kBuiltinTags.contains(t) && !custom.contains(t));
    final todos = todoLines(_content.text);
    final linked = n.linkedReminderId == null ? null : store.reminderById(n.linkedReminderId!);
    return [
      if (_restored)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SoftCard(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Text('上次寫到一半的內容放回來了。', style: TextStyle(color: Lumi.ink)),
              TextButton(key: const Key('draft-drop'), onPressed: _dropDraft, child: const Text('不要這份草稿')),
            ]),
          ),
        ),
      if (n.id == null && _content.text.trim().isEmpty) ...[
        const Text('快速寫入', style: TextStyle(fontWeight: FontWeight.w800, color: Lumi.inkSoft)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final t in noteTemplates)
            SoftChoice(key: Key('template-${t.id}'), label: t.label, selected: false, onTap: () => _useTemplate(t)),
        ]),
        const SizedBox(height: 10),
      ],
      NotePaper(
        paper: m.paper,
        tint: c,
        child: Material(
          type: MaterialType.transparency,
          child: Column(children: [
            TextField(
              key: const Key('note-title'),
              controller: _title,
              maxLength: 40,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(hintText: '標題（可以留白）', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, counterText: ''),
            ),
            TextField(
              key: const Key('note-content'),
              controller: _content,
              minLines: 6,
              maxLines: 16,
              style: const TextStyle(fontSize: 15.5, height: 1.5),
              decoration: const InputDecoration(hintText: '想記下什麼呢？', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
            ),
          ]),
        ),
      ),
      if (todos.isNotEmpty)
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Material(
            type: MaterialType.transparency,
            child: Column(children: [
              for (final t in todos)
                CheckboxListTile(
                  key: Key('todo-${t.line}'),
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: t.done,
                  title: Text(t.text.isEmpty ? '（寫在上面那張紙）' : t.text,
                      style: TextStyle(
                          fontSize: 14.5,
                          color: t.done || t.text.isEmpty ? Lumi.inkSoft : Lumi.ink,
                          decoration: t.done ? TextDecoration.lineThrough : null)),
                  onChanged: (_) => _content.text = toggleTodo(_content.text, t.line),
                ),
            ]),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('note-add-todo'),
          onPressed: () {
            final text = addTodo(_content.text);
            _content.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
          },
          icon: const Icon(Icons.check_box_outlined),
          label: const Text('加一個待辦方框'),
        ),
      ),
      if (linked != null)
        NoteCard(
          tint: Wood.paperDeep,
          onTap: () => Navigator.of(context).push(fadeRoute(ReminderEditor(reminder: linked))),
          child: Row(children: [
            const Icon(Icons.mail_rounded, color: Lumi.deepLavender),
            const SizedBox(width: 8),
            Expanded(
              child: Text('已連結：${linked.title}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            TextButton(
              onPressed: () async {
                await store.notes.link(n.id!, null);
                final fresh = await store.notes.byId(n.id!);
                if (fresh != null && mounted) setState(() => n = n.copyWith(clearLink: true));
              },
              child: const Text('解除'),
            ),
          ]),
        )
      else
        FilledButton.icon(
          key: const Key('note-to-reminder'),
          style: FilledButton.styleFrom(
            backgroundColor: Lumi.deepLavender,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: const StudyBorder(cut: 8, side: BorderSide(color: Wood.line)),
          ),
          onPressed: _toReminder,
          icon: const Icon(Icons.alarm_add_rounded),
          label: const Text('一鍵轉成提醒', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      const SectionTitle('標籤'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final t in [...kBuiltinTags, ...custom, ...extra])
          GestureDetector(
            onLongPress: custom.contains(t) ? () => _dropTag(t) : null,
            child: SoftChoice(
              key: Key('tag-$t'),
              label: t,
              selected: tags.contains(t),
              color: NoteTag.colorOf(t),
              onTap: () => _setTags(tags.contains(t) ? tags.where((x) => x != t).toList() : [...tags, t]),
            ),
          ),
        SoftChoice(key: const Key('tag-new'), label: '＋ 自訂', selected: false, onTap: _newTag),
      ]),
      if (custom.isNotEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('長按自訂的標籤可以拿掉。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        ),
      const SectionTitle('信紙'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        SoftChoice(key: const Key('paper-plain'), label: '原色信紙', selected: m.paper == null, onTap: () => _change(() => m = m.copyWith(paper: () => null))),
        for (final e in notePapers.entries)
          SoftChoice(
            key: Key('paper-${e.key}'),
            label: e.value.name,
            selected: m.paper == e.key,
            color: Color(e.value.color),
            onTap: () => _change(() => m = m.copyWith(paper: () => e.key)),
          ),
      ]),
      if (m.paper == null) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 8, children: [
          for (final e in noteColors.entries)
            GestureDetector(
              onTap: () => _change(() => n = n.copyWith(colorTag: e.key)),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Color(e.value),
                  shape: BoxShape.circle,
                  border: Border.all(color: n.colorTag == e.key ? deepen(Color(e.value), 0.45) : Colors.white, width: 3),
                ),
              ),
            ),
        ]),
      ],
      const SectionTitle('心情貼紙'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final mood in moods)
          SoftChoice(
            key: Key('note-mood-${mood.id}'),
            leading: CompanionFace(creature: mood.friend, size: 24),
            label: mood.label,
            selected: m.mood == mood.id,
            onTap: () => _change(() => m = m.copyWith(mood: () => m.mood == mood.id ? null : mood.id)),
          ),
      ]),
      const SectionTitle('天氣印章'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final w in weatherStamps.entries)
          SoftChoice(
            key: Key('weather-${w.key}'),
            leading: Icon(weatherIcon(w.key), size: 18, color: Wood.walnut),
            label: w.value,
            selected: m.weather == w.key,
            onTap: () => _change(() => m = m.copyWith(weather: () => m.weather == w.key ? null : w.key)),
          ),
      ]),
      const SectionTitle('陪伴的毛球'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final cr in creatures)
          GestureDetector(
            onTap: () => _change(
                () => n = n.moodCreatureId == cr.id ? n.copyWith(clearMood: true) : n.copyWith(moodCreatureId: cr.id)),
            child: Opacity(
              opacity: n.moodCreatureId == cr.id ? 1 : 0.5,
              child: CompanionFace(creature: cr.id, size: 46),
            ),
          ),
      ]),
      const SizedBox(height: 10),
      SoftCard(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            key: const Key('note-private'),
            value: m.private,
            title: const Text('收進信封', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('列表只顯示「已收進信封」，匯出文字時也先略過。這是遮住畫面，不是加密。', style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
            onChanged: (on) => _change(() => m = m.copyWith(private: on)),
          ),
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        key: const Key('note-keepsake'),
        onPressed: () {
          final cur = _current;
          if (cur.isEmpty) return _say('寫下一點內容，就能做成小卡');
          FocusScope.of(context).unfocus();
          Navigator.of(context).push(fadeRoute(NoteKeepsake(note: cur, mood: moodById(m.mood))));
        },
        icon: const Icon(Icons.filter_vintage_rounded),
        label: const Text('做成暖木收藏小卡'),
      ),
      if (m.replyFriend != null && m.replyLine != null) ...[
        const SizedBox(height: 14),
        Align(alignment: Alignment.centerLeft, child: FriendNote(friend: m.replyFriend!, line: m.replyLine!)),
      ],
    ];
  }
}

/// 夥伴角落小回條: a little slip with one friend's line.
class FriendNote extends StatelessWidget {
  const FriendNote({super.key, required this.friend, required this.line, this.onClose});
  final String friend, line;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('friend-note'),
        constraints: const BoxConstraints(maxWidth: 320),
        padding: EdgeInsets.fromLTRB(10, 8, onClose == null ? 14 : 2, 8),
        decoration: studyPaper(color: Wood.paper, edge: Wood.oak, inner: false),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          CompanionFace(creature: friend, size: 36),
          const SizedBox(width: 8),
          Flexible(child: Text(line, style: const TextStyle(fontSize: 13.5, height: 1.4, color: Lumi.ink))),
          if (onClose != null)
            IconButton(tooltip: '收起小回條', icon: const Icon(Icons.close_rounded, size: 18), onPressed: onClose),
        ]),
      );
}

class _TagDialog extends StatefulWidget {
  const _TagDialog();

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('自訂標籤'),
        content: TextField(
          key: const Key('tag-name'),
          controller: _text,
          autofocus: true,
          maxLength: kMaxTagLength,
          decoration: const InputDecoration(hintText: '例如：旅行'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('先不要')),
          FilledButton(key: const Key('tag-add'), onPressed: () => Navigator.pop(context, _text.text), child: const Text('貼上')),
        ],
      );
}
