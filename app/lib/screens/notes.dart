import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/models.dart';
import '../core/notes.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../data.dart';
import '../widgets/mood_shelf.dart';
import '../widgets/notice_ui.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'editor.dart';
import 'note_keepsake.dart';
import '../widgets/study.dart';

Color noteColor(String tag) => Color(noteColors[tag] ?? noteColors['cream']!);

/// 星光手札 — small pastel notes that live next to the reminders.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _search = TextEditingController();
  String? _category;
  bool _archived = false;
  List<Note> _notes = [];
  bool _loading = true;

  AppStore get store => Services.store;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final n = await store.notes.list(query: _search.text, category: _category, archived: _archived);
    if (mounted) {
      setState(() {
        _notes = n;
        _loading = false;
      });
    }
  }

  Future<void> _open([Note? n]) async {
    await Navigator.of(context).push(fadeRoute(NoteEditor(note: n)));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-note',
        backgroundColor: const Color(0xFFB0705F),
        foregroundColor: Colors.white,
        onPressed: () => _open(),
        icon: const Icon(Icons.edit_rounded),
        label: const Text('寫手札', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SkyBackdrop(
        tint: Lumi.vanilla,
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Row(children: [
                RoundBack(onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('星光手札', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Lumi.ink)),
                    Text('把靈感和心情收進小小的星光信紙', style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
                  ]),
                ),
                IconButton(
                  tooltip: _archived ? '回到手札' : '封存區',
                  icon: Icon(_archived ? Icons.unarchive_rounded : Icons.inventory_2_rounded,
                      color: Lumi.deepLavender),
                  onPressed: () {
                    setState(() => _archived = !_archived);
                    _reload();
                  },
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: TextField(
                key: const Key('notes-search'),
                controller: _search,
                onChanged: (_) => _reload(),
                decoration: InputDecoration(
                  hintText: '搜尋標題或內容',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: Wood.paper.withValues(alpha: 0.9),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                ),
              ),
            ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                children: [
                  SoftChoice(
                    label: '全部',
                    selected: _category == null,
                    onTap: () {
                      setState(() => _category = null);
                      _reload();
                    },
                  ),
                  for (final e in noteCategories.entries)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: SoftChoice(
                        label: e.value,
                        selected: _category == e.key,
                        onTap: () {
                          setState(() => _category = e.key);
                          _reload();
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_archived)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 2, 20, 0),
                child: Text('封存的手札會好好收著，隨時可以拿回來。', style: TextStyle(color: Lumi.inkSoft, fontSize: 13)),
              ),
            Expanded(
              child: _loading
                  ? const SizedBox()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      children: [
                        if (!_archived && _search.text.isEmpty) const MoodShelf(),
                        if (_notes.isEmpty) _empty() else for (final n in _notes) NoteTile(note: n, onTap: () => _open(n)),
                      ],
                    ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CompanionFace(creature: 'lumia', size: 84),
            const SizedBox(height: 12),
            Text(
              _search.text.isNotEmpty
                  ? '找不到「${_search.text}」的手札，換個關鍵字試試？'
                  : _archived
                      ? '封存區是空的'
                      : '還沒有手札。露米婭幫你準備好信紙了，想到什麼就寫下來吧！',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Lumi.inkSoft, height: 1.5),
            ),
          ]),
        ),
      );
}

class NoteTile extends StatelessWidget {
  final Note note;
  final VoidCallback onTap;
  const NoteTile({super.key, required this.note, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final store = Services.store;
    final linked = note.linkedReminderId == null ? null : store.reminderById(note.linkedReminderId!);
    final c = noteColor(note.colorTag);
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
              if (note.isPinned)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(Icons.push_pin_rounded, size: 16, color: Color(0xFFB0705F)),
                ),
              Expanded(
                child: Text(note.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Lumi.ink)),
              ),
            ]),
            if (note.content.trim().isNotEmpty && note.title.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(note.content.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Lumi.inkSoft, fontSize: 13.5, height: 1.35)),
              ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              _tag(noteCategories[note.category] ?? '靈感', deepen(c, 0.08)),
              if (linked != null) _tag('提醒：${linked.title}', const Color(0xFFF1E3C6), icon: Icons.mail_rounded),
              _tag(_when(note.updatedAt), Colors.white, icon: Icons.schedule_rounded),
            ]),
          ]),
        ),
        if (note.moodCreatureId != null)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: CompanionFace(creature: note.moodCreatureId!, size: 40),
          ),
      ]),
    );
  }

  static String _when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.month}/${d.day} ${hm(d.hour * 60 + d.minute)}';
  }

  static Widget _tag(String text, Color bg, {IconData? icon}) => Container(
        constraints: const BoxConstraints(maxWidth: 200),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: Lumi.inkSoft), const SizedBox(width: 3)],
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

class NoteEditor extends StatefulWidget {
  final Note? note;
  const NoteEditor({super.key, this.note});

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late Note n = widget.note ?? const Note(moodCreatureId: 'lumia');
  late final _title = TextEditingController(text: n.title);
  late final _content = TextEditingController(text: n.content);
  AppStore get store => Services.store;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Note get _current => n.copyWith(title: _title.text.trim(), content: _content.text);

  Future<int?> _save({bool pop = true}) async {
    final cur = _current;
    if (cur.isEmpty) {
      if (pop && mounted) Navigator.of(context).pop();
      return null;
    }
    final id = await store.notes.save(cur);
    n = (await store.notes.byId(id))!;
    cue(Cue.craftDone);
    if (pop && mounted) Navigator.of(context).pop();
    return id;
  }

