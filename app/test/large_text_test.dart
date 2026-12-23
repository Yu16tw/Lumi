// Every page of the app, old and new, on a 360 x 760 dp phone with the system
// font at 1.3x and 1.5x, in comfort mode (still + stronger contrast), scrolled
// from top to bottom. A layout overflow or exception fails the page it is on.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/milestones.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/notes.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/store.dart';
import 'package:lumi/data.dart';
import 'package:lumi/screens/achievements.dart';
import 'package:lumi/screens/atlas.dart';
import 'package:lumi/screens/handbook.dart';
import 'package:lumi/screens/yearbook.dart';
import 'package:lumi/screens/blueprints.dart';
import 'package:lumi/screens/codex.dart';
import 'package:lumi/screens/detail.dart';
import 'package:lumi/screens/editor.dart';
import 'package:lumi/screens/friend_story.dart';
import 'package:lumi/screens/home.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/mailbox.dart';
import 'package:lumi/screens/notes.dart';
import 'package:lumi/screens/notice.dart';
import 'package:lumi/screens/settings.dart';
import 'package:lumi/screens/workshop.dart';
import 'package:lumi/widgets/backup_dialogs.dart';
import 'package:lumi/widgets/comfort.dart';
import 'package:lumi/widgets/study.dart';

import 'management_screens.dart';

Finder k(String key) => find.byKey(Key(key));

/// A lived-in app: reminders with a long name, notes, letters, high bonds.
Future<void> furnish(WidgetTester tester, World w) => tester.runAsync(() async {
      final store = Services.store, today = dateOnly(w.clock.now);
      Future<Reminder> add(String t, String cat, List<int> times, {MedInfo? med}) async {
        final id = await store.saveReminder(store.draft(categoryKey: cat).copyWith(title: t, times: times, med: med, startDate: today));
        return store.reminderById(id)!;
      }

      final water = await add('喝一杯溫開水，順便站起來走一走伸展一下', 'water', [540, 720, 900, 1080]);
      await add('吃維他命', 'med', [510, 1230], med: const MedInfo(name: '綜合維他命B群與維他命D', dosage: '1.5', unit: '顆', instructions: '飯後，配一大杯溫開水', stock: 12));
      await store.act(water, atMinute(today, 540), OccStatus.done);
      await store.notes.save(const Note(title: '週末計畫', content: '去花市買小雛菊，再做一個草莓坐墊', category: 'todo', isPinned: true));
      await store.notes.save(Note(title: '很長的標題' * 6, content: '很長的內容' * 40, category: 'study', colorTag: 'mint'));
      for (final (i, c) in creatures.indexed) {
        await store.db.execute('INSERT OR REPLACE INTO creature_bonds(creature, affinity, updated_at) VALUES(?, ?, 1)', [c.id, 1234 - i * 90]);
      }
      await store.db.insert('letters', {'kind': 'parcel', 'bundle_json': '{"dew":3,"starlight":20}', 'arrived_at': 1});
      await store.db.insert('letters', {'kind': 'urgent', 'bundle_json': '{}', 'arrived_at': 2});
      for (var i = 0; i < 4; i++) {
        await store.db.insert('letters', {'kind': 'story', 'letter': i * 3, 'bundle_json': '{"starlight":12}', 'arrived_at': 3 + i, 'opened_at': i < 2 ? 1 : null});
      }
      await store.db.insert('goods', {'recipe_id': kPetal, 'amount': 7});
      await w.life.refresh();
      await store.load();
      await store.prefs.setReducedMotion(true);
      await store.prefs.setHighContrast(true);
    });

