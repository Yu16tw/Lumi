// 星光手札 完全體: the extras live beside the untouched notes table, travel with
// backups, never with a sightseeing code, and every new control works.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/note_book.dart';
import 'package:lumi/core/notes.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/data.dart';
import 'package:lumi/screens/notes.dart';
import 'package:lumi/screens/yearbook.dart';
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

Future<void> tapOn(WidgetTester tester, String key) async {
  if (k(key).evaluate().isEmpty) {
    final list = find.byWidgetPredicate((x) => x is Scrollable && x.axisDirection == AxisDirection.down).last;
    await tester.scrollUntilVisible(k(key), 200, scrollable: list);
  }
  await tester.ensureVisible(k(key));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(k(key));
  await settle(tester);
}

Widget app(Widget home) => MaterialApp(theme: studyTheme(), builder: (_, c) => Comfort(child: c!), home: home);

Future<World> open(WidgetTester tester, {double height = 2280}) async {
  tester.view.physicalSize = Size(1080, height);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final w = World();
  await w.open(tester);
  return w;
}

void main() {
  group('extras', () {
    late TestEnv env;
    late Database db;
    late Clock clock;
    late NoteBook book;
    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
      clock = Clock(DateTime(2026, 12, 25, 9));
      book = NoteBook(await testPrefs(), NotesRepo(db, clock: clock.call));
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });

    test('an old note keeps every column and reads as its old category', () async {
      final id = await book.repo.save(const Note(title: '舊的', content: '內容', category: 'diary', colorTag: 'mint'));
      final row = (await db.query('notes')).single;
      final m = book.meta(id);
      expect(m.tagsFor((await book.repo.byId(id))!), ['日常']);
      expect(m.paper, isNull);
      await book.setMeta(id, m.copyWith(bookmark: true));
      expect((await db.query('notes')).single, row);
    });

    test('tags: filter, search, custom ones and taking them away', () async {
      final trip = (await book.addTag('  旅行計畫很長很長很長  '))!;
      expect(trip.runes.length, kMaxTagLength);
      final a = await book.save(const Note(title: '京都'), NoteMeta(tags: ['靈感', trip]));
      await book.save(const Note(title: '牛奶'), const NoteMeta(tags: ['待辦']));
      expect((await book.list(tag: trip)).single.note.id, a);
      expect((await book.list(query: '旅行')).single.note.id, a);
      expect((await book.list(tag: '待辦')).single.note.title, '牛奶');
      await book.removeTag(trip);
      expect(book.customTags, isEmpty);
      expect(book.meta(a).tags, ['靈感']);
    });

    test('a sealed note is not found by what is inside', () async {
      await book.save(const Note(title: '秘密', content: '藍色日記本'), const NoteMeta(private: true));
      expect(await book.list(query: '藍色'), isEmpty);
      expect(await book.list(query: '秘密'), isEmpty);
      expect(await book.list(), hasLength(1));
    });

    test('trash, take back, and let go after seven days', () async {
      final a = await book.repo.save(const Note(title: 'a', isPinned: true));
      final b = await book.repo.save(const Note(title: 'b', isArchived: true));
      final edited = (await book.repo.byId(a))!.updatedAt;
      await book.trash(a);
      await book.trash(b);
      expect(await book.list(), isEmpty);
      expect(await book.list(archived: true), isEmpty);
      expect(await book.trashed(), hasLength(2));

      await book.restore(a);
      final back = (await book.list()).single.note;
      expect((back.id, back.isPinned, back.updatedAt), (a, true, edited));

      clock.now = clock.now.add(const Duration(days: 6, hours: 23));
      await book.purge();
      expect(await book.repo.byId(b), isNotNull);
      clock.now = clock.now.add(const Duration(hours: 2));
      await book.purge();
      expect(await book.repo.byId(b), isNull);
      expect(await book.repo.byId(a), isNotNull);
      expect(await book.trashed(), isEmpty);
    });

    test('drafts are kept apart and cleared', () async {
      const d = NoteDraft(title: 't', content: 'c', category: 'idea', colorTag: 'cream', meta: NoteMeta(bookmark: true));
      await book.saveDraft(null, d);
      expect(book.draft(null)!.meta.bookmark, isTrue);
      expect(book.draft(3), isNull);
      await book.clearDraft(null);
      expect(book.draft(null), isNull);
    });

    test('unreadable extras never stop the list', () async {
      await book.repo.save(const Note(title: 'x'));
      await book.prefs.sp.setString('note_extras', '{"1":{"tags":5,"paper":[],"deletedAt":"no"}}');
      expect(await book.list(), hasLength(1));
      await book.prefs.sp.setString('note_extras', 'not json');
      expect(await book.list(), hasLength(1));
    });

    test('checklist boxes live in the text', () {
      var text = addTodo('買東西');
      expect(text, '買東西\n☐ ');
      text = '$text牛奶';
      expect(todoLines(text).single, (line: 1, done: false, text: '牛奶'));
      text = toggleTodo(text, 1);
      expect(todoLines(text).single.done, isTrue);
      expect(toggleTodo(toggleTodo(text, 1), 0), '買東西\n☐ 牛奶');
    });

    test('export leaves sealed and trashed notes out unless asked', () async {
      await book.save(const Note(title: '公開', content: '☑ 做好了\n☐ 之後'), const NoteMeta(weather: 'rain'));
      await book.save(const Note(title: '秘密', content: '不給看'), const NoteMeta(private: true));
      await book.trash(await book.repo.save(const Note(title: '丟掉的')));
      expect(await book.exportCounts(), (open: 1, private: 1));
      final md = await book.export();
      expect(md, allOf(contains('## 公開'), contains('- [x] 做好了'), contains('- [ ] 之後'), contains('天氣：雨')));
      expect(md, isNot(contains('秘密')));
      expect(md, isNot(contains('丟掉的')));
      expect(await book.export(markdown: false, includePrivate: true), allOf(contains('【秘密】'), contains('☑ 做好了')));
    });

    test('backups carry the extras; restoring an older one drops stale ones', () async {
      final prefs = book.prefs;
      final plain = jsonDecode(encodeBackup(await exportData(db, prefs))) as Map<String, dynamic>;
      final id = await book.save(const Note(title: '信'), const NoteMeta(private: true, paper: 'night', tags: ['心情']));
      await book.addTag('旅行');
      await book.saveDraft(null, const NoteDraft(title: 'd', content: '', category: 'idea', colorTag: 'cream'));
      final data = jsonDecode(encodeBackup(await exportData(db, prefs))) as Map<String, dynamic>;
      expect((data['prefs'] as Map).keys, containsAll(['note_extras', 'note_tags', 'note_drafts']));

      await importData(db, prefs, plain);
      expect(book.meta(id).private, isFalse);
      expect(book.customTags, isEmpty);
      expect(book.draft(null), isNull);

      await importData(db, prefs, data);
      expect((book.meta(id).private, book.meta(id).paper), (true, 'night'));
      expect(book.meta(id).tags, ['心情']);
      expect(book.customTags, ['旅行']);
    });

    test('a sightseeing code has no way to carry notes', () {
      expect(File('lib/core/tour_code.dart').readAsStringSync(), isNot(contains(RegExp(r'note_|NoteBook|notes\.dart'))));
    });

    test('friends speak briefly and ask for nothing', () {
      expect(friendReplies.keys.toSet(), {for (final c in creatures) c.id});
      for (final line in friendReplies.values.expand((l) => l)) {
        expect(line.runes.length, lessThanOrEqualTo(25), reason: line);
        for (final word in ['又', '還沒', '怎麼', '快點', '應該', '天', '連續']) {
          expect(line, isNot(contains(word)), reason: line);
        }
      }
    });
  });

  group('pages', () {
    testWidgets('write from a template, tick a box, stamp it, get a slip', (tester) async {
      final w = await open(tester);
      await tester.pumpWidget(app(const NotesScreen()));
      await settle(tester);
      await tester.tap(find.text('寫手札'));
      await settle(tester);
      await tapOn(tester, 'template-three');
      await tester.enterText(k('note-content'), '☐ 喝水\n☐ 散步\n☐ 早睡');
      await settle(tester);
      await tapOn(tester, 'todo-0');
      for (final key in ['paper-night', 'note-mood-calm', 'weather-rain', 'note-private']) {
        await tapOn(tester, key);
      }
      await tester.tap(k('note-bookmark'));
      await tester.binding.handlePopRoute();
      await settle(tester);

      final saved = (await tester.runAsync(() => Services.store.notes.list()))!.single;
      expect(saved.content, startsWith('☑ 喝水'));
      expect(saved.category, 'todo');
      final book = NoteBook(Services.store.prefs, Services.store.notes);
      final m = book.meta(saved.id!);
      expect((m.paper, m.mood, m.weather, m.private, m.bookmark), ('night', 'calm', 'rain', true, true));
      expect(book.draft(null), isNull);
      expect(k('friend-note'), findsOneWidget);
      expect(find.text('已收進信封'), findsOneWidget);
      expect(find.textContaining('喝水'), findsNothing);

      // opening it shows the envelope first
      await tester.tap(find.text('已收進信封'));
      await settle(tester);
      expect(k('note-content'), findsNothing);
      await tapOn(tester, 'note-open-envelope');
      expect(k('note-content'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await w.close(tester);
    });

    testWidgets('trash from the list, undo, and the recycle shelf', (tester) async {
      final w = await open(tester);
      final id = (await tester.runAsync(() => Services.store.notes.save(const Note(title: '週末計畫'))))!;
      await tester.pumpWidget(app(const NotesScreen()));
      await settle(tester);
      await tapOn(tester, 'note-more-$id');
      await tapOn(tester, 'act-trash');
      expect(find.text('週末計畫'), findsNothing);
      await tester.tap(find.text('復原'));
      await settle(tester);
      expect(find.text('週末計畫'), findsOneWidget);

      await tapOn(tester, 'note-more-$id');
      await tapOn(tester, 'act-trash');
      await tester.tap(k('notes-menu'));
      await settle(tester);
      await tester.tap(find.text('暫存回收區'));
      await settle(tester);
      expect(find.text('還會留 7 天'), findsOneWidget);
      await tapOn(tester, 'restore-$id');
      expect((await tester.runAsync(() => Services.store.notes.list()))!.single.id, id);
      await w.close(tester);
    });

    testWidgets('a half-written page comes back', (tester) async {
      final w = await open(tester);
      await tester.pumpWidget(app(const NoteEditor()));
      await settle(tester);
      await tester.enterText(k('note-content'), '寫到一半');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      // the app goes away without saving
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(const NotesScreen()));
      await settle(tester);
      await tapOn(tester, 'draft-card');
      expect(find.text('寫到一半'), findsOneWidget);
      await tapOn(tester, 'draft-drop');
      expect(find.text('寫到一半'), findsNothing);
      expect(NoteBook(Services.store.prefs, Services.store.notes).draft(null), isNull);
      await w.close(tester);
    });

    testWidgets('own tag, export warning, copy', (tester) async {
      final w = await open(tester);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
        return null;
      });
      await tester.runAsync(() => NoteBook(Services.store.prefs, Services.store.notes)
          .save(const Note(title: '秘密'), const NoteMeta(private: true)));
      await tester.pumpWidget(app(const NotesScreen()));
      await settle(tester);
      await tester.tap(k('notes-menu'));
      await settle(tester);
      await tester.tap(find.text('匯出成文字'));
      await settle(tester);
      expect(k('export-private-hint'), findsOneWidget);
      await tapOn(tester, 'export-copy');
      expect(copied, isNot(contains('秘密')));
      await tester.tap(find.text('關閉'));
      await settle(tester);

      await tester.tap(find.text('寫手札'));
      await settle(tester);
      await tapOn(tester, 'tag-new');
      await tester.enterText(k('tag-name'), '旅行');
      await tapOn(tester, 'tag-add');
      expect(NoteBook(Services.store.prefs, Services.store.notes).customTags, ['旅行']);
      expect(k('tag-旅行'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await w.close(tester);
    });

    testWidgets('bookmarked notes turn up in the yearbook', (tester) async {
      final w = await open(tester, height: 6000);
      await tester.runAsync(() => NoteBook(Services.store.prefs, Services.store.notes)
          .save(const Note(title: '想記住的'), const NoteMeta(bookmark: true)));
      await tester.pumpWidget(app(const YearbookScreen()));
      await settle(tester);
      expect(find.text('夾著星光書籤的手札'), findsOneWidget);
      expect(find.text('想記住的'), findsOneWidget);
      await w.close(tester);
    });

    for (final percent in [115, 130]) {
      testWidgets('everything new fits at $percent% on a narrow phone', (tester) async {
        final w = await open(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        late NoteBook book;
        await tester.runAsync(() async {
          await Services.store.prefs.setTextSize(percent);
          book = NoteBook(Services.store.prefs, Services.store.notes);
          await book.addTag('很長的自訂標籤哦');
          final id = await book.save(Note(title: '很長的標題' * 6, content: '☐ ${'很長的待辦' * 12}', moodCreatureId: 'noah'),
              const NoteMeta(tags: ['日常', '靈感', '備忘', '待辦', '心情'], paper: 'snow', mood: 'story', weather: 'starry', bookmark: true, replyFriend: 'noah', replyLine: '……收著了。餅乾在旁邊，唔。'));
          await book.save(const Note(title: '秘密'), const NoteMeta(private: true));
          await book.trash(await Services.store.notes.save(Note(title: '丟掉的很長標題' * 6)));
          await book.saveDraft(null, const NoteDraft(title: '草稿', content: '', category: 'idea', colorTag: 'cream'));
          expect(id, isPositive);
        });
        Future<void> through() async {
          final lists = find.byWidgetPredicate((x) => x is Scrollable && x.axisDirection == AxisDirection.down);
          for (var i = 0; i < 12 && lists.evaluate().isNotEmpty; i++) {
            await tester.drag(lists.last, const Offset(0, -400), warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 80));
          }
          expect(tester.takeException(), isNull);
        }

        final note = (await tester.runAsync(() => Services.store.notes.list()))!.firstWhere((n) => n.moodCreatureId == 'noah');
        for (final page in [const NotesScreen(), NoteEditor(note: note), const NoteEditor()]) {
          await tester.pumpWidget(KeyedSubtree(key: UniqueKey(), child: app(page)));
          await settle(tester);
          await through();
        }
        await tester.pumpWidget(KeyedSubtree(key: UniqueKey(), child: app(const NotesScreen())));
        await settle(tester);
        await tester.tap(k('notes-menu'));
        await settle(tester);
        await tester.tap(find.text('暫存回收區'));
        await settle(tester);
        await through();
        await tester.tap(k('notes-menu'));
        await settle(tester);
        await tester.tap(find.text('匯出成文字'));
        await settle(tester);
        expect(tester.takeException(), isNull);
        await w.close(tester);
      });
    }
  });
}
