import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import 'models.dart';
import 'store.dart';

/// Texts for the Android home screen widget. Only numbers and a friendly line
/// go there, never a title or a medicine name: a home screen is seen by others.
class HomeWidget {
  static const _ch = MethodChannel('lumi/widget');

  /// How many days ahead are prepared, so the widget is right after midnight
  /// even if the app stays closed.
  static const kDays = 7;

  static const lines = <String>[
    '慢慢來就好，我在雲上陪你',
    '喝口水，看看窗外的天空吧',
    '今天的雲看起來很好摸',
    '累了就靠著我休息一下',
    '你已經做得很好了',
    '我幫你留了一顆星星',
    '風很舒服，要不要一起發呆',
    '不急，星光會等你',
    '把今天的小事寫進手札吧',
    '想你的時候，我就看看月亮',
  ];

  /// [left]: notices still open today, then the number planned for the days after.
  static Map<String, Object> payload({required DateTime now, required List<int> left, required int doneToday, required String friend, required String friendName, String nickname = ''}) => {
        'friend': friend,
        'friendName': friendName,
        'days': {
          for (final (i, n) in left.indexed) ymd(DateTime(now.year, now.month, now.day + i)): _day(DateTime(now.year, now.month, now.day + i), n, i == 0 ? doneToday : 0, nickname),
        },
      };

  static Map<String, String> _day(DateTime d, int left, int done, String nickname) {
    final name = nickname.trim().isEmpty ? '' : '${nickname.trim()}，';
    final line = lines[(d.year * 372 + d.month * 31 + d.day) % lines.length];
    return {
      'title': left > 0
          ? '今天還有 $left 份委託'
          : done > 0
              ? '今天的委託都完成了'
              : '今天沒有委託，好好休息',
      'line': '$name$line',
    };
  }

  static Future<Map<String, Object>> payloadOf(AppStore s) async {
    final now = s.clock(), today = dateOnly(now);
    final all = await s.occurrences(today, DateTime(today.year, today.month, today.day + kDays));
    final left = List.filled(kDays, 0);
    var done = 0;
    for (final o in all) {
      final i = DateTime.utc(o.at.year, o.at.month, o.at.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
      if (i < 0 || i >= kDays) continue;
      final st = o.status(now);
      if (st == OccStatus.done && i == 0) done++;
      if (st == OccStatus.pending || st == OccStatus.snoozed) left[i]++;
    }
    final c = creatureById(s.prefs.defaultCompanion);
    return payload(now: now, left: left, doneToday: done, friend: c.id, friendName: c.zh, nickname: s.prefs.nickname);
  }

  // ---- keeping it fresh
  static Timer? _soon;
  static String _last = '';

  static void follow(AppStore s) {
    s.addListener(() => _later(s));
    _later(s);
  }

  static void _later(AppStore s) {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 800), () => unawaited(sync(s)));
  }

  /// Writes the texts if they have changed. Without a widget, or on another
  /// platform, nothing happens.
  static Future<void> sync(AppStore s) async {
    try {
      final json = jsonEncode(await payloadOf(s));
      if (json == _last) return;
      await _ch.invokeMethod<int>('update', {'json': json});
      _last = json;
    } on MissingPluginException {
      return;
    } catch (e) {
      debugPrint('home widget: $e');
    }
  }

  // ---- shortcuts
  static void onOpen(void Function(String target) go) {
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'open' && c.arguments is String) go(c.arguments as String);
    });
    unawaited(() async {
      try {
        final t = await _ch.invokeMethod<String>('opened');
        if (t != null) go(t);
      } on MissingPluginException {
        return;
      } catch (e) {
        debugPrint('home widget: $e');
      }
    }());
  }
}
