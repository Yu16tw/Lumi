import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/notif_copy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

void main() {
  final pools = NotifCopy.decode(File(NotifCopy.asset).readAsStringSync());
  final all = [for (final p in pools.values) ...p];

  Future<NotifCopy> copy([int seed = 1]) async {
    final prefs = await testPrefs();
    return NotifCopy(pools, prefs.sp, random: Random(seed));
  }

  group('lines', () {
    test('exactly 1,000, none twice', () {
      expect(all.length, 1000);
      expect(all.toSet().length, 1000);
      // also not the same words with other punctuation
      expect(all.map((l) => l.replaceAll(RegExp(r'[^\u4e00-\u9fff]'), '')).toSet().length, 1000);
    });

    test('not blank, fit a notification, no pressure words, no retired names', () {
      final banned = RegExp('快|趕|漏|錯過|斷|懲罰|再不|最後|期限|警告|忘|應該|怎麼|還沒|諾亞星|噗芙|星拉|露娜|蘑希|芙芙|米絲蒂');
      for (final l in all) {
        expect(l.trim(), l);
        expect(l.runes.length, inInclusiveRange(12, 32), reason: l);
        expect(banned.hasMatch(l), isFalse, reason: l);
      }
    });

    test('no sentence is built from a shared opening or ending', () {
      for (final cut in [(String l) => l.substring(0, 6), (String l) => l.substring(l.length - 6)]) {
        final count = <String, int>{};
        for (final l in all) {
          count.update(cut(l), (v) => v + 1, ifAbsent: () => 1);
        }
        expect(count.entries.where((e) => e.value > 3), isEmpty);
      }
    });

    test('every pool a reminder can ask for exists and has enough lines', () {
      for (final category in ['water', 'med', 'meal', 'exercise', 'care', 'sleep', 'study', 'work', 'important', 'custom']) {
        for (final friend in ['lumia', 'puffy', 'fiona', 'noah', 'milulu', 'yulian', 'nimo', 'vera', 'doris', 'chichiro']) {
          for (var month = 1; month <= 12; month++) {
            for (var hour = 0; hour < 24; hour++) {
              for (final p in NotifCopy.poolsFor(category, friend, DateTime(2027, month, 1, hour))) {
                expect(pools[p]?.length ?? 0, greaterThanOrEqualTo(18), reason: p);
              }
            }
          }
        }
      }
    });
  });

  group('rotation', () {
    final start = DateTime(2027, 1, 1, 9);
    String draw(NotifCopy c, int i, {String category = 'water', String companion = 'chichiro'}) =>
        c.lineFor(uid: 'a', category: category, companion: companion, at: start.add(Duration(minutes: i)))!;

    test('a whole pool is used before any line returns', () async {
      final c = await copy();
      final n = pools['water']!.length;
      final round = [for (var i = 0; i < n; i++) draw(c, i)];
      expect(round.toSet(), pools['water']!.toSet());
      final next = [for (var i = n; i < n * 2; i++) draw(c, i)];
      // across the turn of the round too
      final both = [...round, ...next];
      for (var i = 0; i + 10 < both.length; i++) {
        expect(both.sublist(i, i + 10).toSet().length, 10, reason: 'at $i');
      }
    });

    test('a category takes its own lines, others the general mix', () async {
      final c = await copy();
      expect(pools['health'], contains(draw(c, 0, category: 'med', companion: 'nimo')));
      final mix = [...pools['morning']!, ...pools['winter']!, ...pools['friend_noah']!];
      for (var i = 1; i < 40; i++) {
        expect(mix, contains(draw(c, i, category: 'custom', companion: 'noah')));
      }
    });

    test('an alert keeps its line, also after a restart, without using up others', () async {
      final prefs = await testPrefs();
      final first = NotifCopy(pools, prefs.sp, random: Random(1));
      final line = draw(first, 0);
      expect(draw(first, 0), line);
      await first.save(start);
      final again = NotifCopy(pools, prefs.sp, random: Random(2));
      expect(draw(again, 0), line);
      final rest = [for (var i = 1; i < pools['water']!.length; i++) draw(again, i)];
      expect(rest, isNot(contains(line)));
    });

    test('a broken record starts over instead of failing', () async {
      SharedPreferences.setMockInitialValues({NotifCopy.prefsKey: 'nonsense'});
      final c = NotifCopy(pools, await SharedPreferences.getInstance());
      expect(pools['water'], contains(draw(c, 0)));
    });
  });

  group('scheduled notifications', () {
    late TestEnv env;
    setUp(() async => env = await TestEnv.create());
    tearDown(() => env.dispose());

    test('each alert gets its own line; what the user wrote stays', () async {
      final db = await env.open(kDbVersion);
      final prefs = await testPrefs();
      final backend = FakeBackend();
      final clock = Clock(DateTime(2027, 1, 1, 8));
      final store = makeStore(db, prefs, backend, clock);
      store.notifCopy = NotifCopy(pools, prefs.sp, random: Random(1));
      await store.load();
      final water = await store.saveReminder(
          store.draft(categoryKey: 'water').copyWith(title: '喝水', times: const [540, 720, 900]));
      final own = await store.saveReminder(store.draft().copyWith(title: '澆花', description: '陽台那盆', times: const [600]));

      final bodies = [for (final s in backend.forReminder(water)) s.body];
      expect(bodies.length, 3);
      expect(bodies.toSet().length, 3);
      expect(bodies.every(pools['water']!.contains), isTrue);
      expect(backend.forReminder(own).single.body, '陽台那盆');

      await store.syncNotifications();
      expect({for (final s in backend.forReminder(water)) s.body}, bodies.toSet());

      // the next day the same alarms carry new lines
      clock.now = DateTime(2027, 1, 2, 8);
      await store.syncNotifications();
      expect({for (final s in backend.forReminder(water)) s.body}.intersection(bodies.toSet()), isEmpty);
      await db.close();
    });
  });
}
