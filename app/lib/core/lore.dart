import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

const kLoreAsset = 'assets/data/friends_lore_v2.json';

class Story {
  final int no, unlockAffinity;
  final String title, text;
  const Story(this.no, this.title, this.unlockAffinity, this.text);
}

class LetterText {
  final int no;
  final String from, title, text;
  const LetterText(this.no, this.from, this.title, this.text);
}

/// Original texts of the ten friends: codex stories, speech bubbles, the fifty
/// mailbox letters and the little island events.
class Lore {
  Lore._(this._m);
  final Map<String, dynamic> _m;

  static Lore parse(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    if (m['format'] != 'lumi-friends-lore') throw const FormatException('not a lore file');
    return Lore._(m);
  }

  static Future<Lore> load([AssetBundle? bundle]) async => parse(await (bundle ?? rootBundle).loadString(kLoreAsset, cache: false));

  Map<String, dynamic> get _friends => _m['friends'] as Map<String, dynamic>;
  Iterable<String> get friends => _friends.keys;
  String nameOf(String id) => (_friends[id] as Map)['name_zh'] as String;

  List<Story> storiesOf(String id) => [
    for (final s in ((_friends[id] as Map)['stories'] as List).cast<Map<String, dynamic>>())
      Story(s['no'] as int, s['title'] as String, s['unlock_affinity'] as int, s['text'] as String),
  ];

  /// Lines for a situation, e.g. `linesOf('puffy', 'time', 'dusk')`,
  /// `linesOf('fiona', 'building', 'crystal_lamp')` or `linesOf('nimo', 'touch')`.
  List<String> linesOf(String id, String group, [String? key]) {
    final g = ((_friends[id] as Map?)?['lines'] as Map?)?[group];
    if (g is List) return g.cast<String>();
    if (g is Map && key != null && g[key] is List) return (g[key] as List).cast<String>();
    return const [];
  }

  /// Everything a friend can say.
  Iterable<String> linesOfAll(String id) sync* {
    for (final g in ((_friends[id] as Map?)?['lines'] as Map? ?? const {}).values) {
      for (final l in g is Map ? g.values : [g]) {
        if (l is List) yield* l.cast<String>();
      }
    }
  }

  /// Ids of the three buildings a friend has its own lines for.
  List<String> favouritesOf(String id) => [
    ...(((((_friends[id] as Map?)?['lines'] as Map?)?['building'] as Map?) ?? const {}).keys.cast<String>()),
  ];

  List<String> allLines(String id) {
    Iterable<String> walk(Object? v) sync* {
      if (v is String) yield v;
      if (v is List) yield* v.expand(walk);
      if (v is Map) yield* v.values.expand(walk);
    }

    return walk((_friends[id] as Map)['lines']).toList();
  }

  /// A line that was not among the last few ones, so bubbles do not repeat.
  String? pick(List<String> from, Random rng, [Iterable<String> recent = const []]) {
    final fresh = from.where((l) => !recent.contains(l)).toList();
    final pool = fresh.isEmpty ? from : fresh;
    return pool.isEmpty ? null : pool[rng.nextInt(pool.length)];
  }

  List<LetterText> get letters => [
    for (final l in (_m['letters'] as List).cast<Map<String, dynamic>>())
      LetterText(l['no'] as int, l['from'] as String, l['title'] as String, l['text'] as String),
  ];

  int get eventCount => (_m['events'] as List).length;
  String event(int i, String friend) =>
      (((_m['events'] as List)[i % eventCount] as Map)['text'] as String).replaceAll('{name}', nameOf(friend));
}
