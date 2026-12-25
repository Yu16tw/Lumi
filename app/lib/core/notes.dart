import 'package:sqflite/sqflite.dart';

/// 星光手札: little notes kept next to the reminders. Every query below is
/// parameterised: user text only ever travels as a bound argument.

/// The seven pastel note colours (LUMI palette).
const noteColors = <String, int>{
  'cream': 0xFFFFF4E8,
  'lavender': 0xFFD9C9F2,
  'pink': 0xFFF4D7E5,
  'blue': 0xFFD8E7F5,
  'vanilla': 0xFFF8E4A8,
  'mint': 0xFFD9EBDD,
  'peach': 0xFFF4CDBB,
};

const noteCategories = <String, String>{
  'idea': '靈感',
  'diary': '日記',
  'todo': '待辦',
  'memo': '備忘',
  'study': '學習',
  'wish': '願望',
};

/// Reminder category used when a note becomes a reminder ("一鍵轉提醒").
const noteToReminderCategory = <String, String>{
  'idea': 'custom',
  'diary': 'custom',
  'todo': 'important',
  'memo': 'custom',
  'study': 'study',
  'wish': 'important',
};

class Note {
  final int? id;
  final String title;
  final String content;
  final String category;
  final String colorTag;
  final String? moodCreatureId;
  final int? linkedReminderId;
  final bool isPinned;
  final bool isArchived;
  final int createdAt;
  final int updatedAt;

  const Note({
    this.id,
    this.title = '',
    this.content = '',
    this.category = 'idea',
    this.colorTag = 'cream',
    this.moodCreatureId,
    this.linkedReminderId,
    this.isPinned = false,
    this.isArchived = false,
    this.createdAt = 0,
    this.updatedAt = 0,
  });

  bool get isEmpty => title.trim().isEmpty && content.trim().isEmpty;

