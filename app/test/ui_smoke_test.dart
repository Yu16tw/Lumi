// Renders every Starry Notice screen at phone size with real data, so layout
// overflows or runtime errors in the UI fail the build.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/notes.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/editor.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/notes.dart';
import 'package:lumi/screens/notice.dart';
import 'package:lumi/screens/records.dart';
import 'package:lumi/screens/settings.dart';

import 'management_screens.dart';
import 'support.dart';

void main() {
  group('v1.4.0 management at 360x760', managementScreens);

  testWidgets('Starry Notice: today, all, records, editor, settings', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    late TestEnv env;
    final clock = Clock(DateTime.now());
    await tester.runAsync(() async {
      env = await TestEnv.create();
      final store = makeStore(await env.open(kDbVersion), await testPrefs({'nickname': '小米'}), FakeBackend(), clock);
      await store.load();
      Services.store = store;
      Services.notif = AndroidNotifBackend();
      Services.backupDir = '${env.dir.path}/backups';
      final today = dateOnly(clock.now);
      Future<Reminder> add(String t, String cat, List<int> times, {MedInfo? med, Repeat rep = Repeat.daily}) async {
        final id = await store.saveReminder(store
            .draft(categoryKey: cat)
            .copyWith(title: t, times: times, med: med, repeat: rep, weekdays: 0x15, startDate: today));
        return store.reminderById(id)!;
      }

      final w = await add('喝一杯溫開水', 'water', [540, 720, 900, 1080]);
      await add('吃維他命', 'med', [510, 1230], med: const MedInfo(name: '維他命D', dosage: '1', unit: '顆', instructions: '飯後'));
      await add('伸展運動', 'exercise', [1140], rep: Repeat.weekdays);
      await store.act(w, atMinute(today, 540), OccStatus.done);
      await store.act(store.reminderById(w.id!)!, atMinute(today, 720), OccStatus.snoozed);
    });

    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await tester.pumpWidget(const MaterialApp(home: StarryNoticeScreen()));
    await settle();
    expect(find.text('星光委託所'), findsOneWidget);
    expect(find.textContaining('喝一杯溫開水', findRichText: true), findsWidgets);

    await tester.tap(find.byKey(const Key('list-all')));
    await settle();
    expect(find.textContaining('吃維他命', findRichText: true), findsOneWidget);

    await tester.tap(find.text('紀錄'));
    await settle();
    expect(find.byType(RecordsView), findsOneWidget);
    expect(find.text('歷史紀錄查詢', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('完成率', skipOffstage: false), findsWidgets);

    await tester.pumpWidget(const MaterialApp(home: ReminderEditor(categoryKey: 'med')));
    await settle();
    // the first medicine notice starts with "no medical advice"
    expect(find.byKey(const Key('med-notice')), findsOneWidget);
    await tester.tap(find.byKey(const Key('med-notice-ok')));
    await settle();
    await tester.scrollUntilVisible(find.text('藥物資訊'), 300, scrollable: find.byType(Scrollable).first);
    await tester.scrollUntilVisible(find.textContaining('更多設定'), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.textContaining('更多設定'));
    await settle();
    await tester.scrollUntilVisible(find.text('陪伴角色'), 300, scrollable: find.byType(Scrollable).first);

    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await settle();
    expect(find.text('我的星光收藏'), findsOneWidget);
    // 1.4.0 sections
    final page = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.byKey(const Key('audio-sfx')), 300, scrollable: page);
    expect(find.text('背景音樂'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('audio-mute')));
    await settle();
    await tester.tap(find.byKey(const Key('audio-mute')));
    await settle();
    expect(Services.store.prefs.audioMuted, isTrue);
    await tester.scrollUntilVisible(find.byKey(const Key('island-notices')), 300, scrollable: page);
    await tester.scrollUntilVisible(find.textContaining('悠閒　'), 300, scrollable: page);
    await tester.tap(find.textContaining('悠閒　'));
    await settle();
    expect(Services.store.prefs.islandRhythm, 'relaxed');
    await tester.scrollUntilVisible(find.byKey(const Key('particles')), 300, scrollable: page);
    expect(find.text('省電平衡'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Services.store.db.close();
      await env.dispose();
    });
  });

  testWidgets('星光手札 and 雲海空島 at 360x760 without overflow', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    late TestEnv env;
    final clock = Clock(DateTime.now());
    await tester.runAsync(() async {
      env = await TestEnv.create();
      final store = makeStore(await env.open(kDbVersion), await testPrefs({'nickname': '小米'}), FakeBackend(), clock);
      await store.load();
      Services.store = store;
      Services.notif = AndroidNotifBackend();
      Services.backupDir = '${env.dir.path}/backups';
      final notes = NotesRepo(store.db);
      await notes.save(const Note(title: '週末計畫', content: '去花市買小雛菊，再幫噗芙做一個草莓坐墊', category: 'todo',
          colorTag: 'pink', moodCreatureId: 'doris', isPinned: true));
      await notes.save(const Note(content: '今天的星星特別亮\n露娜說牠想再看一次流星', category: 'diary', colorTag: 'lavender'));
      await notes.save(Note(title: '很長的標題' * 8, content: '很長的內容' * 60, category: 'study', colorTag: 'mint'));
    });

    Future<void> settle([int n = 3]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await tester.pumpWidget(const MaterialApp(home: NotesScreen()));
    await settle();
    expect(find.text('週末計畫'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('notes-search')), '星星');
    await settle();
    expect(find.text('週末計畫'), findsNothing);
    expect(find.textContaining('今天的星星特別亮'), findsWidgets);

    await tester.pumpWidget(const MaterialApp(home: NoteEditor()));
    await settle();
    expect(find.byKey(const Key('note-title')), findsOneWidget);
    expect(find.byKey(const Key('note-to-reminder'), skipOffstage: false), findsOneWidget);

    final catalog = File('assets/world/buildings_catalog.json').readAsStringSync();
    final catalogIds = {for (final d in BuildingCatalog.parse(catalog).defs) d.id};
    await tester.pumpWidget(MaterialApp(home: IslandScreen(catalogJson: catalog)));
    await settle(5);
    expect(find.byKey(const Key('island-surface')), findsOneWidget);
    // a new game: one tap ends the opening shot, one more leaves the guide
    await tester.tapAt(const Offset(180, 400));
    await settle(1);
    await tester.tap(find.byKey(const Key('tour-skip')));
    await tester.pump(const Duration(seconds: 3)); // the little note leaves again
    await settle(1);
    expect(find.byKey(const Key('starlight')), findsOneWidget);

    {
    final game = (tester.state(find.byType(IslandScreen)) as dynamic).gameForTest as IslandGame;
    // two fingers: apart looks closer, together looks from further away
    Future<void> pinch(double from, double to) async {
      const mid = Offset(180, 420);
      final a = await tester.startGesture(mid - Offset(from / 2, 0), pointer: 7);
      final b = await tester.startGesture(mid + Offset(from / 2, 0), pointer: 8);
      for (var i = 1; i <= 8; i++) {
        final d = from + (to - from) * i / 8;
        await a.moveTo(mid - Offset(d / 2, 0));
        await b.moveTo(mid + Offset(d / 2, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await settle(1);
    }

    final zoom = game.zoom;
    await pinch(100, 200);
    expect(game.zoom, greaterThan(zoom * 1.5), reason: 'pinch out');
    await pinch(200, 60);
    expect(game.zoom, lessThan(zoom), reason: 'pinch in');
    game.zoom = zoom;

    // a finger that rests on the lawn for a moment can still move the island
    final cam = game.cam;
    final rest = await tester.startGesture(const Offset(180, 560), pointer: 9);
    await tester.pump(const Duration(milliseconds: 800));
    for (var i = 1; i <= 8; i++) {
      await rest.moveBy(const Offset(10, 6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await rest.up();
    await settle(1);
    expect(game.cam, isNot(cam), reason: 'drag after resting');

    }
    // build mode: the welcome gift is in the collection and can be placed
    await tester.tap(find.byKey(const Key('build-toggle')));
    await settle();

    // ground editor: brushes, one cell, taking it back, a path style that costs
    await tester.tap(find.byKey(const Key('shelf-terrain')));
    await settle(1);
    await tester.tap(find.byKey(const Key('brush-single')));
    await tester.tap(find.byKey(const Key('brush-raise')));
    await settle(1);
    final game = (tester.state(find.byType(IslandScreen)) as dynamic).gameForTest as IslandGame;
    const cell = (30, 54); // open coastal zone of a new game, clear of the little square
    game.cam = gridToWorld(cell.$1, cell.$2);
    await tester.tapAt(game.worldToScreen(gridToWorld(cell.$1 + 0.5, cell.$2 + 0.5)));
    await settle(1);
    expect(game.grid.ground.heightAt(cell.$1, cell.$2), 1);
    Future<int> rows() async => (await tester.runAsync(() => Services.store.db.query('island_terrain', where: 'cell = ? AND elevation = 1', whereArgs: [IslandGrid.cellIndex(cell.$1, cell.$2)])))!.length;
    expect(await rows(), 1);
    await tester.tap(find.byKey(const Key('brush-undo')));
    await settle(1);
    expect(game.grid.ground.heightAt(cell.$1, cell.$2), 0);
    expect(await rows(), 0);
    // a stroke that cannot be stored is taken off the picture again
    await tester.runAsync(() => Services.store.db.execute("CREATE TRIGGER no_ground BEFORE INSERT ON island_terrain BEGIN SELECT RAISE(ABORT, 'full'); END"));
    await tester.tapAt(game.worldToScreen(gridToWorld(cell.$1 + 0.5, cell.$2 + 0.5)));
    await settle(2);
    expect(game.grid.ground.heightAt(cell.$1, cell.$2), 0);
    expect(game.canUndo, isFalse);
    expect(await rows(), 0);
    await tester.runAsync(() => Services.store.db.execute('DROP TRIGGER no_ground'));
    await tester.tap(find.byKey(const Key('shelf-paths')));
    await settle(1);
    expect(find.byKey(const Key('path-stone')), findsOneWidget);
    await tester.tap(find.byKey(const Key('shelf-owned')));
    await settle(1);
    expect(find.byKey(const Key('series-filter')), findsOneWidget);
    expect(find.byKey(const Key('shelf-cream_cloud_house')), findsOneWidget);
    await tester.tap(find.byKey(const Key('shelf-cream_cloud_house')));
    await settle();
    expect(find.byKey(const Key('confirm-place')), findsOneWidget);
    // a note from the brush steps may still lie over the button
    ScaffoldMessenger.of(tester.element(find.byKey(const Key('confirm-place')))).removeCurrentSnackBar();
    await settle(1);
    await tester.tap(find.byKey(const Key('confirm-place')));
    await settle();

    // the house just placed is under 最近, and the search box narrows the shelf
    await tester.tap(find.byKey(const Key('shop-recent')));
    await settle();
    expect(find.byKey(const Key('shelf-cream_cloud_house')), findsOneWidget);
    await tester.tap(find.byKey(const Key('shop-recent')));
    await tester.enterText(find.byKey(const Key('shop-search')), '沒有這種');
    tester.view.viewInsets = FakeViewPadding(bottom: 300 * tester.view.devicePixelRatio);
    await settle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('找不到'), findsOneWidget);
    // a shorter phone, too
    tester.view.physicalSize = Size(360, 640) * tester.view.devicePixelRatio;
    await settle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = Size(360, 760) * tester.view.devicePixelRatio;
    tester.view.resetViewInsets();
    await tester.tap(find.byKey(const Key('shop-search-clear')));
    FocusManager.instance.primaryFocus?.unfocus();
    await settle();

    await tester.tap(find.byKey(const Key('shelf-shop')));
    await settle();
    // the material chips narrow the shop, also on a shorter phone
    tester.view.physicalSize = Size(360, 640) * tester.view.devicePixelRatio;
    await settle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('material-dew')));
    await settle();
    expect(find.byKey(const Key('shelf-tulip_bed')), findsOneWidget);
    expect(find.byKey(const Key('shelf-cream_cloud_house')), findsNothing);
    await tester.tap(find.byKey(const Key('material-dew')));
    tester.view.physicalSize = Size(360, 760) * tester.view.devicePixelRatio;
    await settle();
    final shopCard = find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && catalogIds.contains(k.value.replaceFirst('shelf-', ''));
    }).first;
    await tester.tap(shopCard);
    await settle();
    expect(find.textContaining('還差'), findsOneWidget);
    expect(find.byKey(const Key('go-notice')), findsOneWidget);
    await tester.tap(find.text('好的'));
    await settle();

    await tester.pumpWidget(const SizedBox());
    await settle(1);
    await tester.runAsync(() async {
      await Services.store.db.close();
      await env.dispose();
    });
  });
}
