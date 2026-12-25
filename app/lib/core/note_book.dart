// 星光手札's extras: tags, paper, stamps, bookmark, envelope, trash and drafts.
// The `notes` table stays exactly as it was; everything new lives here, in
// SharedPreferences, keyed by the note's id. The three keys travel with backups
// (see `Prefs`), never with a sightseeing code.

import 'dart:convert';
import 'dart:math' as math;

import 'notes.dart';
import 'prefs.dart';

const kBuiltinTags = ['日常', '靈感', '備忘', '待辦', '心情'];

/// The word an older note's category stands for, until the player picks tags.
const _categoryTag = {'idea': '靈感', 'diary': '日常', 'todo': '待辦', 'memo': '備忘', 'study': '學習', 'wish': '願望'};
const _tagCategory = {'靈感': 'idea', '日常': 'diary', '待辦': 'todo', '備忘': 'memo', '心情': 'diary', '學習': 'study', '願望': 'wish'};

const kMaxTagLength = 8;

/// Paper skins. A note without one keeps its own colour, as before.
const notePapers = <String, ({String name, int color})>{
  'wood': (name: '暖木羊皮紙', color: 0xFFF1E3C6),
  'dawn': (name: '晨曦粉紙', color: 0xFFF4D7E5),
  'night': (name: '星夜薰衣草', color: 0xFFD9C9F2),
  'snow': (name: '雪絨奶油白', color: 0xFFFFF4E8),
};

const weatherStamps = <String, String>{
  'sunny': '晴',
  'cloudy': '雲',
  'rain': '雨',
  'wind': '風',
  'snow': '雪',
  'starry': '星夜',
};

class NoteTemplate {
  final String id, label, title, content, tag;
  const NoteTemplate(this.id, this.label, this.title, this.content, this.tag);
}

const noteTemplates = [
  NoteTemplate('three', '今日三件小事', '今日三件小事', '☐ \n☐ \n☐ ', '待辦'),
  NoteTemplate('bedtime', '睡前小結', '睡前小結', '今天的一個小片刻：\n\n想對自己說的話：\n\n明天醒來想先：', '心情'),
  NoteTemplate('clinic', '看診／用藥備忘', '看診／用藥備忘', '看診日期：\n想問醫師的事：\n☐ \n目前在用的藥：\n醫師的叮嚀：', '備忘'),
  NoteTemplate('spark', '靈感速記', '靈感速記', '剛剛想到：\n\n可以接著試試：', '靈感'),
];

/// One line each, at most 25 characters, in the friend's own voice
/// (docs/writing_style_guide.md).
const friendReplies = <String, List<String>>{
  'lumia': ['嗯，我幫你捧著，不急。', '收好了。想翻的時候再翻。', '寫下來的，就不用一直抱著了。'],
  'puffy': ['嗯……收到了。像一口熱湯。', '喔……寫完了，趴一下吧。', '嗯……這頁聞起來像剛烤的。'],
  'fiona': ['呀，收下啦！燈幫你留著喔。', '嘿嘿，這一頁亮亮的耶。', '寫好啦，喝口水再走喔。'],
  'noah': ['……收著了。餅乾在旁邊，唔。', '唔。字不錯。……隨口說的。', '呵啊……放心，我不偷看。'],
  'milulu': ['咩嗚！收到收到！', '寫好好！貼一顆星星！', '咩！抱抱這一頁！'],
  'yulian': ['噓……這一頁，星星聽到了。', '你聽，紙睡著了。', '收好了。……窗邊很安靜。'],
  'nimo': ['呼……放進枕頭裡了……', '……寫完啦……分你一點夢……', '嗯呼……紙也軟軟的……'],
  'vera': ['好，這一頁收進書裡。下回分曉。', '從前有頁紙，被你寫暖了。', '翻頁之前，先眨個眼。'],
  'doris': ['那、那個，我幫你縫好邊了。', '收、收好了，針腳很密的。', '那個……我覺得寫得很好。'],
  'chichiro': ['嘿，這頁我畫進地圖啦。', '走不走？帶這一頁去散步。', '嘿，撿到一個新發現耶。'],
};

({String friend, String line}) pickReply([math.Random? random]) {
  final r = random ?? math.Random();
  final friend = friendReplies.keys.elementAt(r.nextInt(friendReplies.length));
  final lines = friendReplies[friend]!;
  return (friend: friend, line: lines[r.nextInt(lines.length)]);
}

// ------------------------------------------------------------ checklists

const kBoxOpen = '☐';
const kBoxDone = '☑';

typedef TodoLine = ({int line, bool done, String text});

