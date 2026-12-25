import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/moods.dart';
import '../core/note_book.dart';
import '../core/notes.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../data.dart';
import '../widgets/mood_shelf.dart';
import '../widgets/note_paper.dart';
import '../widgets/notice_ui.dart';
import '../widgets/study.dart';
import '../widgets/swipe_row.dart';
import '../widgets/ui.dart';
import '../core/host.dart';
import 'codex.dart' show RoundBack;
import 'note_editor.dart';

export 'note_editor.dart' show FriendNote, NoteEditor;

Color noteColor(String tag) => Color(noteColors[tag] ?? noteColors['cream']!);

/// 星光手札 — small pastel notes that live next to the reminders.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

enum _Shelf { notes, archive, trash }

typedef _Entry = ({Note note, NoteMeta meta});

class _NotesScreenState extends State<NotesScreen> {
  final _search = TextEditingController();
  String? _tag;
  bool _bookmarked = false;
  _Shelf _shelf = _Shelf.notes;
  List<_Entry> _notes = [];
  bool _loading = true;

  /// What [_notes] was asked for. The page lays itself out by these, not by
  /// the controls, which may be a moment ahead of the answer.
  _Shelf _shown = _Shelf.notes;
  bool _sectioned = true;
  Timer? _typing;
  final _swipes = SwipeGroup();
  NoteReply? _reply;
  int _asked = 0;

  AppStore get store => Services.store;
  late final NoteBook book = noteBook(store);

  @override
  void initState() {
    super.initState();
    store.addListener(_reload);
    book.purge().then((_) => _reload());
  }

  @override
  void dispose() {
    store.removeListener(_reload);
    _typing?.cancel();
    _swipes.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final asked = ++_asked;
    final shelf = _shelf, query = _search.text;
    final sectioned = shelf == _Shelf.notes && query.trim().isEmpty && _tag == null && !_bookmarked;
    final found = shelf == _Shelf.trash
        ? await book.trashed()
        : await book.list(query: query, tag: _tag, bookmarked: _bookmarked, archived: shelf == _Shelf.archive);
    // only the newest question may answer
    if (mounted && asked == _asked) {
      setState(() {
        _notes = found;
        _shown = shelf;
        _sectioned = sectioned;
        _loading = false;
      });
    }
  }

