// Part of ui_smoke_test.dart. v1.4.0 management screens at 360 x 760 dp with real data: island bar and
// shortcuts, building drawer, workshop, order board, mailbox, codex stories.
// A layout overflow or an exception in any of them fails the test.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/audio_service.dart';
import 'package:lumi/core/cues.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/live.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/lore.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/data.dart';
import 'package:lumi/screens/codex.dart';
import 'package:lumi/screens/detail.dart';
import 'package:lumi/screens/friend_story.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/mailbox.dart';
import 'package:lumi/screens/workshop.dart';

import 'support.dart';

final catalogJson = File('assets/world/buildings_catalog.json').readAsStringSync();
final catalog = BuildingCatalog.parse(catalogJson);
final lore = Lore.parse(File(kLoreAsset).readAsStringSync());

class _Silent implements AudioBackend {
  final played = <String>[];
  @override
  Future<void> playOnce(String asset, double volume) async => played.add(asset.split('/').last.split('.').first);
  @override
  Future<void> startLoop(String lane, String asset, double volume, {bool held = false}) async {}
  @override
  Future<void> releaseLoops(List<String> lanes) async {}
  @override
  Future<Duration?> loopPosition(String lane) async => null;
  @override
  Future<void> seekLoop(String lane, Duration to) async {}
  @override
  Future<void> playMotif(String asset, double volume) async {}
  @override
  Future<void> stopMotif() async {}
  @override
  Future<void> setLoopVolume(String lane, double volume) async {}
  @override
  Future<void> stopLoop(String lane) async {}
  @override
  Future<void> pauseLoops() async {}
  @override
  Future<void> resumeLoops() async {}
  @override
  Future<void> dispose() async {}
}

/// An island with a house, a garden, a lamp next to them, plenty of materials
/// and some waiting time behind it.
class World {
  late TestEnv env;
  late Clock clock;
  late EconomyRepo eco;
  late IslandLife life;
  int house = 0, garden = 0, lamp = 0;
  final sounds = _Silent();

  /// [tour]: step of the island guide; finished unless a test is about it.
  Future<void> open(WidgetTester tester, {int xp = 0, DateTime? at, int tour = 4, bool empty = false}) => tester.runAsync(() async {
    env = await TestEnv.create();
    clock = Clock(at ?? DateTime(2026, 12, 22, 10));
    final prefs = await testPrefs({'nickname': '小米', 'tour_step': tour});
    final store = makeStore(await env.open(kDbVersion), prefs, FakeBackend(), clock);
    await store.load();
    Services.store = store;
    Services.notif = AndroidNotifBackend();
    Services.backupDir = '${env.dir.path}/backups';
    final audio = AudioService(prefs, sounds);
    await audio.init(
      bundled: {for (final c in Cue.values) ...['ui', 'island', 'creatures'].map((d) => 'assets/audio/$d/${c.sound}.ogg')},
    );
    Services.audio = audio;
    final db = store.db;
    if (!empty) await openAround24(db);
    final repo = IslandRepo(db, catalog, clock: clock.call);
    await repo.load();
    eco = EconomyRepo(db, catalog, clock: clock.call);
    Future<int> put(String id, int x, int y) async {
      await db.execute('INSERT OR REPLACE INTO island_inventory(building_def_id, owned_count, unlocked_at) VALUES(?, 1, 0)', [id]);
      return (await repo.place(id, x, y)).id;
    }

    if (empty) {
      life = IslandLife(eco, prefs);
      return;
    }
    final gardenDef = catalog.defs.firstWhere((d) => d.category == 'garden' && d.w == 2);
    house = await put('cream_cloud_house', 20, 20);
    garden = await put(gardenDef.id, 23, 20);
    lamp = await put(catalog.defs.firstWhere((d) => d.category == 'lighting' && d.w == 1).id, 20, 23);
    for (final (k, n) in [('dew', 40), ('cloud', 40), ('shard', 30)]) {
      await db.execute('INSERT OR REPLACE INTO resources(key, amount) VALUES(?, ?)', [k, n]);
    }
    await db.execute("INSERT OR REPLACE INTO economy_state(key, value) VALUES('xp', ?)", [xp]);
    await eco.arrive();
    clock.now = clock.now.add(const Duration(hours: 5));
    await eco.arrive();
    life = IslandLife(eco, prefs);
    await life.refresh();
  });

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    await tester.runAsync(() async {
      Services.audio = null;
      // leaving the island saves the camera; a transaction queues behind it
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await Services.store.db.transaction((t) async {});
      await Services.store.db.close();
      await env.dispose();
    });
  }
}