List<TodoLine> todoLines(String content) {
  final lines = content.split('\n');
  return [
    for (var i = 0; i < lines.length; i++)
      if (lines[i].startsWith(kBoxOpen) || lines[i].startsWith(kBoxDone))
        (line: i, done: lines[i].startsWith(kBoxDone), text: lines[i].substring(1).trim()),
  ];
}

String toggleTodo(String content, int line) {
  final lines = content.split('\n');
  if (line < 0 || line >= lines.length) return content;
  final l = lines[line];
  if (l.startsWith(kBoxOpen)) {
    lines[line] = '$kBoxDone${l.substring(1)}';
  } else if (l.startsWith(kBoxDone)) {
    lines[line] = '$kBoxOpen${l.substring(1)}';
  }
  return lines.join('\n');
}

String addTodo(String content) => content.isEmpty || content.endsWith('\n') ? '$content$kBoxOpen ' : '$content\n$kBoxOpen ';

// ---------------------------------------------------------------- extras

class NoteMeta {
  /// null: never chosen, so the old category speaks for it.
  final List<String>? tags;
  final String? paper, mood, weather;
  final bool bookmark, private;

  /// When it went into the trash (ms), and how it was before that.
  final int? deletedAt;
  final bool wasArchived, wasPinned;
  final String? replyFriend, replyLine;

  const NoteMeta({
    this.tags,
    this.paper,
    this.mood,
    this.weather,
    this.bookmark = false,
    this.private = false,
    this.deletedAt,
    this.wasArchived = false,
    this.wasPinned = false,
    this.replyFriend,
    this.replyLine,
  });

  bool get trashed => deletedAt != null;

  List<String> tagsFor(Note n) => tags ?? [_categoryTag[n.category] ?? '靈感'];

  NoteMeta copyWith({
    List<String>? tags,
    String? Function()? paper,
    String? Function()? mood,
    String? Function()? weather,
    bool? bookmark,
    bool? private,
    int? Function()? deletedAt,
    bool? wasArchived,
    bool? wasPinned,
    String? replyFriend,
    String? replyLine,
  }) =>
      NoteMeta(
        tags: tags ?? this.tags,
        paper: paper == null ? this.paper : paper(),
        mood: mood == null ? this.mood : mood(),
        weather: weather == null ? this.weather : weather(),
        bookmark: bookmark ?? this.bookmark,
        private: private ?? this.private,
        deletedAt: deletedAt == null ? this.deletedAt : deletedAt(),
        wasArchived: wasArchived ?? this.wasArchived,
        wasPinned: wasPinned ?? this.wasPinned,
        replyFriend: replyFriend ?? this.replyFriend,
        replyLine: replyLine ?? this.replyLine,
      );

  Map<String, Object?> toJson() => {
        'tags': ?tags,
        'paper': ?paper,
        'mood': ?mood,
        'weather': ?weather,
        if (bookmark) 'bookmark': true,
        if (private) 'private': true,
        'deletedAt': ?deletedAt,
        if (wasArchived) 'wasArchived': true,
        if (wasPinned) 'wasPinned': true,
        'replyFriend': ?replyFriend,
        'replyLine': ?replyLine,
      };

  /// Anything of the wrong kind is left out: a hand-edited backup must not
  /// stop the list from opening.
  factory NoteMeta.fromJson(Object? j) {
    if (j is! Map) return const NoteMeta();
    String? s(String k) => j[k] is String ? j[k] as String : null;
    final tags = j['tags'];
    return NoteMeta(
      tags: tags is List ? tags.whereType<String>().toList() : null,
      paper: notePapers.containsKey(s('paper')) ? s('paper') : null,
      mood: s('mood'),
      weather: weatherStamps.containsKey(s('weather')) ? s('weather') : null,
      bookmark: j['bookmark'] == true,
      private: j['private'] == true,
      deletedAt: j['deletedAt'] is num ? (j['deletedAt'] as num).toInt() : null,
      wasArchived: j['wasArchived'] == true,
      wasPinned: j['wasPinned'] == true,
      replyFriend: friendReplies.containsKey(s('replyFriend')) ? s('replyFriend') : null,
      replyLine: s('replyLine'),
    );
  }
}

/// What was being written when the app went away.
class NoteDraft {
  final String title, content, category, colorTag;
  final String? creature;
  final bool pinned;
  final NoteMeta meta;
  const NoteDraft({
    required this.title,
    required this.content,
    required this.category,
    required this.colorTag,
    this.creature,
    this.pinned = false,
    this.meta = const NoteMeta(),
  });