  /// Waits for a pause, so that a long shelf is not read once per letter.
  void _typed(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 200), _reload);
  }

  void _filter(void Function() change) {
    _swipes.closeAll();
    setState(change);
    _reload();
  }

  Future<void> _open([Note? n]) async {
    _swipes.closeAll();
    setState(() => _reply = null);
    final reply = await Navigator.of(context).push<Object?>(fadeRoute(NoteEditor(note: n)));
    if (!mounted) return;
    if (reply is NoteReply) setState(() => _reply = reply);
    _reload();
  }

  Future<void> _actions(_Entry e) async {
    final n = e.note, m = e.meta;
    final what = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (key, icon, label) in [
              if (!n.isArchived) ('pin', Icons.push_pin_rounded, n.isPinned ? '取消置頂' : '置頂'),
              ('bookmark', Icons.star_rounded, m.bookmark ? '取下星光書籤' : '夾上星光書籤'),
              ('archive', Icons.inventory_2_rounded, n.isArchived ? '取消封存' : '封存'),
              ('trash', Icons.delete_outline_rounded, '丟進暫存區'),
            ])
              ListTile(key: Key('act-$key'), leading: Icon(icon), title: Text(label), onTap: () => Navigator.pop(ctx, key)),
          ]),
        ),
      ),
    );
    if (what == null || !mounted) return;
    switch (what) {
      case 'pin':
        return _pin(e);
      case 'bookmark':
        await book.setMeta(n.id!, m.copyWith(bookmark: !m.bookmark));
        await _redraft(n.id!, (d) => d.meta.copyWith(bookmark: !m.bookmark));
      case 'archive':
        await store.notes.setArchived(n.id!, !n.isArchived);
      case 'trash':
        return _trash(e);
    }
    _reload();
  }

  Future<void> _pin(_Entry e) async {
    await store.notes.setPinned(e.note.id!, !e.note.isPinned);
    await _redraft(e.note.id!, (d) => d.meta, pinned: !e.note.isPinned);
    _reload();
  }

  Future<void> _envelope(_Entry e) async {
    final sealed = !e.meta.private;
    await book.setMeta(e.note.id!, e.meta.copyWith(private: sealed));
    await _redraft(e.note.id!, (d) => d.meta.copyWith(private: sealed));
    _reload();
  }

  Future<void> _trash(_Entry e) async {
    await trashWithUndo(ScaffoldMessenger.of(context), store, e.note.id!);
    _reload();
  }

  /// A half-written page carries its own pin and extras. They have to follow
  /// what was chosen here, or saving it later would open the envelope again.
  Future<void> _redraft(int id, NoteMeta Function(NoteDraft) meta, {bool? pinned}) async {
    final d = book.draft(id);
    if (d == null) return;
    await book.saveDraft(
        id,
        NoteDraft(
          title: d.title,
          content: d.content,
          category: d.category,
          colorTag: d.colorTag,
          creature: d.creature,
          pinned: pinned ?? d.pinned,
          meta: meta(d),
        ));
  }

  Future<void> _erase(_Entry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('現在就清掉這一篇？'),
        content: const Text('清掉之後就拿不回來了。不清也沒關係，時間到了會自己收走。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('先不要')),
          FilledButton(key: const Key('erase-ok'), onPressed: () => Navigator.pop(ctx, true), child: const Text('清掉')),
        ],
      ),
    );
    if (ok != true) return;
    await book.erase(e.note.id!);
    _reload();
  }

  Future<void> _export() async {
    final counts = await book.exportCounts();
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (_) => NoteExportDialog(book: book, counts: counts));
  }

  List<String> get _tags => [...kBuiltinTags, ...book.customTags, '學習', '願望'];

  @override
  Widget build(BuildContext context) {
    final draft = _shelf == _Shelf.notes ? book.draft(null) : null;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-note',
        backgroundColor: Wood.rose,
        foregroundColor: Colors.white,
        onPressed: () => _open(),
        icon: const Icon(Icons.edit_rounded),
        label: const Text('寫手札', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SkyBackdrop(
        tint: Lumi.vanilla,
        child: SafeArea(
          child: Stack(children: [
            Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                child: Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('星光手札', style: Wood.pageTitle),
                      Text('把靈感和心情收進小小的星光信紙', style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
                    ]),
                  ),
                  PopupMenuButton<String>(
                    key: const Key('notes-menu'),
                    tooltip: '更多',
                    onSelected: (v) => v == 'export' ? _export() : _filter(() => _shelf = _Shelf.values.byName(v)),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'notes', child: Text('手札')),
                      PopupMenuItem(value: 'archive', child: Text('封存區')),
                      PopupMenuItem(value: 'trash', child: Text('暫存回收區')),
                      PopupMenuItem(value: 'export', child: Text('匯出成文字')),
                    ],
                  ),
                ]),
              ),
              if (_shelf != _Shelf.trash) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: TextField(
                    key: const Key('notes-search'),
                    controller: _search,
                    onChanged: _typed,
                    decoration: InputDecoration(
                      hintText: '搜尋標題、內容或標籤',
                      prefixIcon: const Icon(Icons.search_rounded),
                      fillColor: Wood.paper.withValues(alpha: 0.9),
                      isDense: true,
                    ),
                  ),
                ),
                SizedBox(
                  height: math.max(46, textRoom(context, 14) + 28),
                  child: ListView(
                    key: const Key('notes-filters'),
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    children: [
                      SoftChoice(
                        label: '全部',
                        selected: _tag == null && !_bookmarked,
                        onTap: () => _filter(() {
                          _tag = null;
                          _bookmarked = false;
                        }),
                      ),
                      const SizedBox(width: 6),
                      SoftChoice(
                        key: const Key('filter-bookmark'),
                        label: '星光書籤',
                        leading: const Icon(Icons.star_rounded, size: 18, color: Wood.brass),
                        selected: _bookmarked,
                        onTap: () => _filter(() => _bookmarked = !_bookmarked),
                      ),
                      for (final t in _tags)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: SoftChoice(
                            key: Key('filter-$t'),
                            label: t,
                            color: NoteTag.colorOf(t),
                            selected: _tag == t,
                            onTap: () => _filter(() => _tag = _tag == t ? null : t),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (_shelf != _Shelf.notes)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                  child: Text(
                      _shelf == _Shelf.archive ? '封存的手札會好好收著，隨時可以拿回來。' : '丟進來的手札會留 7 天，想拿回去隨時可以。',
                      style: const TextStyle(color: Lumi.inkSoft, fontSize: 13)),
                ),
              Expanded(child: _loading ? const SizedBox() : _list(draft)),
            ]),
            if (_reply != null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 82,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FriendNote(friend: _reply!.friend, line: _reply!.line, onClose: () => setState(() => _reply = null)),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _list(NoteDraft? draft) {
    final now = book.repo.clock();
    // the list comes pinned first, then newest first: each section is one run
    final rows = <Object>[];
    NoteSection? last;
    for (final e in _notes) {
      if (_sectioned) {
        final section = noteSection(e.note, now);
        if (section != last) rows.add(last = section);
      }
      rows.add(e);
    }
    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        sliver: SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_shown == _Shelf.notes && _search.text.isEmpty) const MoodShelf(),
            if (draft != null)
              NoteCard(
                key: const Key('draft-card'),
                tint: Wood.paperDeep,
                onTap: () => _open(),
                child: const Row(children: [
                  Icon(Icons.edit_note_rounded, color: Wood.walnut),
                  SizedBox(width: 8),
                  Expanded(child: Text('有一張寫到一半的信紙，點一下接著寫。', style: TextStyle(color: Lumi.ink))),
                ]),
              ),
            if (rows.isEmpty) _empty(),
          ]),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 150),
        sliver: SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (_, i) => switch (rows[i]) {
            final NoteSection s => Padding(
                key: Key('section-${s.name}'),
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                child: Semantics(
                  header: true,
                  child: Text(s.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Lumi.inkSoft)),
                ),
              ),
            final _Entry e => _shown == _Shelf.trash ? _trashTile(e) : _row(e),
            _ => const SizedBox.shrink(),
          },
        ),
      ),
    ]);
  }

  /// A note that can be pushed to the left. No full swipe: nothing is thrown
  /// away by accident.
  Widget _row(_Entry e) => Padding(
        key: ValueKey(e.note.id),
        padding: const EdgeInsets.only(bottom: Wood.gap),
        child: SwipeRow(
          group: _swipes,
          leftSwipe: SwipeSide(buttons: [
            if (!e.note.isArchived)
              SwipeAction(
                  label: e.note.isPinned ? '取消置頂' : '置頂',
                  icon: Icons.push_pin_rounded,
                  color: const Color(0xFFF8E4A8),
                  onPressed: () => _pin(e)),
            SwipeAction(
                label: e.meta.private ? '取出信封' : '收進信封',
                icon: e.meta.private ? Icons.drafts_rounded : Icons.mail_lock_rounded,
                color: const Color(0xFFD9C9F2),
                onPressed: () => _envelope(e)),
            SwipeAction(label: '移至暫存', icon: Icons.delete_outline_rounded, color: const Color(0xFFF4CDBB), onPressed: () => _trash(e)),
          ]),
          // the card's own space below stays outside the swipe
          child: _TrimBottom(
            height: Wood.gap,
            child: NoteTile(note: e.note, meta: e.meta, onTap: () => _open(e.note), onMore: () => _actions(e)),
          ),
        ),
      );

  Widget _trashTile(_Entry e) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(e.meta.private ? '已收進信封' : e.note.displayTitle,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
            Text('還會留 ${book.daysLeft(e.meta)} 天', style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
            Wrap(alignment: WrapAlignment.end, children: [
              TextButton(
                key: Key('erase-${e.note.id}'),
                onPressed: () => _erase(e),
                child: const Text('現在清掉'),
              ),
              TextButton(
                key: Key('restore-${e.note.id}'),
                onPressed: () async {
                  await book.restore(e.note.id!);
                  _reload();
                },
                child: const Text('放回去'),
              ),
            ]),
          ]),
        ),
      );

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CompanionFace(creature: 'lumia', size: 84),
            const SizedBox(height: 12),
            Text(
              switch (_shelf) {
                _Shelf.trash => '暫存區是空的。丟進來的手札會在這裡等你。',
                _ when _search.text.isNotEmpty => '找不到「${_search.text}」的手札，換個關鍵字試試？',
                _Shelf.archive => '封存區是空的',
                _ when _tag != null || _bookmarked => '這一格之後會收著同一類的手札。',
                _ => '露米婭幫你準備好信紙了，想到什麼就寫下來吧！',
              },
              textAlign: TextAlign.center,
              style: const TextStyle(color: Lumi.inkSoft, height: 1.5),
            ),
          ]),
        ),
      );
}

