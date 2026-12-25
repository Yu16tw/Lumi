import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// The warm lines shown in reminder notifications, and which of them have
/// already had a turn. A line comes back only after every other line that fits
/// the same moment has been used.
///
/// Every upcoming alert keeps the line it was given, so syncing the schedule
/// again (app start, resume, edits) does not use up lines.
class NotifCopy {
  static const asset = 'assets/data/notif_lines.json';
  static const prefsKey = 'notif_rotation';

  /// Pool name to lines, as in [asset].
  final Map<String, List<String>> pools;
  final SharedPreferences sp;
  final Random _random;

  /// All lines in file order; the rotation record stores positions in here.
  final List<String> lines;
  final Map<String, List<int>> _ids = {};

  /// Lines that had their turn, oldest first.
  final List<int> _used = [];

  /// Reminder uid and alert time to the line that alert carries.
  final Map<String, int> _slots = {};

  NotifCopy(this.pools, this.sp, {Random? random})
      : _random = random ?? Random(),
        lines = [for (final p in pools.values) ...p] {
    var i = 0;
    for (final e in pools.entries) {
      _ids[e.key] = [for (var k = 0; k < e.value.length; k++) i++];
    }
    _restore();
  }

  static Map<String, List<String>> decode(String source) => {
        for (final e in (jsonDecode(source) as Map<String, dynamic>).entries) e.key: (e.value as List).cast<String>(),
      };

  static Future<NotifCopy> load(SharedPreferences sp, {AssetBundle? bundle}) async =>
      NotifCopy(decode(await (bundle ?? rootBundle).loadString(asset)), sp);

  /// Built-in categories with lines of their own. Everything else (study, work,
  /// important, custom and the user's own categories) gets the general mix.
  static const _categoryPool = <String, String>{
    'water': 'water',
    'med': 'health',
    'meal': 'meal',
    'exercise': 'rest',
    'care': 'rest',
    'sleep': 'night',
  };

  static String _timeOfDay(int hour) => hour >= 5 && hour < 11
      ? 'morning'
      : hour >= 11 && hour < 17
          ? 'afternoon'
          : hour >= 17 && hour < 21
              ? 'evening'
              : 'night';

  static String _season(int month) => month >= 3 && month <= 5
      ? 'spring'
      : month >= 6 && month <= 8
          ? 'summer'
          : month >= 9 && month <= 11
              ? 'autumn'
              : 'winter';

  /// The pools a reminder of this category, ringing at [at], draws from.
  static List<String> poolsFor(String category, String companion, DateTime at) {
    final own = _categoryPool[category];
    if (own != null) return [own];
    return [_timeOfDay(at.hour), _season(at.month), 'friend_$companion'];
  }

  /// The line for one alert, or null when there is none to give.
  String? lineFor({required String uid, required String category, required String companion, required DateTime at}) {
    final fits = [for (final p in poolsFor(category, companion, at)) ...?_ids[p]];
    if (fits.isEmpty) return null;
    final slot = '$uid|${occKey(at)}';
    final kept = _slots[slot];
    if (kept != null && fits.contains(kept)) return lines[kept];
    final id = _draw(fits);
    _slots[slot] = id;
    return lines[id];
  }

  int _draw(List<int> fits) {
    final used = _used.toSet();
    var fresh = [for (final i in fits) if (!used.contains(i)) i];
    if (fresh.isEmpty) {
      // A new round for these lines. The most recent few stay out, so the end
      // of one round never meets the start of the next.
      final mine = fits.toSet();
      final order = [for (final i in _used) if (mine.contains(i)) i];
      final recent = order.sublist(order.length - min(10, fits.length ~/ 2)).toSet();
      _used.removeWhere((i) => mine.contains(i) && !recent.contains(i));
      fresh = [for (final i in fits) if (!recent.contains(i)) i];
    }
    final id = fresh[_random.nextInt(fresh.length)];
    _used.add(id);
    return id;
  }

  /// Writes the record down; alerts more than a day old are dropped from it.
  Future<void> save(DateTime now) async {
    final old = now.subtract(const Duration(days: 1));
    _slots.removeWhere((k, _) => parseOcc(k.substring(k.lastIndexOf('|') + 1)).isBefore(old));
    await sp.setString(prefsKey, jsonEncode({'used': _used, 'slots': _slots}));
  }

  void _restore() {
    try {
      final m = jsonDecode(sp.getString(prefsKey) ?? '{}') as Map<String, dynamic>;
      bool known(Object? i) => i is int && i >= 0 && i < lines.length;
      _used.addAll((m['used'] as List? ?? const []).where(known).cast<int>());
      for (final e in (m['slots'] as Map<String, dynamic>? ?? const {}).entries) {
        if (known(e.value)) _slots[e.key] = e.value as int;
      }
    } catch (_) {
      // an unreadable record only means a fresh round
      _used.clear();
      _slots.clear();
    }
  }
}