  Map<String, Object?> toJson() => {
        'title': title,
        'content': content,
        'category': category,
        'color': colorTag,
        'creature': ?creature,
        if (pinned) 'pinned': true,
        'meta': meta.toJson(),
      };

  static NoteDraft? fromJson(Object? j) {
    if (j is! Map || j['title'] is! String || j['content'] is! String) return null;
    return NoteDraft(
      title: j['title'] as String,
      content: j['content'] as String,
      category: j['category'] is String ? j['category'] as String : 'idea',
      colorTag: j['color'] is String ? j['color'] as String : 'cream',
      creature: j['creature'] is String ? j['creature'] as String : null,
      pinned: j['pinned'] == true,
      meta: NoteMeta.fromJson(j['meta']),
    );
  }
}

class NoteBook {
  NoteBook(this.prefs, this.repo);
  final Prefs prefs;
  final NotesRepo repo;

  static const keepDays = 7;

  Map<String, dynamic> _map(String key) {
    try {
      final m = jsonDecode(prefs.sp.getString(key) ?? '{}');
      if (m is Map) return m.cast<String, dynamic>();
    } on FormatException {
      // unreadable only means: no extras
    }
    return {};
  }

  Future<void> _put(String key, Map<String, dynamic> m) => prefs.sp.setString(key, jsonEncode(m));

  NoteMeta meta(int id) => NoteMeta.fromJson(_map(Prefs.noteExtrasKey)['$id']);

  Future<void> setMeta(int id, NoteMeta meta) {
    final m = _map(Prefs.noteExtrasKey);
    final j = meta.toJson();
    j.isEmpty ? m.remove('$id') : m['$id'] = j;
    return _put(Prefs.noteExtrasKey, m);
  }

  // ---- tags
  List<String> get customTags {
    try {
      final l = jsonDecode(prefs.sp.getString(Prefs.noteTagsKey) ?? '[]');
      if (l is List) return l.whereType<String>().where((t) => !kBuiltinTags.contains(t)).toList();
    } on FormatException {
      // as above
    }
    return [];
  }

  /// Returns the tag as kept, or null when there is nothing to keep.
  Future<String?> addTag(String raw) async {
    var t = raw.trim();
    if (t.isEmpty) return null;
    if (t.runes.length > kMaxTagLength) t = String.fromCharCodes(t.runes.take(kMaxTagLength));
    if (!kBuiltinTags.contains(t) && !customTags.contains(t)) {
      await prefs.sp.setString(Prefs.noteTagsKey, jsonEncode([...customTags, t]));
    }
    return t;
  }

  /// Takes a tag of one's own away, from the list and from every note.
  Future<void> removeTag(String tag) async {
    await prefs.sp.setString(Prefs.noteTagsKey, jsonEncode(customTags.where((t) => t != tag).toList()));
    final m = _map(Prefs.noteExtrasKey);
    for (final k in m.keys.toList()) {
      final meta = NoteMeta.fromJson(m[k]);
      if (meta.tags?.contains(tag) ?? false) {
        m[k] = meta.copyWith(tags: meta.tags!.where((t) => t != tag).toList()).toJson();
      }
    }
    await _put(Prefs.noteExtrasKey, m);
  }

  /// The category column follows the first tag that has one.
  static String categoryFor(List<String> tags, String fallback) {
    for (final t in tags) {
      final c = _tagCategory[t];
      if (c != null) return c;
    }
    return fallback;
  }

  // ---- saving
  /// Saves the note with its extras and returns its id.
  Future<int> save(Note n, NoteMeta meta) async {
    final id = await repo.save(n);
    await setMeta(id, meta);
    return id;
  }

  // ---- reading
  /// Notes of one shelf, pinned first. Keywords look through titles, text and
  /// tags; a note in its envelope is never found by what is inside it.
  Future<List<({Note note, NoteMeta meta})>> list({
    String query = '',
    String? tag,
    bool bookmarked = false,
    bool archived = false,
  }) async {
    final terms = query.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final extras = _map(Prefs.noteExtrasKey);
    final out = <({Note note, NoteMeta meta})>[];
    for (final n in await repo.list(archived: archived)) {
      final meta = NoteMeta.fromJson(extras['${n.id}']);
      if (meta.trashed) continue;
      final tags = meta.tagsFor(n);
      if (tag != null && !tags.contains(tag)) continue;
      if (bookmarked && !meta.bookmark) continue;
      if (terms.isNotEmpty) {
        final hay = (meta.private ? tags.join(' ') : '${n.title}\n${n.content}\n${tags.join(' ')}').toLowerCase();
        if (!terms.every(hay.contains)) continue;
      }
      out.add((note: n, meta: meta));
    }
    return out;
  }

