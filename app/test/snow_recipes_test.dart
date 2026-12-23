// 雪絨熱可可 and 雪燈 can be learned on any day of the year: by switching the
// snow look on, or with the cocoa stand. The festival itself stays as it was.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/festival_repo.dart';
import 'package:lumi/core/economy/live.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart' show OrderKind;
import 'package:lumi/core/festival.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/look.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/settings.dart';
import 'package:sqflite/sqflite.dart';

import 'island_extras_test.dart' show app, gameOf, k, phone, shows, until;
import 'management_screens.dart' show World, catalog, catalogJson, openFromMore;
import 'support.dart';

const _both = {'velvet_cocoa', 'snow_lantern'};
final _august = DateTime(2026, 8, 15, 10);

void main() {
  group('in the database, in August', () {
    late TestEnv env;
    late Database db;
    late Clock clock;
    late EconomyRepo eco;

    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
      clock = Clock(_august);
      await IslandRepo(db, catalog, clock: clock.call).load();
      eco = EconomyRepo(db, catalog, clock: clock.call);
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });

    Future<Set<String>> learned() async => (await eco.load()).learned;
    Future<int> count(String table) async => (await db.query(table)).length;

    test('the look teaches both once, without a festival visit or its orders', () async {
      expect(festivalAt(_august), isNull);
      await expectLater(eco.craft('velvet_cocoa'), throwsA(isA<IslandError>()));
      expect({for (final r in await eco.learnSnow()) r.id}, _both);
      final before = await db.query('festival_recipes', orderBy: 'recipe_id');
      clock.now = clock.now.add(const Duration(days: 3));
      expect(await eco.learnSnow(), isEmpty);
      expect(await db.query('festival_recipes', orderBy: 'recipe_id'), before, reason: 'the first day is kept');
      expect(await learned(), _both);
      expect(await count('festival_log'), 0);
      expect((await eco.load()).orders.where((o) => o.kind == OrderKind.festival), isEmpty);
      await db.execute("INSERT OR REPLACE INTO resources(key, amount) VALUES('dew', 9), ('cloud', 9)");
      await eco.craft('velvet_cocoa');
      expect((await eco.load()).jobs.single.recipe, 'velvet_cocoa');
    });

    test('whoever knows one of them learns only the other', () async {
      await db.insert('festival_recipes', {'recipe_id': 'snow_lantern', 'learned_at': 5});
      expect([for (final r in await eco.learnSnow()) r.id], ['velvet_cocoa']);
      expect((await db.query('festival_recipes', where: "recipe_id = 'snow_lantern'")).single['learned_at'], 5);
    });

    test('snow that was already on before the update teaches at the next visit, festivals off or not', () async {
      final prefs = await testPrefs();
      await prefs.setFestivalOn(false);
      final life = IslandLife(eco, prefs);
      await life.arrive();
      expect(life.snap.learned, isEmpty);
      await prefs.setIslandLook(IslandLook.snowyChristmas);
      await life.arrive();
      expect(life.snap.learned, _both);
      expect(await count('festival_log'), 0);
      await prefs.setIslandLook(IslandLook.none);
      await life.arrive();
      expect(life.snap.learned, _both, reason: 'kept when the snow is put away');
    });

    test('the winter festival after it still gives its visit and orders', () async {
      await eco.learnSnow();
      clock.now = DateTime(2026, 12, 20, 10);
      await eco.arrive();
      expect(await learned(), _both);
      expect(await count('festival_log'), 1);
      expect((await eco.load()).orders.where((o) => o.kind == OrderKind.festival), hasLength(kFestivalOrdersOpen));
    });

    test('buying the cocoa stand teaches both; another building or a refused purchase does not', () async {
      const stand = BuildingDef(id: kCocoaStand, nameZh: '熱可可小舖', category: 'rest', w: 2, h: 2, cost: 285);
      final shop = IslandRepo(db, BuildingCatalog([...catalog.defs, stand]), clock: clock.call);
      final other = catalog.defs.firstWhere((d) => d.w == 1 && !d.isZoneReward);
      Future<int> owned() async =>
          Sqflite.firstIntValue(await db.rawQuery('SELECT owned_count FROM island_inventory WHERE building_def_id = ?', [kCocoaStand])) ?? 0;

      await db.transaction((t) => IslandRepo.earn(t, 1000));
      await shop.buy(other.id);
      expect(await learned(), isEmpty);
      // a failure while learning takes the whole purchase back
      await db.execute("CREATE TRIGGER no_learning BEFORE INSERT ON festival_recipes BEGIN SELECT RAISE(ABORT, 'no'); END");
      await expectLater(shop.buy(kCocoaStand), throwsA(isA<DatabaseException>()));
      expect(await owned(), 0);
      await db.execute('DROP TRIGGER no_learning');
      await shop.buy(kCocoaStand);
      expect(await owned(), 1);
      expect(await learned(), _both);
      await shop.buy(kCocoaStand);
      expect(await learned(), _both);
    });
  });

  testWidgets('on the island in August: snow on, both learned and told', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester, at: _august);
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: 1.3, calm: true));
    await until(tester, () => shows('open-more'), 'the island opens');
    await openFromMore(tester, 'toggle-look');
    await until(tester, () => gameOf(tester).snowy, 'it snows');
    await until(tester, () => find.textContaining('學會了「雪絨熱可可」和「雪燈」').evaluate().isNotEmpty, 'the words about it');
    expect((await tester.runAsync(w.eco.load))!.learned, _both);
    await w.close(tester);
  });

  testWidgets('the switch in the settings teaches them too', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester, at: _august);
    await tester.pumpWidget(app(const SettingsScreen(), text: 1.3, calm: true));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(k('snowy-look'), 300, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(k('snowy-look'));
    await until(tester, () => Services.store.prefs.islandLook == IslandLook.snowyChristmas, 'switched on');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    expect((await tester.runAsync(w.eco.load))!.learned, _both);
    await w.close(tester);
  });
}
