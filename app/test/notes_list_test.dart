// W6: sections, swiping a note aside, and edit times that stay put.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/note_book.dart';
import 'package:lumi/core/notes.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/notes.dart';
import 'package:lumi/widgets/comfort.dart';
import 'package:lumi/widgets/study.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'management_screens.dart';
import 'support.dart';

Finder k(String key) => find.byKey(Key(key));

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Widget app(Widget home) => MaterialApp(theme: studyTheme(), builder: (_, c) => Comfort(child: c!), home: home);

Future<World> open(WidgetTester tester, {double width = 1080}) async {
  tester.view.physicalSize = Size(width, 2280);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final w = World();
  await w.open(tester);
  return w;
}

NoteSection at(DateTime edited, DateTime now, {bool pinned = false}) =>
    noteSection(Note(updatedAt: edited.millisecondsSinceEpoch, isPinned: pinned), now);

void main() {
  test('sections: today, this week from Monday, earlier', () {
    // 2026-12-24 is a Thursday
    final now = DateTime(2026, 12, 24, 10);
    expect(at(DateTime(2020), now, pinned: true), NoteSection.pinned);
    expect(at(DateTime(2026, 12, 24), now), NoteSection.today);
    expect(at(DateTime(2026, 12, 25, 8), now), NoteSection.today, reason: 'a clock that was set back');
    expect(at(DateTime(2026, 12, 23, 23, 59), now), NoteSection.week);
    expect(at(DateTime(2026, 12, 21), now), NoteSection.week);
    expect(at(DateTime(2026, 12, 20, 23, 59), now), NoteSection.earlier);
    // on a Monday, yesterday is last week
    final monday = DateTime(2026, 12, 21, 0, 0);
    expect(at(DateTime(2026, 12, 20, 23, 59), monday), NoteSection.earlier);
    // a week that crosses the year: 2027-01-01 is a Friday
    final newYear = DateTime(2027, 1, 1, 9);
    expect(at(DateTime(2026, 12, 31, 23, 59), newYear), NoteSection.week);
    expect(at(DateTime(2026, 12, 28), newYear), NoteSection.week);
    expect(at(DateTime(2026, 12, 27, 23, 59), newYear), NoteSection.earlier);
  });

  test('pinning, archiving and linking leave the edit time alone', () async {
    final env = await TestEnv.create();
    final db = await env.open(kDbVersion);
    final clock = Clock(DateTime(2025, 12, 1));
    final repo = NotesRepo(db, clock: clock.call);
    final id = await repo.save(const Note(title: '去年', content: '內容'));
    final edited = (await repo.byId(id))!.updatedAt;
    Future<int> time() async => (await repo.byId(id))!.updatedAt;
    clock.now = DateTime(2026, 12, 25);

    await repo.setPinned(id, true);
    await repo.setPinned(id, false);
    await repo.setArchived(id, true);
    await repo.setArchived(id, false);
    final rid = await db.insert('reminders', {
      'uid': 'r-1', 'title': '提醒', 'description': '', 'category_id': (await db.query('categories')).first['id'], //
      'icon': 'pill', 'repeat': 'daily', 'interval_days': 1, 'weekdays': 0, 'month_day': 1,
      'start_date': '2026-12-01', 'enabled': 1, 'notes': '', 'created_at': 0, 'updated_at': 0,
    });
    await repo.link(id, rid);
    await repo.link(id, null);
    expect(await time(), edited);

    // the editor saves the whole row
    final n = (await repo.byId(id))!;
    await repo.save(n.copyWith(isPinned: true));
    await repo.save(n.copyWith(isArchived: true, isPinned: false));
    expect(await time(), edited);
    await repo.save(n.copyWith(content: '新的內容', isPinned: true));
    expect(await time(), clock.now.millisecondsSinceEpoch);
    await db.close();
    await env.dispose();
  });

  testWidgets('headings, and none while searching', (tester) async {
    final w = await open(tester);
    await tester.runAsync(() async {
      final Database db = Services.store.db;
      final now = w.clock.now; // Tuesday 2026-12-22
      var i = 0;
      for (final (title, edited, pinned) in [
        ('釘著的', DateTime(2025, 1, 1), true),
        ('早上的', now, false),
        ('週一的', DateTime(2026, 12, 21, 12), false),
        ('去年的', DateTime(2025, 6, 1), false),
      ]) {
        await db.insert('notes', Note(id: ++i, title: title, isPinned: pinned, updatedAt: edited.millisecondsSinceEpoch).toRow());
      }
    });
    await tester.pumpWidget(app(const NotesScreen()));
    await settle(tester);
    double top(Finder f) => tester.getTopLeft(f).dy;
    final order = [
      k('section-pinned'), find.text('釘著的'), k('section-today'), find.text('早上的'),
      k('section-week'), find.text('週一的'), k('section-earlier'),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(top(order[i]), greaterThan(top(order[i - 1])), reason: '$i');
    }
    await tester.enterText(k('notes-search'), '的');
    await settle(tester);
    expect(k('section-today'), findsNothing);
    expect(k('section-pinned'), findsNothing);
    expect(find.text('早上的'), findsOneWidget);
    await w.close(tester);
  });

  testWidgets('swipe left: envelope, pin, set aside', (tester) async {
    final w = await open(tester);
    final store = Services.store;
    final book = NoteBook(store.prefs, store.notes);
    final id = (await tester.runAsync(() async {
      final id = await store.notes.save(const Note(title: '週末計畫', content: '藍色日記本'));
      // half-written from before: must not open the envelope again
      await book.saveDraft(id, const NoteDraft(title: '週末計畫', content: '藍色日記本', category: 'idea', colorTag: 'cream'));
      return id;
    }))!;
    final edited = (await tester.runAsync(() => store.notes.byId(id)))!.updatedAt;
    await tester.pumpWidget(app(const NotesScreen()));
    await settle(tester);

    Future<void> swipeThen(Finder row, String label) async {
      await tester.drag(row, const Offset(-250, 0));
      await settle(tester);
      expect(find.text('上鎖'), findsNothing);
      await tester.tap(find.text(label));
      await settle(tester);
    }

    await swipeThen(find.text('週末計畫'), '收進信封');
    expect(book.meta(id).private, isTrue);
    expect(book.draft(id)!.meta.private, isTrue);
    expect(find.textContaining('藍色'), findsNothing);
    expect(find.text('週末計畫'), findsNothing);
    await tester.enterText(k('notes-search'), '藍色');
    await settle(tester);
    expect(find.text('已收進信封'), findsNothing);
    await tester.enterText(k('notes-search'), '');
    await settle(tester);

    await swipeThen(find.text('已收進信封'), '置頂');
    expect(k('section-pinned'), findsOneWidget);
    expect(book.draft(id)!.pinned, isTrue);
    expect((await tester.runAsync(() => store.notes.byId(id)))!.updatedAt, edited);

    await swipeThen(find.text('已收進信封'), '移至暫存');
    expect(find.text('已收進信封'), findsNothing);
    await tester.tap(find.text('復原'));
    await settle(tester);
    expect(find.text('已收進信封'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await w.close(tester);
  });

  testWidgets('500 notes: only the cards on screen are built', (tester) async {
    final w = await open(tester);
    await tester.runAsync(() async {
      final batch = Services.store.db.batch();
      for (var i = 0; i < 500; i++) {
        batch.insert('notes', Note(title: '第 $i 篇', updatedAt: w.clock.now.millisecondsSinceEpoch - i).toRow());
      }
      await batch.commit(noResult: true);
    });
    await tester.pumpWidget(app(const NotesScreen()));
    await settle(tester);
    expect(find.byType(NoteTile, skipOffstage: false).evaluate().length, inInclusiveRange(1, 30));
    expect(tester.takeException(), isNull);
    await w.close(tester);
  });

  testWidgets('360x640 at 130%: headings and open buttons fit', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final w = World();
    await w.open(tester);
    await tester.runAsync(() => Services.store.notes.save(Note(title: '很長的標題' * 6, content: '很長的內文' * 20)));
    await tester.pumpWidget(app(const NotesScreen()));
    await settle(tester);
    await tester.scrollUntilVisible(find.byType(NoteTile), 200,
        scrollable: find.byWidgetPredicate((x) => x is Scrollable && x.axisDirection == AxisDirection.down).last);
    await tester.drag(find.byType(NoteTile), const Offset(-250, 0));
    await settle(tester);
    expect(find.text('移至暫存'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await w.close(tester);
  });
}