  /// What the list shows when the title is left blank.
  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    final first = content.trim().split('\n').first.trim();
    return first.isEmpty ? '沒有標題的手札' : first;
  }

  Map<String, Object?> toRow() => {
        if (id != null) 'id': id,
        'title': title,
        'content': content,
        'category': noteCategories.containsKey(category) ? category : 'idea',
        'color_tag': noteColors.containsKey(colorTag) ? colorTag : 'cream',
        'mood_creature_id': moodCreatureId,
        'linked_reminder_id': linkedReminderId,
        'is_pinned': isPinned ? 1 : 0,
        'is_archived': isArchived ? 1 : 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory Note.fromRow(Map<String, Object?> r) => Note(
        id: r['id'] as int?,
        title: (r['title'] as String?) ?? '',
        content: (r['content'] as String?) ?? '',
        category: (r['category'] as String?) ?? 'idea',
        colorTag: (r['color_tag'] as String?) ?? 'cream',
        moodCreatureId: r['mood_creature_id'] as String?,
        linkedReminderId: r['linked_reminder_id'] as int?,
        isPinned: (r['is_pinned'] as int? ?? 0) == 1,
        isArchived: (r['is_archived'] as int? ?? 0) == 1,
        createdAt: (r['created_at'] as int?) ?? 0,
        updatedAt: (r['updated_at'] as int?) ?? 0,
      );

  Note copyWith({
    String? title,
    String? content,
    String? category,
    String? colorTag,
    String? moodCreatureId,
    bool clearMood = false,
    int? linkedReminderId,
    bool clearLink = false,
    bool? isPinned,
    bool? isArchived,
    int? updatedAt,
  }) =>
      Note(
        id: id,
        title: title ?? this.title,
        content: content ?? this.content,
        category: category ?? this.category,
        colorTag: colorTag ?? this.colorTag,
        moodCreatureId: clearMood ? null : (moodCreatureId ?? this.moodCreatureId),
        linkedReminderId: clearLink ? null : (linkedReminderId ?? this.linkedReminderId),
        isPinned: isPinned ?? this.isPinned,
        isArchived: isArchived ?? this.isArchived,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

/// The headings of the notes list, in the order they appear.
enum NoteSection {
  pinned('置頂'),
  today('今天'),
  week('本週'),
  earlier('更早');

  const NoteSection(this.label);
  final String label;
}

/// Where a note belongs by the day it was last edited. A week starts on Monday
/// and 本週 leaves today out. A time ahead of [now] (a changed clock) is today.
NoteSection noteSection(Note n, DateTime now) {
  if (n.isPinned) return NoteSection.pinned;
  final edited = DateTime.fromMillisecondsSinceEpoch(n.updatedAt);
  // by calendar fields, so that a 23 hour day does not move the line
  if (!edited.isBefore(DateTime(now.year, now.month, now.day))) return NoteSection.today;
  final monday = DateTime(now.year, now.month, now.day - (now.weekday - DateTime.monday));
  return edited.isBefore(monday) ? NoteSection.earlier : NoteSection.week;
}

/// Escapes LIKE wildcards so a search for "50%" finds "50%", not everything.
String escapeLike(String s) => s.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

class NotesRepo {
  NotesRepo(this.db, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final DatabaseExecutor db;
  final DateTime Function() clock;

  /// Inserts a new note or updates an existing one; returns its id.
  Future<int> save(Note n) async {
    final now = clock().millisecondsSinceEpoch;
    if (n.id == null) {
      final row = n.toRow()
        ..['created_at'] = now
        ..['updated_at'] = now;
      return db.insert('notes', row);
    }
    final row = n.toRow()
      ..remove('id')
      ..remove('created_at')
      ..['updated_at'] = now;
    // only moved between shelves (the editor's pin and archive): not an edit
    final old = await db.query('notes', where: 'id = ?', whereArgs: [n.id], limit: 1);
    if (old.isNotEmpty) {
      final changed = [
        for (final e in row.entries)
          if (e.key != 'updated_at' && e.value != old.first[e.key]) e.key
      ];
      if (changed.isNotEmpty && changed.every(const {'is_pinned', 'is_archived'}.contains)) {
        row['updated_at'] = old.first['updated_at'];
      }
    }
    await db.update('notes', row, where: 'id = ?', whereArgs: [n.id]);
    return n.id!;
  }

  Future<Note?> byId(int id) async {
    final r = await db.query('notes', where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : Note.fromRow(r.first);
  }

  /// Full-text search over title and content. Every whitespace separated term
  /// must appear (substring match, so it works for Chinese without a word
  /// segmenter). Pinned notes first, then most recently edited.
  Future<List<Note>> list({
    String query = '',
    String? category,
    String? creature,
    bool archived = false,
    int? linkedReminderId,
  }) async {
    final where = <String>['is_archived = ?'];
    final args = <Object?>[archived ? 1 : 0];
    for (final term in query.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty)) {
      where.add(r"(title LIKE ? ESCAPE '\' OR content LIKE ? ESCAPE '\')");
      final like = '%${escapeLike(term)}%';
      args
        ..add(like)
        ..add(like);
    }
    if (category != null) {
      where.add('category = ?');
      args.add(category);
    }
    if (creature != null) {
      where.add('mood_creature_id = ?');
      args.add(creature);
    }
    if (linkedReminderId != null) {
      where.add('linked_reminder_id = ?');
      args.add(linkedReminderId);
    }
    final rows = await db.query('notes',
        where: where.join(' AND '), whereArgs: args, orderBy: 'is_pinned DESC, updated_at DESC, id DESC');
    return rows.map(Note.fromRow).toList();
  }

  Future<int> count({bool archived = false}) async =>
      Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM notes WHERE is_archived = ?', [archived ? 1 : 0])) ??
      0;

  // Pinning, shelving and linking are not edits: none of them may move a note
  // to 今天.
  Future<void> setPinned(int id, bool pinned) =>
      db.update('notes', {'is_pinned': pinned ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  Future<void> setArchived(int id, bool archived) => shelve(id, archived: archived, pinned: false);

  /// Two-way link: the note remembers its reminder; the reminder screen finds
  /// its notes through [list] with `linkedReminderId`.
  Future<void> link(int id, int? reminderId) =>
      db.update('notes', {'linked_reminder_id': reminderId}, where: 'id = ?', whereArgs: [id]);

  /// Moves a note between shelves without touching the time it was edited.
  Future<void> shelve(int id, {required bool archived, required bool pinned}) => db.update(
      'notes', {'is_archived': archived ? 1 : 0, 'is_pinned': pinned ? 1 : 0},
      where: 'id = ?', whereArgs: [id]);

  Future<void> delete(int id) => db.delete('notes', where: 'id = ?', whereArgs: [id]);
}