  /// 一鍵轉提醒: opens the reminder editor pre-filled from this note; once the
  /// reminder is saved the note and the reminder point at each other.
  Future<void> _toReminder() async {
    final cur = _current;
    if (cur.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('先寫一點內容，再變成提醒吧')));
      return;
    }
    final noteId = await _save(pop: false);
    if (noteId == null || !mounted) return;
    final draft = store.draft(categoryKey: noteToReminderCategory[cur.category] ?? 'custom').copyWith(
      title: cur.displayTitle.length > 30 ? cur.displayTitle.substring(0, 30) : cur.displayTitle,
      description: cur.content.trim().length > 120 ? '${cur.content.trim().substring(0, 120)}…' : cur.content.trim(),
      companion: cur.moodCreatureId,
    );
    final id = await Navigator.of(context).push<int>(fadeRoute(ReminderEditor(reminder: draft)));
    if (id == null) return;
    await store.notes.link(noteId, id);
    n = (await store.notes.byId(noteId))!;
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已變成提醒，手札和提醒互相連結囉')));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('刪除這篇手札？'),
        content: const Text('刪除後就找不回來了；如果只是暫時不想看，可以改用封存。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('先不要')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('刪除')),
        ],
      ),
    );
    if (ok == true && n.id != null) {
      await store.notes.delete(n.id!);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = noteColor(n.colorTag);
    final linked = n.linkedReminderId == null ? null : store.reminderById(n.linkedReminderId!);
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
                child: Row(children: [
                  RoundBack(onTap: () => _save()),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(n.id == null ? '寫一篇手札' : '手札',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  ),
                  IconButton(
                    tooltip: n.isPinned ? '取消置頂' : '置頂',
                    icon: Icon(n.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                        color: n.isPinned ? const Color(0xFFB0705F) : Lumi.inkSoft),
                    onPressed: () => setState(() => n = n.copyWith(isPinned: !n.isPinned)),
                  ),
                  if (n.id != null)
                    IconButton(
                      tooltip: n.isArchived ? '取消封存' : '封存',
                      icon: Icon(n.isArchived ? Icons.unarchive_rounded : Icons.archive_outlined, color: Lumi.inkSoft),
                      onPressed: () async {
                        setState(() => n = n.copyWith(isArchived: !n.isArchived, isPinned: false));
                        await _save();
                      },
                    ),
                  if (n.id != null)
                    IconButton(
                      tooltip: '刪除',
                      icon: const Icon(Icons.delete_outline_rounded, color: Lumi.inkSoft),
                      onPressed: _delete,
                    ),
                ]),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    NoteCard(
                      tint: c,
                      child: Column(children: [
                        TextField(
                          key: const Key('note-title'),
                          controller: _title,
                          maxLength: 40,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          decoration: const InputDecoration(hintText: '標題（可以留白）', border: InputBorder.none, counterText: ''),
                        ),
                        TextField(
                          key: const Key('note-content'),
                          controller: _content,
                          minLines: 6,
                          maxLines: 16,
                          style: const TextStyle(fontSize: 15.5, height: 1.5),
                          decoration: const InputDecoration(hintText: '想記下什麼呢？', border: InputBorder.none),
                        ),
                      ]),
                    ),
                    const SectionTitle('分類'),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final e in noteCategories.entries)
                        SoftChoice(
                          label: e.value,
                          selected: n.category == e.key,
                          color: c,
                          onTap: () => setState(() => n = n.copyWith(category: e.key)),
                        ),
                    ]),
                    const SectionTitle('信紙顏色'),
                    Wrap(spacing: 10, runSpacing: 8, children: [
                      for (final e in noteColors.entries)
                        GestureDetector(
                          onTap: () => setState(() => n = n.copyWith(colorTag: e.key)),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Color(e.value),
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: n.colorTag == e.key ? deepen(Color(e.value), 0.45) : Colors.white, width: 3),
                            ),
                          ),
                        ),
                    ]),
                    const SectionTitle('陪伴的毛球'),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final cr in creatures)
                        GestureDetector(
                          onTap: () => setState(() => n = n.moodCreatureId == cr.id
                              ? n.copyWith(clearMood: true)
                              : n.copyWith(moodCreatureId: cr.id)),
                          child: Opacity(
                            opacity: n.moodCreatureId == cr.id ? 1 : 0.5,
                            child: CompanionFace(creature: cr.id, size: 46),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const Key('note-keepsake'),
                      onPressed: () {
                        final cur = _current;
                        if (cur.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('寫下一點內容，就能做成小卡')));
                          return;
                        }
                        FocusScope.of(context).unfocus();
                        Navigator.of(context).push(fadeRoute(NoteKeepsake(note: cur)));
                      },
                      icon: const Icon(Icons.filter_vintage_rounded),
                      label: const Text('做成暖木收藏小卡'),
                    ),
                    const SectionTitle('提醒'),
                    if (linked != null)
                      NoteCard(
                        tint: const Color(0xFFF1E3C6),
                        onTap: () => Navigator.of(context).push(fadeRoute(ReminderEditor(reminder: linked))),
                        child: Row(children: [
                          const Icon(Icons.mail_rounded, color: Lumi.deepLavender),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('已連結：${linked.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          TextButton(
                            onPressed: () async {
                              await store.notes.link(n.id!, null);
                              final fresh = await store.notes.byId(n.id!);
                              if (fresh != null) setState(() => n = fresh);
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
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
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
                backgroundColor: noteColor(n.colorTag),
                label: Text('手札：${n.displayTitle}', maxLines: 1, overflow: TextOverflow.ellipsis),
                onPressed: () => Navigator.of(context).push(fadeRoute(NoteEditor(note: n))),
              ),
          ]),
        );
      },
    );
  }
}
