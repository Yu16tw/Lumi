import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/first_loop.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/starter.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/workshop.dart';
import 'package:lumi/widgets/fx.dart';

import 'island_extras_test.dart' show app, k, phone, shows, until;
import 'management_screens.dart';
import 'support.dart';

void main() {
  group('first round of play', () {
    late TestEnv env;
    setUp(() async => env = await TestEnv.create());
    tearDown(() => env.dispose());

    test('a new game gets from harvest to placing within 90 seconds', () async {
      final db = await env.open(kDbVersion), clock = Clock(DateTime(2026, 12, 23, 10));
      final island = IslandRepo(db, catalog, clock: clock.call), eco = EconomyRepo(db, catalog, clock: clock.call);
      final start = clock.now;
      expect(await StarterLayout.applyIfNew(island), isTrue);
      await eco.arrive();
      var s = await eco.load();
      expect(s.first, FirstStep.harvest);
      expect(s.orders.first.wants, {kFirstRecipe: 1}, reason: 'the order for the first candy is on top');
      expect(s.orders.where((o) => o.kind == OrderKind.normal), hasLength(orderSlots(1)));

      await eco.claimWelcome();
      final house = (await island.load()).placements.singleWhere((p) => p.defId == 'cream_cloud_house');
      expect((await eco.collect(house.id))[Res.cloud], greaterThan(0), reason: 'ready at once');
      expect((await eco.load()).first, FirstStep.craft);

      await eco.craft(kFirstRecipe);
      s = await eco.load();
      expect(s.first, FirstStep.making);
      expect(s.jobs.single.readyAt - s.jobs.single.startedAt, 10000);
      clock.now = clock.now.add(const Duration(seconds: 10));
      expect(await eco.finishJobs(), {kFirstRecipe: 1});
      expect((await eco.load()).first, FirstStep.deliver);

      await eco.deliver(s.orders.first.id);
      expect((await eco.load()).first, FirstStep.place);
      await island.place('cream_cloud_house', 14, 62).catchError((Object _) async {
        final grid = await island.gridIn(db);
        final d = catalog['cream_cloud_house']!;
        for (var y = 0; y < kGrid; y++) {
          for (var x = 0; x < kGrid; x++) {
            if (grid.check(d, x, y) == PlaceProblem.none) return island.place(d.id, x, y);
          }
        }
        throw StateError('no room');
      });
      await eco.firstPlaced();
      expect((await eco.load()).first, FirstStep.done);
      expect(clock.now.difference(start), lessThan(const Duration(seconds: 90)));

      // only the very first candy is quick
      await eco.craft(kFirstRecipe);
      final job = (await eco.load()).jobs.single;
      expect(job.readyAt - job.startedAt, 10 * 60000);
      await db.close();
    });

    test('trading the first candy for starlight leads back to making one', () async {
      final db = await env.open(kDbVersion), clock = Clock(DateTime(2026, 12, 23, 10));
      final island = IslandRepo(db, catalog, clock: clock.call), eco = EconomyRepo(db, catalog, clock: clock.call);
      await StarterLayout.applyIfNew(island);
      await eco.claimWelcome();
      await eco.craft(kFirstRecipe);
      clock.now = clock.now.add(const Duration(seconds: 10));
      await eco.finishJobs();
      await eco.exchange({kFirstRecipe: 1});
      expect((await eco.load()).first, FirstStep.craft);
      await db.close();
    });

    test('an island from before never takes part, not even with the new square', () async {
      final db = await env.open(kDbVersion), clock = Clock(DateTime(2026, 12, 23, 10));
      final island = IslandRepo(db, catalog, clock: clock.call), eco = EconomyRepo(db, catalog, clock: clock.call);
      await db.update('island_state', {'starter_layout_applied': kStarterNever});
      expect(await StarterLayout.applyIfNew(island), isFalse);
      await StarterLayout.apply(island); // the button an old, empty island offers
      await eco.arrive();
      expect((await eco.load()).first, FirstStep.none);
      await eco.claimWelcome();
      await eco.craft(kFirstRecipe);
      final job = (await eco.load()).jobs.single;
      expect(job.readyAt - job.startedAt, 10 * 60000);
      await db.close();
    });

    test('the map starts folded away for new players; a stored choice stays', () async {
      expect((await testPrefs()).minimapOpen, isFalse);
      expect((await testPrefs({'prefs_version': 4, 'minimap_open': true})).minimapOpen, isTrue);
    });
  });

  testWidgets('the whole round on screen, with only the needed buttons', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester, tour: 0, empty: true);
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: 1.3));
    await until(tester, () => shows('island-surface'), 'the island opens');
    final game = (tester.state(find.byType(IslandScreen)) as dynamic).gameForTest as IslandGame;
    expect(game.inOpening, isTrue);
    expect(shows('open-more'), isFalse);
    await tester.tap(k('island-surface'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(game.inOpening, isFalse, reason: 'a tap ends the opening shot');
    expect(game.zoom, closeTo(kOpeningZoom, 1e-6));

    Future<void> tap(String key) async {
      await until(tester, () => shows(key), key);
      await tester.ensureVisible(k(key));
      await tester.tap(k(key));
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tap('tour-claim');
    await until(tester, () => shows('loop-1'), 'harvest step');
    for (final gone in ['open-more', 'open-mailbox', 'harvest-all', 'open-workshop', 'open-orders', 'open-handbook', 'minimap-open', 'build-toggle']) {
      expect(shows(gone), isFalse, reason: gone);
    }
    await tap('loop-harvest');
    await until(tester, () => shows('loop-2'), 'craft step');
    expect(shows('open-workshop'), isTrue);
    await tap('loop-workshop');
    await tap('craft-cloud_candy');
    await tester.drag(k('workshop-list'), const Offset(0, 1200));
    await tester.pump(const Duration(milliseconds: 600));
    await until(tester, () => find.textContaining(RegExp(r'^再 \d+ 秒$')).evaluate().isNotEmpty, 'ten seconds, counted down');
    w.clock.now = w.clock.now.add(const Duration(seconds: 11));
    await until(tester, () => tester.widget<FilledButton>(k('finish-jobs')).onPressed != null, 'ready after ten seconds');
    await tap('finish-jobs');
    await until(tester, () => find.text('按露米婭訂單上的「交付」').evaluate().isNotEmpty || find.text('切到「學院訂單板」，交給露米婭').evaluate().isNotEmpty, 'hand in');
    await tester.tap(find.text('學院訂單板'));
    await tester.pump(const Duration(milliseconds: 400));
    final order = (await tester.runAsync(() => w.eco.load()))!.orders.first;
    await tap('deliver-${order.id}');
    await until(tester, () => shows('celebration'), 'a little celebration');
    Navigator.of(tester.element(find.byType(WorkshopScreen))).pop();
    await tester.pump(const Duration(seconds: 2));
    await tap('loop-place');
    await tap('confirm-place');
    await until(tester, () => Services.store.prefs.tourStep == Prefs.tourDone, 'done');
    await until(tester, () => shows('open-more') && shows('harvest-all'), 'everything is back');
    expect((await tester.runAsync(() => w.eco.load()))!.first, FirstStep.done);
    await w.close(tester);
  });

  group('fewer moving things', () {
    for (final calm in [false, true]) {
      testWidgets('celebration and numbers (calm: $calm)', (tester) async {
        late BuildContext context;
        await tester.pumpWidget(app(
          Builder(builder: (c) {
            context = c;
            return Scaffold(body: RollingNumber(120, from: 0, builder: (v) => Text('n$v')));
          }),
          calm: calm,
        ));
        expect(find.text(calm ? 'n120' : 'n0'), findsOneWidget);
        celebrate(context, title: '交單完成');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(shows('celebration'), isTrue, reason: 'the words are always there');
        expect(shows('halo-burst'), !calm);
        await tester.pumpAndSettle();
        expect(find.text('n120'), findsOneWidget);
        expect(shows('celebration'), isFalse, reason: 'leaves by itself');
      });
    }

    testWidgets('the opening shot is skipped altogether', (tester) async {
      phone(tester);
      final w = World();
      await w.open(tester, tour: 0, empty: true);
      await tester.runAsync(() => Services.store.prefs.sp.setBool('reduced_motion', true));
      await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), calm: true));
      await until(tester, () => shows('tour-0'), 'straight to the guide');
      final game = (tester.state(find.byType(IslandScreen)) as dynamic).gameForTest as IslandGame;
      expect(game.inOpening, isFalse);
      expect(game.zoom, closeTo(kOpeningZoom, 1e-6));
      await w.close(tester);
    });
  });
}