  // ---- trash
  Future<void> trash(int id) async {
    final n = await repo.byId(id);
    if (n == null) return;
    final m = meta(id);
    if (m.trashed) return;
    // the mark first: if the app stops in between, the note is only hidden
    await setMeta(
        id,
        m.copyWith(
            deletedAt: () => repo.clock().millisecondsSinceEpoch, wasArchived: n.isArchived, wasPinned: n.isPinned));
    await repo.shelve(id, archived: true, pinned: false);
    await clearDraft(id);
  }

  Future<void> restore(int id) async {
    final m = meta(id);
    if (!m.trashed) return;
    await repo.shelve(id, archived: m.wasArchived, pinned: m.wasPinned);
    await setMeta(id, m.copyWith(deletedAt: () => null, wasArchived: false, wasPinned: false));
  }

  /// Newest first.
  Future<List<({Note note, NoteMeta meta})>> trashed() async {
    final out = <({Note note, NoteMeta meta})>[];
    for (final e in _map(Prefs.noteExtrasKey).entries) {
      final meta = NoteMeta.fromJson(e.value), id = int.tryParse(e.key);
      if (!meta.trashed || id == null) continue;
      final n = await repo.byId(id);
      if (n != null) out.add((note: n, meta: meta));
    }
    return out..sort((a, b) => b.meta.deletedAt!.compareTo(a.meta.deletedAt!));
  }

  /// For good.
  Future<void> erase(int id) async {
    await repo.delete(id);
    await setMeta(id, const NoteMeta());
    await clearDraft(id);
  }

  /// Days a trashed note still waits, at least 1.
  int daysLeft(NoteMeta m) {
    final gone = repo.clock().difference(DateTime.fromMillisecondsSinceEpoch(m.deletedAt!)).inDays;
    return (keepDays - gone).clamp(1, keepDays);
  }

  /// Lets go of what has been in the trash for [keepDays] days.
  Future<void> purge() async {
    final limit = repo.clock().subtract(const Duration(days: keepDays)).millisecondsSinceEpoch;
    for (final t in await trashed()) {
      // only what is still where the trash put it
      if (t.meta.deletedAt! <= limit && t.note.isArchived) await erase(t.note.id!);
    }
  }

  // ---- drafts ('new', or a note's id)
  NoteDraft? draft(int? id) => NoteDraft.fromJson(_map(Prefs.noteDraftsKey)['${id ?? 'new'}']);

  Future<void> saveDraft(int? id, NoteDraft d) {
    final m = _map(Prefs.noteDraftsKey);
    m['${id ?? 'new'}'] = d.toJson();
    return _put(Prefs.noteDraftsKey, m);
  }

  Future<void> clearDraft(int? id) async {
    final m = _map(Prefs.noteDraftsKey);
    if (m.remove('${id ?? 'new'}') != null) await _put(Prefs.noteDraftsKey, m);
  }

  // ---- export
  Future<({int open, int private})> exportCounts() async {
    var open = 0, private = 0;
    for (final archived in [false, true]) {
      for (final e in await list(archived: archived)) {
        e.meta.private ? private++ : open++;
      }
    }
    return (open: open, private: private);
  }

  /// Every note that is not in the trash, as Markdown or plain text. Notes in
  /// their envelope stay out unless asked for.
  Future<String> export({bool markdown = true, bool includePrivate = false}) async {
    final out = StringBuffer(markdown ? '# 星光手札\n' : '星光手札\n');
    for (final archived in [false, true]) {
      for (final e in await list(archived: archived)) {
        final n = e.note, m = e.meta;
        if (m.private && !includePrivate) continue;
        final d = DateTime.fromMillisecondsSinceEpoch(n.createdAt);
        final facts = [
          '${d.year}/${d.month}/${d.day}',
          ...m.tagsFor(n),
          if (m.weather != null) '天氣：${weatherStamps[m.weather]}',
          if (archived) '封存',
        ].join('・');
        var body = n.content.trimRight();
        if (markdown) {
          body = body
              .split('\n')
              .map((l) => l.startsWith(kBoxDone)
                  ? '- [x] ${l.substring(1).trim()}'
                  : l.startsWith(kBoxOpen)
                      ? '- [ ] ${l.substring(1).trim()}'
                      : l)
              .join('\n');
        }
        out
          ..writeln()
          ..writeln(markdown ? '## ${n.displayTitle}' : '【${n.displayTitle}】')
          ..writeln(facts)
          ..writeln()
          ..writeln(body);
      }
    }
    return out.toString();
  }
}