void main() {
  final pages = <String, Widget Function(World w)>{
    'home': (_) => const HomeScreen(),
    'notice today': (_) => const StarryNoticeScreen(),
    'notice all': (_) => const StarryNoticeScreen(initialTab: 1),
    'notice records': (_) => const StarryNoticeScreen(initialTab: 2),
    'editor medicine': (_) => ReminderEditor(reminder: Services.store.reminders.firstWhere((r) => r.med != null)),
    'editor new': (_) => const ReminderEditor(),
    'settings': (_) => const SettingsScreen(),
    'notes': (_) => const NotesScreen(),
    'note editor': (_) => const NoteEditor(),
    'codex buildings': (_) => const CodexScreen(),
    'codex friends': (_) => const CodexScreen(tab: 1),
    'friend detail': (_) => DetailScreen(creature: creatures.first),
    'friend story': (_) => const FriendStoryScreen(id: 'puffy'),
    'workshop': (w) => WorkshopScreen(life: w.life),
    'orders': (w) => WorkshopScreen(life: w.life, tab: 1),
    'mailbox': (w) => MailboxScreen(life: w.life, lore: lore),
    'blueprints': (w) => BlueprintScreen(life: w.life, unlocked: const {'zone_1_1', 'zone_2_1'}),
    'achievements': (_) => const AchievementScreen(),
    'handbook': (_) => const HandbookScreen(),
    'handbook buildings': (_) => const HandbookScreen(chapter: 4),
    'yearbook': (_) => const YearbookScreen(),
    'atlas': (w) => AtlasScreen(catalog: w.life.repo.catalog),
  };

  for (final e in pages.entries) {
    testWidgets('${e.key} with large text', (tester) async {
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final w = World();
      await w.open(tester, xp: xpForLevel(6));
      await furnish(tester, w);
      // the two common phones; the phone's own font size, then LUMI's 130% on top of it
      for (final (phone, (text, own)) in [
        for (final phone in const [Size(360, 760), Size(393, 852)])
          for (final size in const [(1.0, 100), (1.3, 100), (1.5, 100), (1.0, 115), (1.0, 130), (1.5, 130)]) (phone, size),
      ]) {
        tester.view.physicalSize = phone * 3;
        tester.platformDispatcher.textScaleFactorTestValue = text;
        await tester.runAsync(() => Services.store.prefs.setTextSize(own));
        await tester.pumpWidget(MaterialApp(
          key: ValueKey((phone, text, own)),
          theme: studyTheme(),
          builder: (_, child) => Comfort(child: child!),
          home: e.value(w),
        ));
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 200));
        }
        if (k('med-notice').evaluate().isNotEmpty) {
          await tester.tap(k('med-notice-ok'));
          await tester.pump(const Duration(milliseconds: 400));
        }
        if (find.textContaining('更多設定').evaluate().isNotEmpty) {
          await tester.ensureVisible(find.textContaining('更多設定'));
          await tester.tap(find.textContaining('更多設定'));
          await tester.pump(const Duration(milliseconds: 300));
        }
        // through the whole page
        final lists = find.byWidgetPredicate((x) => x is Scrollable && (x.axisDirection == AxisDirection.down));
        if (lists.evaluate().isNotEmpty) {
          for (var i = 0; i < 14; i++) {
            await tester.drag(lists.first, const Offset(0, -420), warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 80));
          }
        }
        expect(tester.takeException(), isNull, reason: '${e.key} at $text/$own on $phone');
      }
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await w.close(tester);
    });
  }

  testWidgets('the sheet of a reminder fits at 130% and more', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester);
    await furnish(tester, w);
    final pill = Services.store.reminders.firstWhere((r) => r.med != null);
    for (final text in [1.0, 1.5]) {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      await tester.runAsync(() => Services.store.prefs.setTextSize(130));
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(text),
        builder: (_, child) => Comfort(child: child!),
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () => showReminderMoment(c, Occurrence(pill, atMinute(w.clock.now, 510), null), onAct: (_, _) async {}),
                child: const Text('open'))),
      ));
      await tester.tap(find.text('open'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull, reason: 'sheet at $text');
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await w.close(tester);
  });

  testWidgets('text size: a choice in the settings, at once, never above 2.0', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final (phone, percent, want) in [(1.0, 100, 1.0), (1.0, 115, 1.15), (1.3, 130, 1.69), (1.5, 130, 1.95), (1.8, 130, 2.0), (2.4, 130, 2.4)]) {
      expect(Comfort.scaled(TextScaler.linear(phone), percent).scale(100), closeTo(want * 100, 0.01), reason: '$phone x $percent');
    }
    final w = World();
    await w.open(tester, tour: 4);
    await tester.pumpWidget(MaterialApp(builder: (_, child) => Comfort(child: child!), home: const SettingsScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(k('text-size-130'), 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(k('text-size-130'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(k('text-size-130'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(Services.store.prefs.textSize, 130);
    expect(MediaQuery.textScalerOf(tester.element(k('text-size-130'))).scale(10), closeTo(13, 0.01));
    await w.close(tester);
  });

  testWidgets('comfort switches work at once and everywhere', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester, tour: 4);
    await tester.pumpWidget(MaterialApp(builder: (_, child) => Comfort(child: child!), home: const SettingsScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    BuildContext ctx() => tester.element(find.byType(SettingsScreen));
    expect(MediaQuery.disableAnimationsOf(ctx()), isFalse);
    final page = find.byType(Scrollable).first;
    for (final (key, get) in [
      ('reduced-motion', () => Services.store.prefs.reducedMotion),
      ('night-soft', () => !Services.store.prefs.nightSoft),
      ('high-contrast', () => Services.store.prefs.highContrast),
      ('haptics', () => !Services.store.prefs.haptics),
    ]) {
      await tester.scrollUntilVisible(k(key), 300, scrollable: page);
      await tester.ensureVisible(k(key));
      await tester.pump(const Duration(milliseconds: 100));
      expect(get(), isFalse);
      await tester.tap(k(key));
      await tester.pump(const Duration(milliseconds: 300));
      expect(get(), isTrue, reason: key);
    }
    expect(MediaQuery.disableAnimationsOf(ctx()), isTrue);
    expect(MediaQuery.highContrastOf(ctx()), isTrue);
    expect(tester.widget<ColorFiltered>(find.byType(ColorFiltered).first).colorFilter, const ColorFilter.matrix(Comfort.matrix));

    await tester.scrollUntilVisible(k('replay-tour'), -200, scrollable: page);
    await tester.ensureVisible(k('replay-tour'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(k('replay-tour'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(Services.store.prefs.tourStep, 0);
    await w.close(tester);
  });

  testWidgets('island in comfort mode: nothing sways, the camera does not glide', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester);
    await tester.runAsync(() => Services.store.prefs.setReducedMotion(true));
    await tester.pumpWidget(MaterialApp(builder: (_, child) => Comfort(child: child!), home: IslandScreen(catalogJson: catalogJson)));
    for (var i = 0; i < 100 && k('minimap').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    final screen = tester.state(find.byType(IslandScreen)) as dynamic;
    // ignore: avoid_dynamic_calls
    expect(screen.gameForTest.calm, isTrue);
    await w.close(tester);
  });

  test('the night dimming keeps text readable and only comes at night', () {
    expect(Comfort.isNight(DateTime(2026, 12, 23, 22)), isTrue);
    expect(Comfort.isNight(DateTime(2026, 12, 23, 5, 59)), isTrue);
    expect(Comfort.isNight(DateTime(2026, 12, 23, 6)), isFalse);
    expect(Comfort.isNight(DateTime(2026, 12, 23, 18, 59)), isFalse);
    Color night(Color c) => Color.from(alpha: c.a, red: c.r * Comfort.nightMatrix[0], green: c.g * Comfort.nightMatrix[6], blue: c.b * Comfort.nightMatrix[12]);
    double ratio(Color a, Color b) => (b.computeLuminance() + 0.05) / (a.computeLuminance() + 0.05);
    for (final ink in [Lumi.ink, Lumi.inkSoft]) {
      expect(ratio(night(ink), night(Lumi.cream)), greaterThan(4.5));
    }
  });

  testWidgets('the dialogs fit a narrow phone with large letters', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final w = World();
    await w.open(tester);
    for (final (name, page) in <(String, Widget)>[
      ('backup code', BackupCodeDialog(code: 'LUMI2.${'abcdefgh' * 200}')),
      ('paste', const BackupPasteDialog()),
      ('other tab', AnotherTabScreen(onRetry: () {})),
    ]) {
      await tester.pumpWidget(MaterialApp(key: ValueKey(name), theme: studyTheme(), home: page));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: name);
    }
    await w.close(tester);
  });

  test('contrast: body text is readable, clearly more so in the contrast mode', () {
    double lum(Color c) => c.computeLuminance();
    double ratio(Color a, Color b) {
      final x = lum(a), y = lum(b);
      return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
    }

    for (final bg in [Lumi.cream, Colors.white]) {
      expect(ratio(Lumi.ink, bg), greaterThan(7));
      expect(ratio(Lumi.inkSoft, bg), greaterThan(4.5));
      expect(ratio(Comfort.seen(Lumi.inkSoft), Comfort.seen(bg)), greaterThan(7), reason: 'WCAG AAA');
    }
    expect(Comfort.seen(Colors.white), Colors.white);
  });

  testWidgets('milestones add up and never speak of anything missed', (tester) async {
    final w = World();
    await w.open(tester, xp: xpForLevel(6));
    await furnish(tester, w);
    final m = (await tester.runAsync(() async {
      final db = Services.store.db;
      await db.insert('academy_orders', {'kind': 'normal', 'customer': 'x', 'wants_json': '{}', 'starlight': 1, 'xp': 1, 'created_at': 1, 'delivered_at': 2});
      await db.insert('progress', {'key': 'starlight_spent', 'value': 9999});
      await w.eco.finishMinigame(Minigame.greenhouse, 3, 0);
      return Milestones.read(db, friendIds: {for (final c in creatures) c.id}, catalogSize: 100);
    }))!;
    expect(m.starlight, greaterThanOrEqualTo(kStardustPerDone), reason: 'spending does not shrink it');
    expect((m.zones, m.notices, m.orders, m.notes, m.letters, m.games, m.level), (4, 1, 1, 2, 2, 1, 6), reason: 'counted once each');
    expect(m.buildings, greaterThanOrEqualTo(3));
    expect(m.friends.take(3).map((f) => f.id), creatures.take(3).map((c) => c.id));

    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: AchievementScreen()));
    for (var i = 0; i < 40 && k('goal-games').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.widget<Text>(k('value-zones')).data, '4 / 26');
    expect(tester.widget<Text>(k('value-buildings')).data, '${m.buildings} / 100');
    expect(k('top-3'), findsOneWidget);
    for (final t in ['漏', '斷', '連續', '未完成', '失敗', '逾期', '過期', '扣']) {
      expect(find.textContaining(t), findsNothing, reason: t);
    }
    await w.close(tester);
  });

  testWidgets('five moon petals become shards in the workshop', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester);
    await furnish(tester, w);
    await tester.pumpWidget(MaterialApp(home: WorkshopScreen(life: w.life)));
    await tester.pump(const Duration(milliseconds: 300));
    final before = w.life.snap.stock[Res.shard];
    await tester.tap(k('trade-petals'));
    for (var i = 0; i < 40 && w.life.snap.goods[kPetal] == 7; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(w.life.snap.goods[kPetal], 2);
    expect(w.life.snap.stock[Res.shard], before + petalTrade[Res.shard]);
    await tester.tap(k('trade-petals'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(w.life.snap.goods[kPetal], 2, reason: 'too few: a kind word, nothing is taken');
    await w.close(tester);
  });

  testWidgets('medicine: the notice comes once, a small line stays', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester);
    await furnish(tester, w);
    Future<void> open(Widget page) async {
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
    }

    final water = Services.store.reminders.firstWhere((r) => r.med == null), pill = Services.store.reminders.firstWhere((r) => r.med != null);
    await open(ReminderEditor(reminder: water));
    expect(k('med-notice'), findsNothing);
    await open(ReminderEditor(reminder: pill));
    expect(find.text('僅作個人紀錄提醒，不構成醫療建議'), findsWidgets);
    // leaving without having confirmed: it will come again
    Navigator.of(tester.element(k('med-notice'))).pop();
    await tester.pump(const Duration(milliseconds: 400));
    expect(Services.store.prefs.medNoticeSeen, isFalse);
    await open(ReminderEditor(reminder: pill));
    await tester.tap(k('med-notice-ok'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(Services.store.prefs.medNoticeSeen, isTrue);
    await open(ReminderEditor(reminder: pill));
    expect(k('med-notice'), findsNothing);
    await tester.scrollUntilVisible(k('med-hint'), 200, scrollable: find.byType(Scrollable).first);
    expect(k('med-hint'), findsOneWidget);
    await w.close(tester);
  });
}
