// 今日心情夥伴貼紙: a sticker the player may put on a day, or not. Kept in
// SharedPreferences as one JSON map of day -> mood. Nothing is counted, and a day
// without a sticker is just a day.

import 'dart:convert';

import 'prefs.dart';

/// [friend] comes along with the sticker; [reply] is what it says.
typedef Mood = ({String id, String label, String friend, String reply});

const moods = <Mood>[
  (id: 'happy', label: '開心', friend: 'milulu', reply: '咩嗚！開心開心！跟你一起跳！'),
  (id: 'calm', label: '平靜', friend: 'lumia', reply: '嗯，這樣的日子，慢慢過就很好。'),
  (id: 'warm', label: '暖暖的', friend: 'fiona', reply: '嘿嘿，那這盞燈就不用開太亮囉。'),
  (id: 'curious', label: '好奇', friend: 'chichiro', reply: '嘿，是哪一件事？聽起來可以畫進地圖。'),
  (id: 'story', label: '想聽故事', friend: 'vera', reply: '蠟燭還長。坐下吧，從哪一頁都行。'),
  (id: 'sleepy', label: '想睡', friend: 'nimo', reply: '呼……枕頭分你一半……'),
  (id: 'tired', label: '有點累', friend: 'puffy', reply: '嗯……那就趴著。趴著也算一件事。'),
  (id: 'quiet', label: '想靜靜', friend: 'yulian', reply: '噓……我不說話，就坐在旁邊。'),
  (id: 'nervous', label: '有點緊張', friend: 'doris', reply: '那、那個，我也常常這樣。燈借你拿。'),
  (id: 'grumpy', label: '悶悶的', friend: 'noah', reply: '……餅乾放這裡。想說再說，唔。'),
];

Mood? moodById(String? id) {
  for (final m in moods) {
    if (m.id == id) return m;
  }
  return null;
}

String moodDay(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

extension MoodStickers on Prefs {
  static const _key = 'mood_stickers';

  /// About a year and a half; the oldest make room for new ones.
  static const kKept = 550;

  Map<String, String> get _stickers {
    try {
      final m = jsonDecode(sp.getString(_key) ?? '{}');
      if (m is Map) return {for (final e in m.entries) if (e.value is String) '${e.key}': e.value as String};
    } on FormatException {
      // an unreadable value only means: no stickers
    }
    return {};
  }

  Mood? moodOn(DateTime day) => moodById(_stickers[moodDay(day)]);

  /// null takes the sticker off again.
  Future<void> setMood(DateTime day, String? id) {
    final m = _stickers;
    id == null ? m.remove(moodDay(day)) : m[moodDay(day)] = id;
    final days = m.keys.toList()..sort();
    for (final old in days.take(days.length > kKept ? days.length - kKept : 0)) {
      m.remove(old);
    }
    return sp.setString(_key, jsonEncode(m));
  }
}