void managementScreens() {
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester, [int n = 2]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// Waits for the database and the screen, however busy the machine is.
  Future<void> until(WidgetTester tester, bool Function() ok, String what) async {
    for (var i = 0; i < 200 && !ok(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(ok(), isTrue, reason: what);
    await tester.pump(const Duration(milliseconds: 300));
  }

  bool shows(Finder f) => f.evaluate().isNotEmpty;
  String? textOf(WidgetTester tester, String key) {
    final f = find.byKey(Key(key));
    return shows(f) ? tester.widget<Text>(f).data : null;
  }

  for (final text in const [1.3, 1.95]) {
    testWidgets('the island map leads to the cloud atlas, text x$text', (tester) async {
      phone(tester);
      final w = World();
      await w.open(tester);
      await tester.pumpWidget(MaterialApp(
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
          home: IslandScreen(catalogJson: catalogJson)));
      await until(tester, () => shows(find.byKey(const Key('minimap-atlas'))) || shows(find.byKey(const Key('open-more'))), 'the island opens');
      await settle(tester);
      if (!shows(find.byKey(const Key('minimap-atlas')))) {
        await openFromMore(tester, 'toggle-minimap');
        await settle(tester, 1);
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('minimap-atlas')));
      await until(tester, () => shows(find.byKey(const Key('atlas-count'))), 'the atlas opens');
      // the four squares the island of this test began with
      expect(textOf(tester, 'atlas-count'), '已點亮 4 / 26 頁');
      expect(tester.takeException(), isNull);
      await w.close(tester);
    });
  }

  testWidgets('island bar, harvest circle and building drawer', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester, xp: xpForLevel(5));
    await tester.pumpWidget(MaterialApp(home: IslandScreen(catalogJson: catalogJson)));
    await until(tester, () => shows(find.byKey(const Key('star-basket'))) && shows(find.byKey(const Key('open-more'))), 'the island opens');
    await settle(tester);

    // nothing but the bar, the book, build and more; the level is in the drawer
    expect(find.byKey(const Key('academy-level')), findsNothing);
    await tester.tap(find.byKey(const Key('open-more')));
    await settle(tester);
    expect(find.byKey(const Key('academy-level')), findsOneWidget);
    expect(find.text('學院 Lv.5'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    for (final k in ['starlight', 'res-dew', 'res-cloud', 'res-shard']) {
      expect(find.byKey(Key(k)), findsOneWidget);
    }

    // one tap on the circle brings everything in
    int stock(Res r) => w.life.snap.stock[r];
    final before = stock(Res.cloud);
    expect(w.life.ready.keys, containsAll([w.house, w.garden]));
    await tester.tap(find.byKey(const Key('star-basket')));
    await until(tester, () => w.sounds.played.contains(Cue.harvest.sound), 'the circle collects');
    await tester.runAsync(w.life.refresh);
    expect(stock(Res.cloud), greaterThan(before));
    expect(w.life.ready, isEmpty);
    expect(w.sounds.played, contains(Cue.harvest.sound));

    final screen = tester.state(find.byType(IslandScreen)) as dynamic;
    // ignore: avoid_dynamic_calls
    void open(int id) => screen.openBuilding(id);

    // let the harvest toast leave; it lies over the bottom of the drawer
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    open(w.house);
    await settle(tester);
    expect(find.byKey(const Key('building-drawer')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('building-level'))).data, 'Lv.1');
    Future<void> tapInDrawer(String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await settle(tester, 1);
      await tester.tap(find.byKey(Key(key)));
      await settle(tester);
    }

    await tapInDrawer('drawer-more');
    expect(tester.widget<Text>(find.byKey(const Key('aura-percent'))).data, '+10%', reason: 'one lamp in range');
    final cost = upgradeCost(catalog['cream_cloud_house']!, 1)!;
    expect(tester.widget<Text>(find.byKey(const Key('upgrade-cost'))).data, '${stock(Res.shard)}/$cost'); // the basket brought finds too
    await tester.ensureVisible(find.byKey(const Key('upgrade')));
    await tester.tap(find.byKey(const Key('upgrade')));
    await until(tester, () => textOf(tester, 'building-level') == 'Lv.2', 'the upgrade shows');
    expect(w.sounds.played, contains(Cue.upgrade.sound));

    // Nimo looks after the cloud homes, so keeping one also puts it to work
    await tapInDrawer('keeper-invite');
    await tapInDrawer('keeper-nimo');
    await until(tester, () => textOf(tester, 'keeper-line')!.startsWith('妮夢在顧店'), 'Nimo is at work');
    await tester.runAsync(w.life.refresh);
    expect(w.life.crew.has('nimo'), isTrue);

    // every kind of building has a drawer that fits
    open(w.lamp);
    await settle(tester);
    expect(find.byKey(const Key('keeper-invite')), findsOneWidget);
    await tapInDrawer('drawer-more');
    expect(find.textContaining('座建築產得更多'), findsOneWidget);
    open(w.garden);
    await settle(tester);
    expect(find.byKey(const Key('drawer-more')), findsOneWidget);
    await tester.tap(find.byTooltip('關閉'));
    await settle(tester);
    expect(find.byKey(const Key('open-more')), findsOneWidget);
    await w.close(tester);
  });

  testWidgets('a young academy explains the locked harvest circle', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.pumpWidget(MaterialApp(home: IslandScreen(catalogJson: catalogJson)));
    await until(tester, () => shows(find.byKey(const Key('star-basket'))) && shows(find.byKey(const Key('open-more'))), 'the island opens');
    await settle(tester);
    // a young academy still gathers finds; the buildings wait for the circle
    await openFromMore(tester, 'harvest-all');
    await until(tester, () => w.sounds.played.contains(Cue.harvest.sound) || shows(find.textContaining('就會學會')), 'the basket answers');
    await tester.runAsync(w.life.refresh);
    expect(w.life.ready, isNotEmpty, reason: 'nothing is lost, single buildings still work');
    expect(w.life.snap.finds, isEmpty);
    await w.close(tester);
  });

  testWidgets('workshop: craft, wait, collect; order board: deliver', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester, xp: xpForLevel(12));
    // an urgent order that the test can fill
    await tester.runAsync(() async {
      await Services.store.db.insert('academy_orders', {
        'kind': 'urgent', 'customer': 'milulu', 'wants_json': '{"cloud_candy":1}', 'starlight': 90, 'xp': 5, 'created_at': 1, //
      });
      await w.life.refresh();
    });
    await tester.pumpWidget(MaterialApp(home: WorkshopScreen(life: w.life)));
    await settle(tester, 3);
    expect(find.text('魔法工坊'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('slots'))).data, '生產欄位 0/3');
    final list = find.descendant(of: find.byKey(const Key('workshop-list')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(const Key('craft-cloud_candy')), 200, scrollable: list);
    expect(tester.widget<Text>(find.byKey(const Key('craftable-cloud_candy'))).data, contains('可合成 20 份'));
    await tester.tap(find.byKey(const Key('craft-cloud_candy')));
    await until(tester, () => w.life.snap.jobs.isNotEmpty, 'the job starts');
    expect(w.life.snap.jobs, hasLength(1));
    // the whole list, locked recipes included
    await tester.scrollUntilVisible(find.byKey(const Key('recipe-glass_lantern')), 200, scrollable: list);
    expect(find.text('學院 Lv.23 會學到這個配方'), findsOneWidget);

    w.clock.now = w.clock.now.add(const Duration(minutes: 11));
    await tester.drag(list, const Offset(0, 3000));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    await tester.tap(find.byKey(const Key('finish-jobs')));
    await until(tester, () => w.life.snap.jobs.isEmpty, 'the piece is collected');
    expect(w.life.snap.goods['cloud_candy'], 1);
    expect(w.sounds.played, containsAll([Cue.craft.sound, Cue.craftDone.sound]));

    await tester.tap(find.text('學院訂單板'));
    await settle(tester, 2);
    expect(find.text('特別急件'), findsWidgets);
    expect(w.life.snap.orders.where((o) => o.kind == OrderKind.normal).length, inInclusiveRange(3, 5));
    final o = w.life.snap.orders.firstWhere((o) => o.starlight == 90);
    final stars = w.life.snap.stock[Res.starlight];
    final board = find.descendant(of: find.byKey(const Key('order-list')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(Key('deliver-${o.id}')), 200, scrollable: board);
    await tester.ensureVisible(find.byKey(Key('deliver-${o.id}')));
    await settle(tester, 1);
    await tester.tap(find.byKey(Key('deliver-${o.id}')));
    await until(tester, () => w.life.snap.orders.every((x) => x.id != o.id), 'the order is delivered');
    expect(w.life.snap.stock[Res.starlight], stars + 90);
    expect(w.life.snap.goods['cloud_candy'], 0);
    await tester.scrollUntilVisible(find.byKey(const Key('station-lumia')), 300, scrollable: board);
    await w.close(tester);
  });

  testWidgets('mailbox: letters, presents and the collection of fifty', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.runAsync(() async {
      final db = Services.store.db;
      await db.delete('letters');
      await db.insert('letters', {'kind': 'parcel', 'bundle_json': '{"dew":3,"starlight":20}', 'arrived_at': 1});
      await db.insert('letters', {'kind': 'urgent', 'bundle_json': '{}', 'arrived_at': 2});
      await db.insert('letters', {'kind': 'story', 'letter': 0, 'bundle_json': '{"starlight":12}', 'arrived_at': 3});
      await db.delete('island_gifts');
      for (final (k, e) in [('gift', null), ('event', 5), ('jackpot', null)]) {
        await db.insert('island_gifts', {'kind': k, 'creature_id': 'doris', 'bundle_json': '{"starlight":60,"dew":5,"cloud":5,"shard":3}', 'event': e, 'arrived_at': 1});
      }
      await w.life.refresh();
    });
    await tester.pumpWidget(MaterialApp(home: MailboxScreen(life: w.life, lore: lore)));
    await settle(tester, 3);
    final story = lore.letters.first;
    expect(find.text(story.title), findsOneWidget);
    expect(find.text('驚喜包裹'), findsOneWidget);
    expect(find.text('特別急件訂單'), findsOneWidget);

    final stars = w.life.snap.stock[Res.starlight];
    await tester.tap(find.text(story.title));
    await until(tester, () => shows(find.byKey(const Key('letter-dialog'))), 'the letter opens');
    expect(find.text(story.text), findsOneWidget);
    await tester.tap(find.byKey(const Key('letter-close')));
    await settle(tester);
    expect(w.life.snap.stock[Res.starlight], stars + 12);

    await tester.tap(find.textContaining('小禮'));
    await settle(tester);
    expect(find.textContaining('會唱歌的大星星'), findsOneWidget);
    final g = w.life.snap.gifts.first;
    final before = w.life.snap.gifts.length;
    await tester.tap(find.byKey(Key('gift-${g.id}')));
    await until(tester, () => w.life.snap.gifts.length < before, 'the present is unwrapped');
    expect(w.life.snap.gifts.length, before - 1);

    await tester.tap(find.textContaining('收藏'));
    await settle(tester);
    expect(find.text('收藏 1/50'), findsOneWidget);
    await tester.tap(find.byKey(const Key('kept-1')));
    await until(tester, () => shows(find.byKey(const Key('letter-dialog'))), 'the kept letter opens');
    expect(find.text(story.text), findsOneWidget, reason: 'opened letters can be read again');
    expect(w.life.snap.stock[Res.starlight], greaterThan(stars + 12), reason: 'only the present was paid out since');
    final after = w.life.snap.stock[Res.starlight];
    await tester.tap(find.byKey(const Key('letter-close')));
    await settle(tester);
    expect(w.life.snap.stock[Res.starlight], after, reason: 'reading again pays nothing');
    await w.close(tester);
  });

  testWidgets('every letter fits the letter card', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.runAsync(() async {
      await Services.store.db.delete('letters');
      for (var i = 0; i < 50; i++) {
        await Services.store.db.insert('letters', {'kind': 'story', 'letter': i, 'bundle_json': '{}', 'arrived_at': i, 'opened_at': 1});
      }
      await w.life.refresh();
    });
    await tester.pumpWidget(MaterialApp(home: MailboxScreen(life: w.life, lore: lore)));
    await settle(tester, 2);
    await tester.tap(find.textContaining('收藏'));
    await settle(tester);
    final grid = find.descendant(of: find.byKey(const Key('letter-collection')), matching: find.byType(Scrollable)).first;
    for (final n in [1, 13, 26, 38, 50]) {
      await tester.scrollUntilVisible(find.byKey(Key('kept-$n')), 200, scrollable: grid);
      await tester.tap(find.byKey(Key('kept-$n')));
      await until(tester, () => shows(find.byKey(const Key('letter-dialog'))), 'letter $n opens');
      expect(find.text(lore.letters[n - 1].text), findsOneWidget);
      await tester.tap(find.byKey(const Key('letter-close')));
      await settle(tester, 1);
    }
    await w.close(tester);
  });

  testWidgets('codex: ten friends, five stories each, three favourite buildings', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    Services.store.bonds['puffy'] = 35; // stories 1-3 are open, 4 and 5 not yet
    await tester.pumpWidget(const MaterialApp(home: CodexScreen(tab: 1)));
    await settle(tester, 4);
    // the story book is read from the bundle once
    await tester.runAsync(StoryBook.load);
    await settle(tester, 2);
    final list = find.descendant(of: find.byKey(const Key('friend-list')), matching: find.byType(Scrollable)).first;
    for (final f in friendSpecs.values) {
      await tester.scrollUntilVisible(find.byKey(Key('friend-${f.id}')), 200, scrollable: list);
      expect(find.text(f.nameZh), findsOneWidget);
    }

    for (final id in friendSpecs.keys) {
      await tester.pumpWidget(MaterialApp(key: Key(id), home: FriendStoryScreen(id: id)));
      await settle(tester, 1);
      await tester.tap(find.byKey(const Key('friend-touch')));
      await settle(tester, 1);
      final page = find.descendant(of: find.byKey(const Key('friend-story')), matching: find.byType(Scrollable)).first;
      for (final b in lore.favouritesOf(id)) {
        await tester.scrollUntilVisible(find.byKey(Key('favourite-$b')), 150, scrollable: page);
      }
      expect(lore.favouritesOf(id), hasLength(3));
      final open = id == 'puffy' ? 3 : 1;
      await tester.scrollUntilVisible(find.byKey(Key('story-5-locked')), 250, scrollable: page);
      expect(find.byKey(Key('story-${open + 1}-locked'), skipOffstage: false), findsOneWidget);
      expect(find.text(lore.storiesOf(id)[open].text, skipOffstage: false), findsNothing, reason: 'locked stories stay a surprise');
    }

    // the detail page of a creature without stories stays as it was
    await tester.pumpWidget(MaterialApp(home: DetailScreen(creature: creatures.first)));
    await settle(tester, 2);
    expect(find.text('背景故事'), findsNothing);
    await w.close(tester);
  });

  testWidgets('large text (130 %) still fits on every new screen', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester, xp: xpForLevel(12));
    await tester.runAsync(() async {
      final db = Services.store.db;
      await db.insert('academy_orders', {
        'kind': 'urgent', 'customer': 'chichiro', 'starlight': 12345, 'xp': 999, 'created_at': 1, //
        'wants_json': '{"starmap_cookie":2,"aurora_jelly":2,"mist_perfume":3}',
      });
      await db.execute("INSERT OR REPLACE INTO progress(key, value) VALUES('starlight_island', 1234567)");
      for (final k in ['dew', 'cloud', 'shard']) {
        await db.execute('INSERT OR REPLACE INTO resources(key, amount) VALUES(?, 98765)', [k]);
      }
      for (final r in recipes.take(5)) {
        await db.execute('INSERT OR REPLACE INTO goods(recipe_id, amount) VALUES(?, 1234)', [r.id]);
      }
      await db.insert('letters', {'kind': 'urgent', 'bundle_json': '{}', 'arrived_at': 2});
      await w.life.act((r) => r.craft('cloud_candy'));
      await w.life.refresh();
      await StoryBook.load();
    });
    Widget big(Widget home) => MaterialApp(
      key: UniqueKey(),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!),
      home: home,
    );
    Future<void> scrollThrough(String key) async {
      final f = find.byKey(Key(key));
      if (!shows(f)) return;
      for (var i = 0; i < 6; i++) {
        await tester.drag(f, const Offset(0, -500), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await tester.pumpWidget(big(IslandScreen(catalogJson: catalogJson)));
    await until(tester, () => shows(find.byKey(const Key('open-more'))), 'the island opens');
    final screen = tester.state(find.byType(IslandScreen)) as dynamic;
    for (final id in [w.house, w.garden, w.lamp]) {
      // ignore: avoid_dynamic_calls
      screen.openBuilding(id);
      await settle(tester, 1);
      expect(find.byKey(const Key('building-drawer')), findsOneWidget);
    }
    await tester.pumpWidget(big(WorkshopScreen(life: w.life)));
    await settle(tester);
    await scrollThrough('workshop-list');
    await tester.pumpWidget(big(WorkshopScreen(life: w.life, tab: 1)));
    await settle(tester);
    await scrollThrough('order-list');
    await tester.pumpWidget(big(MailboxScreen(life: w.life, lore: lore)));
    await settle(tester);
    for (final tab in ['小禮', '收藏']) {
      await tester.tap(find.textContaining(tab).first);
      await settle(tester, 1);
    }
    await scrollThrough('letter-collection');
    await tester.pumpWidget(big(const CodexScreen(tab: 1)));
    await settle(tester);
    await scrollThrough('friend-list');
    await tester.pumpWidget(big(const FriendStoryScreen(id: 'chichiro')));
    await settle(tester);
    await scrollThrough('friend-story');
    await w.close(tester);
  });

  test('every cue has a sound in the manifest, and a missing file stays silent', () async {
    final manifest = File('assets/data/audio_manifest.json').readAsStringSync();
    for (final c in Cue.values) {
      expect(manifest, contains('/${c.sound}.ogg'), reason: c.name);
    }
    Services.audio = null;
    for (final c in Cue.values) {
      cue(c); // must not throw without an audio service
    }
    voiceCue('puffy', 'pet');
  });

  test('active hours read like a clock', () {
    expect(hoursText(friendSpecs['lumia']!), '08:00–19:00');
    expect(hoursText(friendSpecs['noah']!), '17:00–00:00');
    expect(hoursText(friendSpecs['yulian']!), '17:00–02:00');
    expect(hoursText(friendSpecs['chichiro']!), '05:00–08:00、19:00–00:00');
    expect(hoursText(friendSpecs['doris']!), '全天都一樣');
    for (final c in categoryRole.keys) {
      expect(postOfCategory[c], isNotNull, reason: c);
    }
  });
}

/// Opens the drawer and taps one of its entries.
Future<void> openFromMore(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(const Key('open-more')));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.ensureVisible(find.byKey(Key(id)));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(find.byKey(Key(id)));
  await tester.pump(const Duration(milliseconds: 500));
}