/// Lays the child out in full but takes [height] less room at the bottom.
class _TrimBottom extends SingleChildRenderObjectWidget {
  const _TrimBottom({required this.height, required super.child});
  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTrimBottom(height);

  @override
  void updateRenderObject(BuildContext context, _RenderTrimBottom box) => box.trim = height;
}

class _RenderTrimBottom extends RenderProxyBox {
  _RenderTrimBottom(this._trim);

  double _trim;
  set trim(double v) {
    if (v == _trim) return;
    _trim = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(Size(child!.size.width, math.max(0, child!.size.height - _trim)));
  }
}

class NoteTile extends StatelessWidget {
  final Note note;
  final NoteMeta meta;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  const NoteTile({super.key, required this.note, required this.onTap, this.meta = const NoteMeta(), this.onMore});

  @override
  Widget build(BuildContext context) {
    final store = Services.store;
    final sealed = meta.private;
    final linked = note.linkedReminderId == null ? null : store.reminderById(note.linkedReminderId!);
    final c = noteTint(note, meta);
    final mood = moodById(meta.mood);
    final body = note.content.trim();
    return NoteCard(
      tint: c,
      onTap: onTap,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 8,
          height: 52,
          margin: const EdgeInsets.only(right: 10, top: 2),
          decoration: BoxDecoration(color: deepen(c, 0.12), borderRadius: BorderRadius.circular(6)),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (final (on, icon, color) in [
                (note.isPinned, Icons.push_pin_rounded, Wood.rose),
                (meta.bookmark, Icons.star_rounded, Wood.brass),
                (sealed, Icons.mail_lock_rounded, Wood.walnut),
              ])
                if (on) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(icon, size: 16, color: color)),
              Expanded(
                child: Text(sealed ? '已收進信封' : note.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Lumi.ink)),
              ),
            ]),
            if (!sealed && body.isNotEmpty && (note.title.trim().isNotEmpty || body.contains('\n')))
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Lumi.inkSoft, fontSize: 13.5, height: 1.35)),
              ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final t in meta.tagsFor(note)) NoteTag(t),
              if (mood != null && !sealed) NoteTag(mood.label, color: Colors.white, icon: Icons.favorite_rounded),
              if (meta.weather != null && !sealed)
                NoteTag(weatherStamps[meta.weather]!, color: Colors.white, icon: weatherIcon(meta.weather!)),
              if (linked != null && !sealed) NoteTag('提醒：${linked.title}', color: Wood.paperDeep, icon: Icons.mail_rounded),
              NoteTag(_when(note.updatedAt), color: Colors.white, icon: Icons.schedule_rounded),
            ]),
          ]),
        ),
        Column(children: [
          if (onMore != null)
            IconButton(
              key: Key('note-more-${note.id}'),
              tooltip: '整理這一篇',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.more_vert_rounded, color: Lumi.inkSoft),
              onPressed: onMore,
            ),
          if (note.moodCreatureId != null && !sealed) CompanionFace(creature: note.moodCreatureId!, size: 40),
        ]),
      ]),
    );
  }

  static String _when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.month}/${d.day} ${hm(d.hour * 60 + d.minute)}';
  }
}

