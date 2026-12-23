import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import 'models.dart';
import 'store.dart';

enum WidgetDone { done, already, ask, nothing }

/// Texts for the Android home screen widget. Only numbers and a friendly line
/// go there; a home screen is seen by others, so titles (which may name a
/// medicine) appear only after the user switched that on in the settings.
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

  /// The friend who keeps you company on [d]: another one most days.
  static Creature friendOf(DateTime d) => creatures[(d.year * 372 + d.month * 31 + d.day) * 7 % creatures.length];

  /// [left]: notices still open today, then the number planned for the days
  /// after. [next]: the first open one of each day, if any.
  static Map<String, Object> payload({required DateTime now, required List<int> left, required int doneToday, List<Occurrence?> next = const [], String nickname = '', bool titles = false}) {
    final today = friendOf(now);
    return {
      'friend': today.id,
      'friendName': today.zh,
      'days': {
        for (final (i, n) in left.indexed)
          ymd(DateTime(now.year, now.month, now.day + i)): _day(DateTime(now.year, now.month, now.day + i), n, i == 0 ? doneToday : 0, i < next.length ? next[i] : null, nickname, titles),
      },
    };
  }

  static Map<String, String> _day(DateTime d, int left, int done, Occurrence? next, String nickname, bool titles) {
    final friend = friendOf(d);
    final name = nickname.trim().isEmpty ? '' : '${nickname.trim()}，';
    final line = lines[(d.year * 372 + d.month * 31 + d.day) % lines.length];
    return {
      'title': left > 0
          ? '今天還有 $left 份委託'
          : done > 0
              ? '今天的委託都完成了'
              : '今天沒有委託，好好休息',
      'line': titles && next != null ? '${hhmm(next.at)} ${next.reminder.title}' : '$name$line',
      'friend': friend.id,
      'friendName': friend.zh,
      // only an id and a time: the button itself never says what it is about
      if (next != null) 'next': '$kDone${next.reminder.id}|${occKey(next.at)}',
      if (next != null) 'button': '完成 ${hhmm(next.at)}',
    };
  }

  static const kDone = 'done:';
  static String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// The widget's 完成 button. It goes the same way as a tap inside the app, so
  /// records, rewards and notifications stay in step; a second tap on a stale
  /// button does nothing. Medicine is never logged unseen: the app asks.
  static Future<(WidgetDone, Occurrence?)> complete(AppStore s, String target) async {
    final parts = target.startsWith(kDone) ? target.substring(kDone.length).split('|') : const <String>[];
    if (parts.length != 2) return (WidgetDone.nothing, null);
    final id = int.tryParse(parts[0]);
    final now = s.clock();
    for (final o in await s.today()) {
      if (o.reminder.id != id || occKey(o.at) != parts[1]) continue;
      final st = o.status(now);
      if (st == OccStatus.done || st == OccStatus.skipped) return (WidgetDone.already, o);
      if (o.reminder.med != null) return (WidgetDone.ask, o);
      await s.act(o.reminder, o.at, OccStatus.done);
      return (WidgetDone.done, o);
    }
    return (WidgetDone.nothing, null);
  }

  static Future<Map<String, Object>> payloadOf(AppStore s) async {
    final now = s.clock(), today = dateOnly(now);
    final all = await s.occurrences(today, DateTime(today.year, today.month, today.day + kDays));
    final left = List.filled(kDays, 0);
    var done = 0;
    final next = List<Occurrence?>.filled(kDays, null);
    for (final o in all) {
      final i = DateTime.utc(o.at.year, o.at.month, o.at.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
      if (i < 0 || i >= kDays) continue;
      final st = o.status(now);
      if (st == OccStatus.done && i == 0) done++;
      if (st == OccStatus.pending || st == OccStatus.snoozed) {
        left[i]++;
        next[i] ??= o;
      }
    }
    return payload(now: now, left: left, doneToday: done, next: next, nickname: s.prefs.nickname, titles: s.prefs.widgetTitles);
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
