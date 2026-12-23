// 四季小節慶: the calendar, the recipes and orders, the words used, and the
// preview that must not change anything.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/festival.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/festival_preview.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'management_screens.dart';
import 'support.dart';

void main() {
  group('the calendar', () {
    test('each festival begins and ends with the local day, fourteen days in all', () {
      for (final f in Festival.values) {
        final first = DateTime(2026, f.fromMonth, f.fromDay);
        final last = DateTime(f.crossesYear ? 2027 : 2026, f.toMonth, f.toDay, 23, 59, 59);
        expect(f.covers(first), isTrue, reason: '${f.name} first second');
        expect(f.covers(last), isTrue, reason: '${f.name} last second');
        expect(f.covers(first.subtract(const Duration(seconds: 1))), isFalse, reason: '${f.name} before');
        expect(f.covers(last.add(const Duration(seconds: 1))), isFalse, reason: '${f.name} after');
        expect(DateTime.utc(last.year, last.month, last.day).difference(DateTime.utc(2026, f.fromMonth, f.fromDay)).inDays + 1, 14);
      }
    });

    test('no two festivals share a day, leap years included', () {
      for (var d = DateTime(2028, 1, 1); d.year < 2030; d = DateTime(d.year, d.month, d.day + 1)) {
        expect(Festival.values.where((f) => f.covers(d)).length, lessThanOrEqualTo(1), reason: '$d');
      }
      expect(festivalAt(DateTime(2028, 2, 29)), isNull);
    });

    test('the snow lantern night runs over the new year as one', () {
      expect(festivalAt(DateTime(2026, 12, 31, 23)), Festival.winter);
      expect(festivalAt(DateTime(2027, 1, 1)), Festival.winter);
      expect(Festival.winter.seasonKey(DateTime(2026, 12, 31)), 'winter_2026');
      expect(Festival.winter.seasonKey(DateTime(2027, 1, 2)), 'winter_2026');
      expect(Festival.winter.seasonKey(DateTime(2027, 12, 20)), 'winter_2027');
      expect(Festival.spring.seasonKey(DateTime(2027, 4, 1)), 'spring_2027');
    });

    test('every festival comes back every year', () {
      for (final f in Festival.values) {
        for (var y = 2027; y < 2040; y++) {
          expect(festivalAt(DateTime(y, f.fromMonth, f.fromDay, 12)), f);
        }
      }
    });
  });

  group('workshop and orders', () {
    test('two recipes each, found by id, never part of the everyday board', () {
      expect(festivalRecipes, hasLength(8));
      expect({for (final r in festivalRecipes) r.id}, hasLength(8));
      expect({for (final r in recipes) r.id}.intersection({for (final r in festivalRecipes) r.id}), isEmpty);
      for (final f in Festival.values) {
        for (final r in recipesOf(f)) {
          expect(recipeById[r.id], same(r));
          expect(festivalOfRecipe(r.id), f);
        }
      }
      final rng = math.Random(3);
      for (var i = 0; i < 2000; i++) {
        final o = draftOrder(rng, 1 + i % 30);
        expect(o.wants.keys.every((id) => festivalOfRecipe(id) == null), isTrue);
      }
    });

    test('a festival order asks only for that festival and pays its usual share', () {
      final rng = math.Random(7);
      for (final f in Festival.values) {
        final ids = {for (final r in recipesOf(f)) r.id};
        for (var i = 0; i < 300; i++) {
          final o = draftFestivalOrder(rng, f);
          expect(o.kind, OrderKind.festival);
          expect(o.wants, isNotEmpty);
          expect(ids.containsAll(o.wants.keys), isTrue);
          expect(o.wants.values.every((n) => n == 1 || n == 2), isTrue);
          final direct = directValue(o.wants);
          expect(o.starlight, inInclusiveRange((direct * kOrderFactorMin).floor(), (direct * kOrderFactorMax).ceil()));
          expect(o.xp, greaterThanOrEqualTo(5));
        }
      }
    });

    test('at most two wait, and the next comes four hours after a delivery', () {
      const now = 1000 * 3600000;
      expect(festivalOrderDue(open: 0, lastDoneAt: null, now: now), isTrue);
      expect(festivalOrderDue(open: 2, lastDoneAt: null, now: now), isFalse);
      expect(festivalOrderDue(open: 1, lastDoneAt: now - kFestivalOrderGapMs + 1, now: now), isFalse);
      expect(festivalOrderDue(open: 1, lastDoneAt: now - kFestivalOrderGapMs, now: now), isTrue);
      // a clock turned back is not punished
      expect(festivalOrderDue(open: 0, lastDoneAt: now + 86400000, now: now), isTrue);
    });
  });

  group('in the database', () {
    late TestEnv env;
    late Database db;
    late EconomyRepo eco;
    late Clock clock;

    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
      clock = Clock(DateTime(2026, 12, 20, 10));
      await IslandRepo(db, catalog, clock: clock.call).load();
      eco = EconomyRepo(db, catalog, clock: clock.call);
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });

    Future<List<Order>> waiting() async => [for (final o in (await eco.load()).orders) if (o.kind == OrderKind.festival) o];
    Future<void> give(Map<String, int> goods) async {
      for (final e in goods.entries) {
        await db.execute('INSERT OR REPLACE INTO goods(recipe_id, amount) VALUES(?, ?)', [e.key, e.value]);
      }
    }

    Future<void> handIn(Order o) async {
      await give(o.wants);
      await eco.deliver(o.id);
    }

    Future<int> count(String table) async => (await db.query(table)).length;

    test('a visit teaches the two recipes once and keeps them after the season', () async {
      await expectLater(eco.craft('velvet_cocoa'), throwsA(isA<IslandError>()));
      await eco.arrive();
      await eco.arrive();
      expect((await eco.load()).learned, {'velvet_cocoa', 'snow_lantern'});
      expect(await count('festival_log'), 1);
      clock.now = DateTime(2027, 2, 15);
      await eco.arrive();
      await db.execute("INSERT OR REPLACE INTO resources(key, amount) VALUES('dew', 9), ('cloud', 9)");
      await eco.craft('velvet_cocoa');
      expect((await eco.load()).jobs.single.recipe, 'velvet_cocoa');
    });

    test('two orders wait, the board never swaps them away, the next takes four hours', () async {
      await eco.arrive();
      final first = await waiting();
      expect(first, hasLength(kFestivalOrdersOpen));
      clock.now = clock.now.add(const Duration(hours: 3));
      await eco.arrive(); // the everyday board has turned over by now
      expect([for (final o in await waiting()) o.id], [for (final o in first) o.id]);
      await handIn(first.first);
      clock.now = clock.now.add(const Duration(hours: 3, minutes: 59));
      await eco.arrive();
      expect(await waiting(), hasLength(1));
      clock.now = clock.now.add(const Duration(minutes: 1));
      await eco.arrive();
      expect(await waiting(), hasLength(2));
    });

    test('three orders over two years bring the keepsake and its frame, once', () async {
      await eco.arrive();
      await handIn((await waiting()).first);
      expect(await count('festival_souvenirs'), 0);
      // the order still waiting is handed in long after the season
      clock.now = DateTime(2027, 3, 1);
      await handIn((await waiting()).single);
      expect((await db.query('festival_log')).single['orders_done'], 2);
      expect(await count('festival_souvenirs'), 0);
      clock.now = DateTime(2027, 12, 21);
      await eco.arrive();
      await handIn((await waiting()).first);
      expect((await db.query('festival_souvenirs')).single['item_id'], Festival.winter.souvenirId);
      expect(await db.query('progress', where: 'key = ?', whereArgs: [Festival.winter.frameKey]), hasLength(1));
      expect((await eco.load()).festivalDone[Festival.winter], 3);
      await handIn((await waiting()).first);
      expect(await count('festival_souvenirs'), 1);
      expect([for (final r in await db.query('festival_log', orderBy: 'season_key')) r['season_key']], ['winter_2026', 'winter_2027']);
    });

    test('orders left from last season do not block the next festival', () async {
      await eco.arrive();
      clock.now = DateTime(2027, 4, 2);
      await eco.arrive();
      final wants = [for (final o in await waiting()) festivalOfRecipe(o.wants.keys.first)];
      expect(wants.where((f) => f == Festival.winter), hasLength(2));
      expect(wants.where((f) => f == Festival.spring), hasLength(2));
    });

    test('a delivery that fails half way counts nothing', () async {
      await eco.arrive();
      final o = (await waiting()).first;
      await give(o.wants);
      await db.execute("CREATE TRIGGER no_count BEFORE UPDATE ON festival_log BEGIN SELECT RAISE(ABORT, 'no'); END");
      await expectLater(eco.deliver(o.id), throwsA(isA<DatabaseException>()));
      expect(await waiting(), hasLength(2));
      expect((await eco.load()).goods[o.wants.keys.first], o.wants.values.first);
    });

    test('switched off: no recipes and no orders arrive', () async {
      await eco.arrive(festivals: false);
      expect(await count('festival_log'), 0);
      expect(await count('festival_recipes'), 0);
      expect(await waiting(), isEmpty);
    });
  });

  test('the words never hurry anyone', () {
    final words = RegExp('倒數|錯過|最後|限時|快去|趕快|只剩');
    for (final path in ['lib/core/festival.dart', 'lib/core/economy/festival_repo.dart', 'lib/screens/festival_preview.dart']) {
      expect(words.hasMatch(File(path).readAsStringSync()), isFalse, reason: path);
    }
    for (final f in Festival.values) {
      expect(f.returnText, contains('會回來'));
    }
  });

  testWidgets('a preview of each festival leaves the whole database as it was', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester);

    Future<String> dump() async {
      final db = Services.store.db;
      final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name");
      return [for (final t in tables) '${t['name']}: ${await db.rawQuery('SELECT * FROM "${t['name']}"')}'].join('\n');
    }

    final before = await tester.runAsync(dump);
    for (final f in Festival.values) {
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: FestivalPreviewScreen(festival: f, catalogJson: catalogJson)));
      for (var i = 0; i < 100 && find.byKey(const Key('preview-surface')).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('預覽・${f.nameZh}'), findsOneWidget);
      await tester.drag(find.byKey(const Key('preview-surface')), const Offset(-120, 60));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull, reason: f.name);
    }
    expect(await tester.runAsync(dump), before);
    await w.close(tester);
  });
}
