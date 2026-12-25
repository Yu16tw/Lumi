// The little market: everything is there all year at one price, a purchase
// takes payment and hands over in one transaction, and only once.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cozy/items.dart';
import 'package:lumi/core/cozy/market.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/repo.dart' show NotEnough;
import 'package:lumi/core/island.dart';
import 'package:lumi/core/note_book.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/market.dart';
import 'package:lumi/widgets/study.dart';
import 'package:sqflite/sqflite.dart';

import 'support.dart';

bool allSounds(String _) => true;

Future<void> give(Database db, int stars) => db.transaction((t) => IslandRepo.earn(t, stars));
Future<int> stars(Database db) => IslandRepo.starlightOf(db);
Future<int> goodsOf(Database db, String id) async =>
    Sqflite.firstIntValue(await db.query('goods', columns: ['amount'], where: 'recipe_id = ?', whereArgs: [id])) ?? 0;
Future<int> count(Database db, String table) async => Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $table'))!;

void main() {
  test('every day of the year shows the same shelf, without hair clips yet', () {
    final shelf = marketShelf(hasSound: allSounds);
    final papers = cozyItems.where((i) => i.kind == CozyKind.paper && notePapers.containsKey(i.id)).length;
    expect(shelf, hasLength(12 + 14 + papers));
    expect(shelf.where((i) => i.kind == CozyKind.headwear), isEmpty);
    final seen = <String>{};
    for (var d = 0; d < 366; d++) {
      final window = marketWindow(DateTime(2027, 1, 1 + d, 23, 30), shelf);
      expect(window, hasLength(kWindowSize));
      expect({for (final i in window) i.id}, hasLength(kWindowSize));
      seen.addAll([for (final i in window) i.id]);
    }
    expect(seen, {for (final i in shelf) i.id}, reason: 'everything gets its turn in the window');
    // one window for a whole week, Monday to Sunday
    expect(marketWindow(DateTime(2026, 12, 21), shelf), marketWindow(DateTime(2026, 12, 27, 23, 59), shelf));
    expect(marketWindow(DateTime(2026, 12, 28), shelf), isNot(marketWindow(DateTime(2026, 12, 27), shelf)));
  });

  test('a sheet is only sold with its sound in the build', () {
    expect(marketShelf(hasSound: (_) => false).where((i) => i.kind == CozyKind.sheet), isEmpty);
    final one = marketShelf(hasSound: (s) => s == 'motif_noah').where((i) => i.kind == CozyKind.sheet);
    expect([for (final i in one) i.id], ['sheet_noah']);
  });

  group('buying', () {
    late TestEnv env;
    late Database db;
    final now = DateTime(2026, 12, 25, 10);

    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });

    test('every shelf item can be had on any date for its full price', () async {
      final shelf = marketShelf(hasSound: allSounds);
      await give(db, shelf.fold(0, (s, i) => s + i.starlight));
      for (var n = 0; n < shelf.length; n++) {
        expect(await buyMarketItem(db, shelf[n], withGoods: false, now: DateTime(2027, 1 + n % 12, 15)), isTrue);
      }
      expect(await stars(db), 0);
      expect((await loadMarket(db)).owned, {for (final i in shelf) i.id});
      expect(await count(db, 'cozy_trinkets'), 12);
    });

    test('two quick taps charge once', () async {
      await give(db, 1000);
      final item = cozyItem('trinket_airship')!;
      final both = await Future.wait([
        buyMarketItem(db, item, withGoods: false, now: now),
        buyMarketItem(db, item, withGoods: false, now: now),
      ]);
      expect(both, unorderedEquals([true, false]));
      expect(await stars(db), 720);
      expect(await count(db, 'cozy_trinkets'), 1);
    });

    test('not enough changes nothing', () async {
      await give(db, 279);
      final item = cozyItem('trinket_airship')!;
      await expectLater(buyMarketItem(db, item, withGoods: false, now: now), throwsA(isA<NotEnough>()));
      await expectLater(buyMarketItem(db, item, withGoods: true, now: now), throwsA(isA<NotEnough>()));
      expect(await stars(db), 279);
      expect(await count(db, 'cozy_trinkets'), 0);
    });

    test('goods that an open order asks for are kept', () async {
      final item = cozyItem('sheet_lumia')!; // six cloud candies
      await db.insert('goods', {'recipe_id': 'cloud_candy', 'amount': 8});
      await db.insert('academy_orders',
          {'kind': 'normal', 'customer': 'lumia', 'wants_json': '{"cloud_candy":3}', 'starlight': 10, 'xp': 1, 'created_at': 1});
      await expectLater(buyMarketItem(db, item, withGoods: true, now: now), throwsA(isA<NotEnough>()));
      expect(await goodsOf(db, 'cloud_candy'), 8);

      await db.update('goods', {'amount': 9});
      expect(await buyMarketItem(db, item, withGoods: true, now: now), isTrue);
      expect(await goodsOf(db, 'cloud_candy'), 3);
      expect((await db.query('cozy_unlocks')).single, {'item_id': 'sheet_lumia', 'kind': 'sheet', 'obtained_at': now.millisecondsSinceEpoch});
    });

    test('a failed hand-over gives the payment back', () async {
      await give(db, 1000);
      await db.execute("CREATE TRIGGER t BEFORE INSERT ON cozy_trinkets BEGIN SELECT RAISE(ABORT, 'no'); END");
      await expectLater(buyMarketItem(db, cozyItem('trinket_airship')!, withGoods: false, now: now), throwsA(isA<DatabaseException>()));
      expect(await stars(db), 1000);
    });
  });

  group('screen', () {
    late TestEnv env;

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> open(WidgetTester tester, {int balance = 0}) async {
      tester.view.physicalSize = const Size(360, 640) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        env = await TestEnv.create();
        final store = makeStore(await env.open(kDbVersion), await testPrefs(), FakeBackend(), Clock(DateTime(2026, 12, 25, 10)));
        await store.load();
        Services.store = store;
        await give(store.db, balance);
      });
      await tester.pumpWidget(MaterialApp(
        theme: studyTheme(),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!),
        home: const MarketScreen(hasSound: allSounds),
      ));
      await settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await Services.store.db.close();
        await env.dispose();
      });
    }

    Future<void> tap(WidgetTester tester, Key key) async {
      await tester.ensureVisible(find.byKey(key));
      await tester.pump();
      await tester.tap(find.byKey(key));
      await settle(tester);
    }

    testWidgets('buying shows 收藏了 and takes the price once', (tester) async {
      await open(tester, balance: 1000);
      await tap(tester, const Key('market-tab-trinket'));
      await tap(tester, const Key('stars-trinket_airship'));
      await tap(tester, const Key('market-yes'));
      expect(find.byKey(const Key('stars-trinket_airship')), findsNothing);
      expect(find.text('收藏了'), findsOneWidget);
      expect(await tester.runAsync(() => stars(Services.store.db)), 720);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('without enough it only says how to get there, in calm colours', (tester) async {
      await open(tester);
      await tap(tester, const Key('market-tab-trinket'));
      await tap(tester, const Key('stars-trinket_airship'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('再攢 280 星光'), findsOneWidget);
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor, isNot(anyOf(Wood.rose, Wood.danger)));
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  });
}