/// Every note as Markdown or plain text. Sealed notes stay out unless asked.
class NoteExportDialog extends StatefulWidget {
  const NoteExportDialog({super.key, required this.book, required this.counts});
  final NoteBook book;
  final ({int open, int private}) counts;

  @override
  State<NoteExportDialog> createState() => _NoteExportDialogState();
}

class _NoteExportDialogState extends State<NoteExportDialog> {
  bool _markdown = true, _private = false;
  String? _said;

  Future<String> _text() => widget.book.export(markdown: _markdown, includePrivate: _private);

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: await _text()));
    if (mounted) setState(() => _said = '複製好了，貼到想放的地方就可以。');
  }

  Future<void> _file() async {
    final d = widget.book.repo.clock();
    var ok = false;
    try {
      ok = await hostSaveText('LUMI-notes-${d.year}${two(d.month)}${two(d.day)}.${_markdown ? 'md' : 'txt'}', await _text(),
          mime: _markdown ? 'text/markdown' : 'text/plain');
    } catch (_) {
      if (mounted) setState(() => _said = '這裡存不了檔案，可以改用「複製」。');
      return;
    }
    if (ok && mounted) setState(() => _said = '檔案存好了。');
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.counts.open + (_private ? widget.counts.private : 0);
    return AlertDialog(
      title: const Text('匯出成文字'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.counts.private > 0) ...[
            Text('有 ${widget.counts.private} 篇收進信封的手札，預設不會匯出。', key: const Key('export-private-hint')),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                key: const Key('export-private'),
                contentPadding: EdgeInsets.zero,
                title: const Text('也帶上它們', style: TextStyle(fontSize: 14)),
                value: _private,
                onChanged: (v) => setState(() => _private = v),
              ),
            ),
          ],
          Wrap(spacing: 8, runSpacing: 8, children: [
            SoftChoice(label: 'Markdown', selected: _markdown, onTap: () => setState(() => _markdown = true)),
            SoftChoice(label: '純文字', selected: !_markdown, onTap: () => setState(() => _markdown = false)),
          ]),
          const SizedBox(height: 10),
          Text('這次帶走 $n 篇。'),
          if (_said != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_said!)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('關閉')),
        OutlinedButton(key: const Key('export-copy'), onPressed: _copy, child: const Text('複製')),
        FilledButton(key: const Key('export-file'), onPressed: _file, child: const Text('存成檔案')),
      ],
    );
  }
}

/// Shown at the top of the reminder editor: the notes linked to it.
class LinkedNotes extends StatelessWidget {
  final int reminderId;
  const LinkedNotes({super.key, required this.reminderId});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Note>>(
      future: Services.store.notes.list(linkedReminderId: reminderId),
      builder: (context, snap) {
        final notes = snap.data ?? const <Note>[];
        if (notes.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final n in notes)
              ActionChip(
                avatar: const Icon(Icons.sticky_note_2_rounded, size: 16, color: Lumi.deepLavender),
                backgroundColor: noteTint(n, noteBook(Services.store).meta(n.id!)),
                label: Text(noteBook(Services.store).meta(n.id!).private ? '手札：已收進信封' : '手札：${n.displayTitle}', maxLines: 1, overflow: TextOverflow.ellipsis),
                onPressed: () => Navigator.of(context).push(fadeRoute(NoteEditor(note: n))),
              ),
          ]),
        );
      },
    );
  }
}
