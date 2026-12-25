import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cozy/thanks.dart';
import 'package:lumi/core/cozy/wishes.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/live.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/economy/surprises.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/screens/mailbox.dart';
import 'package:lumi/widgets/wish_sheet.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
final book = WishBook.parse(File(kWishAsset).readAsStringSync());

/// The single number of a one-column query.
int? first(List<Map<String, Object?>> rows) => rows.firstOrNull?.values.first as int?;

void main() {
  late TestEnv env;
  late Database db;
  late EconomyRepo eco;
  late WishRepo repo;
  final clock = Clock(DateTime(2026, 12, 22, 10));

  Future<void> open() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    clock.now = DateTime(2026, 12, 22, 10);
    eco = EconomyRepo(db, catalog, clock: clock.call);
    repo = WishRepo(eco, book, random: math.Random(1));
  }

  Future<void> shut() async {
    await db.close();
    await env.dispose();
  }

  Future<int> wait(String wishId) => db.insert(
      'visitor_wishes', {'creature_id': book.byId[wishId]!.friend, 'wish_id': wishId, 'arrived_at': clock.now.millisecondsSinceEpoch});
  Future<void> stock(String recipe, int n) => db.execute('INSERT OR REPLACE INTO goods(recipe_id, amount) VALUES(?, ?)', [recipe, n]);
  Future<int> amount(String recipe) async =>
      first(await db.rawQuery('SELECT amount FROM goods WHERE recipe_id = ?', [recipe])) ?? 0;
  Future<int> affinity(String id) async =>
      first(await db.rawQuery('SELECT affinity FROM creature_bonds WHERE creature = ?', [id])) ?? 0;
  Future<List<Map<String, Object?>>> cards() => db.query('letters', where: 'kind = ?', whereArgs: [MailKind.thanks.name]);
  Future<List<Map<String, Object?>>> rows() => db.query('visitor_wishes', orderBy: 'id');

  test('30 wishes, three per friend, each matching its postcard', () {
    expect(book.all, hasLength(30));
    expect(book.byId, hasLength(30));
    for (final w in book.all) {
      expect(thanksCards[w.card].from, w.friend, reason: w.id);
      expect(thanksCards[w.card].wish, w.kind, reason: w.id);
    }
    expect({for (final w in book.all) w.friend}, friendSpecs.keys.toSet());
    final categories = {for (final d in catalog.defs) d.category};
    for (final w in book.all) {
      expect(categories.containsAll(w.places), isTrue, reason: w.id);
    }
  });

  group('rules', () {
    setUp(open);
    tearDown(shut);

    test('one new friend after each quiet spell, never more than two', () async {
      expect(await repo.arrive(), hasLength(1));
      expect(await repo.arrive(), hasLength(1));
      clock.now = clock.now.add(const Duration(hours: 4));
      final two = await repo.arrive();
      expect(two, hasLength(2));
      expect(two.first.wish.friend, isNot(two.last.wish.friend));
      clock.now = clock.now.add(const Duration(days: 30));
      expect(await repo.arrive(), hasLength(2));
    });

    test('the quiet spell also follows a granted wish', () async {
      final id = await wait('lumia_sit');
      clock.now = clock.now.add(const Duration(days: 2));
      expect(await repo.grant(id), isNotNull);
      expect(await repo.arrive(), isEmpty);
      clock.now = clock.now.add(const Duration(hours: 4));
      expect(await repo.arrive(), hasLength(1));
    });

    test('a year later, or with the clock turned back, the wish is unchanged', () async {
      await repo.arrive();
      final before = (await rows()).first;
      for (final t in [clock.now.add(const Duration(days: 365)), clock.now.subtract(const Duration(days: 365))]) {
        clock.now = t;
        await repo.arrive();
        expect((await rows()).first, before);
        expect((await repo.waiting()).first.ready, isTrue);
      }
    });

    test('only wishes that can be granted now', () async {
      // an empty island and empty shelves: no treats, no walks
      for (var i = 0; i < 40; i++) {
        final got = await repo.arrive();
        expect([WishKind.sit, WishKind.play, WishKind.photo], contains(got.last.wish.kind));
        await db.delete('visitor_wishes');
      }
    });

    test('a walk leads to a fitting building', () async {
      final now = clock.now.millisecondsSinceEpoch;
      final id = await db.insert('island_placements', {
        'building_def_id': 'water_wheel', 'grid_x': 20, 'grid_y': 20, 'is_flipped': 0, 'placed_at': now, //
        'level': 1, 'last_collected_at': now, 'theme_series': catalog['water_wheel']!.series,
      });
      await wait('chichiro_walk');
      await wait('puffy_walk');
      final got = await repo.waiting();
      expect(got.first.placementId, id);
      expect(got.first.ready, isTrue);
      expect(got.last.ready, isFalse);
    });

    test('換一個 costs nothing and changes the wish', () async {
      await stock('cloud_candy', 3);
      final id = await wait('noah_sit');
      expect(await repo.swap(id), isTrue);
      final now = (await repo.waiting()).single;
      expect(now.id, id);
      expect(now.wish.id, isNot('noah_sit'));
      expect(now.wish.friend, 'noah');
      expect(await amount('cloud_candy'), 3);
      expect(await affinity('noah'), 0);
      expect(await cards(), isEmpty);
    });

    test('a treat, friendship and an opened postcard go together', () async {
      await stock('cloud_candy', 2);
      final id = await wait('lumia_treat');
      final card = await repo.grant(id, recipeId: 'cloud_candy');
      expect(card, same(thanksCards[0]));
      expect(await amount('cloud_candy'), 1);
      expect(await affinity('lumia'), 2);
      expect((await cards()).single['opened_at'], isNotNull);
      expect((await eco.load()).newLetters, 0);
      // a second tap does nothing
      expect(await repo.grant(id, recipeId: 'cloud_candy'), isNull);
      expect(await amount('cloud_candy'), 1);
      expect(await affinity('lumia'), 2);
    });

    test('a failure part way leaves everything as it was', () async {
      await stock('cloud_candy', 1);
      final id = await wait('lumia_treat');
      await db.execute("CREATE TRIGGER boom BEFORE INSERT ON letters BEGIN SELECT RAISE(ABORT, 'boom'); END");
      await expectLater(repo.grant(id, recipeId: 'cloud_candy'), throwsA(isA<DatabaseException>()));
      expect(await amount('cloud_candy'), 1);
      expect(await affinity('lumia'), 0);
      expect((await rows()).single['granted_at'], isNull);
    });

    test('a treat that is gone grants nothing', () async {
      final id = await wait('lumia_treat');
      await expectLater(repo.grant(id, recipeId: 'cloud_candy'), throwsA(isA<IslandError>()));
      expect((await rows()).single['granted_at'], isNull);
      expect(await affinity('lumia'), 0);
    });
  });

  group('screens', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> tap(WidgetTester tester, Key key) async {
      await tester.ensureVisible(find.byKey(key));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(key));
      await settle(tester);
    }

    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3), disableAnimations: true), child: child!),
        home: home,
      ));
      await settle(tester);
    }

    Widget opener({Future<bool> Function()? onPlay}) => Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              key: const Key('open'),
              onPressed: () => showWishSheet(c, repo: repo, onPlay: onPlay),
              child: const Text('open'),
            ),
          ),
        );

    testWidgets('choose a treat, then the postcard opens', (tester) async {
      late int id;
      await tester.runAsync(() async {
        await open();
        await stock('cloud_candy', 1);
        id = await wait('lumia_treat');
        await wait('doris_photo');
      });
      await pump(tester, opener());
      await tap(tester, const Key('open'));
      await tap(tester, Key('wish-go-$id'));
      await tap(tester, const Key('treat-cloud_candy'));
      expect(find.byKey(const Key('thanks-card')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, const Key('thanks-close'));
      await tester.runAsync(() async => expect(await amount('cloud_candy'), 0));
      await tester.runAsync(shut);
    });

    testWidgets('a game that was not played leaves the wish waiting', (tester) async {
      late int id;
      var played = false;
      await tester.runAsync(() async {
        await open();
        id = await wait('milulu_play');
      });
      await pump(tester, opener(onPlay: () async => played));
      await tap(tester, const Key('open'));
      await tap(tester, Key('wish-go-$id'));
      expect(find.byKey(const Key('thanks-card')), findsNothing);
      played = true;
      await tap(tester, const Key('open'));
      await tap(tester, Key('wish-go-$id'));
      expect(find.byKey(const Key('thanks-card')), findsOneWidget);
      await tester.runAsync(shut);
    });

    testWidgets('the mailbox keeps the postcards', (tester) async {
      late IslandLife life;
      await tester.runAsync(() async {
        await open();
        await repo.grant(await wait('vera_photo'));
        life = IslandLife(eco, await testPrefs());
        await life.refresh();
      });
      await pump(tester, MailboxScreen(life: life));
      await tester.tap(find.textContaining('收藏'));
      await settle(tester);
      expect(find.text('感謝明信片 1'), findsOneWidget);
      await tester.tap(find.text('插圖到了'));
      await settle(tester);
      expect(find.byKey(const Key('thanks-card')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(shut);
    });
  });
}
