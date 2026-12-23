// Sharing carries nothing private, and visiting writes nothing into the
// visitor's own save.

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/notes.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/tour_code.dart';
import 'package:lumi/core/visits.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/island_camera.dart';
import 'package:lumi/screens/visit.dart';

import 'island_extras_test.dart' show app, k, phone, shows, until;
import 'management_screens.dart';

Future<String> dump() async {
  final db = Services.store.db;
  final out = <String, Object>{};
  for (final t in await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name")) {
    out['${t['name']}'] = await db.query('${t['name']}');
  }
  final sp = Services.store.prefs.sp;
  out['prefs'] = {for (final key in (sp.getKeys().toList()..sort())) key: '${sp.get(key)}'};
  return jsonEncode(out);
}

Future<void> openMore(WidgetTester tester, String entry) async {
  await tester.tap(k('open-more'));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.ensureVisible(k(entry));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(k(entry));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('a shared code holds the island and nothing private', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.runAsync(() async {
      final store = Services.store;
      await store.prefs.sp.setString('nickname', '祕密暱稱');
      await store.saveReminder(store.draft(categoryKey: 'custom')
          .copyWith(title: '祕密提醒', description: '祕密內容', med: const MedInfo(name: '祕密藥名', dosage: '7', unit: '祕密單位')));
      await store.notes.save(const Note(title: '祕密手札', content: '祕密心事'));
    });
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson)));
    await until(tester, () => shows('open-more') && shows('harvest-all'), 'the island opens');
    await openMore(tester, 'share-island');
    await until(tester, () => shows('share-copy'), 'share dialog');
    await tester.tap(k('share-copy'));
    await until(tester, () => copied != null, 'code copied');

    final bytes = base64Url.decode(base64Url.normalize(copied!.substring(kTourHead.length)));
    final raw = const ZLibDecoder().decodeBytes(Uint8List.sublistView(bytes, 6));
    final words = utf8.decode(raw, allowMalformed: true);
    for (final secret in ['祕密', '小米', 'nickname', 'reminder']) {
      expect(words.contains(secret), isFalse, reason: secret);
    }
    // the white list: only these sections exist, each of a fixed kind
    final tags = <int, int>{};
    for (var i = 0; i < raw.length; i += 3 + (raw[i + 1] << 8 | raw[i + 2])) {
      tags[raw[i]] = raw[i + 1] << 8 | raw[i + 2];
    }
    expect(tags.keys, [1, 2, 3, 4, 6, 7]);
    expect(tags[1], 8 + utf8.encode(kDefaultIslandName).length, reason: 'number and name only');
    expect((tags[2], tags[3], tags[6], tags[7]), (4, 26 * 144, 20, 2));
    expect(readTour(copied!, catalog).placements.length, 3);

    // the link is the very same code behind "#", so it can carry nothing more
    final code = copied!;
    await tester.tap(k('share-link'));
    await until(tester, () => copied != code, 'link copied');
    expect(copied, tourLink(code));
    expect(Uri.parse(copied!).fragment, 'tour=$code');
    expect(Uri.parse(copied!).query, isEmpty);
    for (final secret in ['祕密', Uri.encodeComponent('祕密'), '小米', 'nickname']) {
      expect(copied!.contains(secret), isFalse, reason: secret);
    }
    await tester.tap(find.text('關閉'));
    await tester.pump(const Duration(milliseconds: 500));
    await w.close(tester);
  });

  testWidgets('visit, pet, look around, photograph and leave: the own save is untouched', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    final theirs = encodeTour(TourIsland(uid: 'ab' * 8, name: '朋友的島', unlocked: {'zone_2_2', 'zone_2_3'}, ground: IslandGround(), placements: const [
      Placement(id: 1, defId: 'teapot_house', x: 30, y: 30),
    ]));
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson)));
    await until(tester, () => shows('open-more') && shows('harvest-all'), 'the island opens');

    await openMore(tester, 'visit-island');
    await until(tester, () => shows('visit-code'), 'visit dialog');
    await tester.enterText(k('visit-code'), 'not a code');
    await tester.tap(k('visit-go'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(k('visit-error'), findsOneWidget);

    await tester.enterText(k('visit-code'), theirs);
    await tester.tap(k('visit-go'));
    await until(tester, () => shows('visit-banner') && find.byType(IslandScreen).evaluate().isEmpty, 'arrived, own island closed');
    // whatever leaving the own island saved (its camera) is in before the snapshot
    await tester.pump(const Duration(seconds: 1));
    final before = await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return dump();
    });

    expect(find.text('正在拜訪：朋友的島'), findsOneWidget);
    final state = tester.state<VisitScreenState>(find.byType(VisitScreen));
    final game = state.game;
    expect(game.grid.placements.values.single.defId, 'teapot_house');
    expect(game.sightseeing, isTrue);
    for (final a in game.actors) {
      await tester.runAsync(() => game.pet(a));
    }
    await tester.drag(k('visit-surface'), const Offset(80, 60));
    await tester.tapAt(const Offset(180, 400));
    await tester.longPressAt(const Offset(180, 380));
    game.zoomAt(1.4, const Offset(180, 380));
    await tester.tap(k('visit-camera'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(IslandCamera), findsOneWidget);
    await tester.tap(k('camera-close'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(await tester.runAsync(dump), before, reason: 'nothing written while visiting');

    // a sticker and a bookmark write their own two tables, nothing else
    await tester.tap(k('visit-sticker'));
    await until(tester, () => shows('sticker-star'), 'picker');
    await tester.tap(k('sticker-star'));
    await until(tester, () => shows('heart-code'), 'reply code');
    await tester.tap(k('heart-close'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(k('visit-keep'));
    await until(tester, () => find.text('已收藏').evaluate().isNotEmpty, 'kept');
    final was = jsonDecode(before!) as Map<String, dynamic>;
    final is_ = jsonDecode((await tester.runAsync(dump))!) as Map<String, dynamic>;
    expect([for (final t in is_.keys) if (jsonEncode(is_[t]) != jsonEncode(was[t])) t]..remove('sqlite_sequence'), ['visit_hearts', 'visited_islands']);

    await tester.tap(k('visit-home'));
    await until(tester, () => shows('harvest-all') && find.byType(VisitScreen).evaluate().isEmpty, 'home again');
    await w.close(tester);
  });

  testWidgets('small phone, large text: visit controls, stickers and the visit book fit', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    await tester.runAsync(() async {
      await Services.store.prefs.setMinimapOpen(true);
      final visits = VisitsRepo(Services.store.db);
      final me = await visits.profile();
      for (var i = 0; i < 12; i++) {
        await visits.receive(encodeHeart(HeartNote(me.uid, '$i'.padLeft(16, '0'), kStickers[i % 5], kTourFriends[i % 10])));
        await visits.keep(SavedIsland('$i'.padLeft(16, '0'), '很長很長的朋友島名稱喔$i', 'x'));
      }
    });
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: 1.5));
    await until(tester, () => shows('open-more') && shows('harvest-all'), 'the island opens');
    await openMore(tester, 'visit-book');
    await until(tester, () => shows('heart-input'), 'the book opens');
    await tester.enterText(k('heart-input'), 'nonsense');
    await tester.ensureVisible(k('heart-take'));
    await tester.tap(k('heart-take'));
    await until(tester, () => shows('heart-message'), 'a gentle refusal');
    await tester.ensureVisible(find.text('看更早的'));
    await tester.tap(find.text('關閉'));
    await tester.pump(const Duration(milliseconds: 500));

    await openMore(tester, 'visit-island');
    await until(tester, () => shows('visit-code'), 'visit dialog');
    await tester.enterText(k('visit-code'), encodeTour(TourIsland(uid: 'cd' * 8, name: '朋友的島名字很長很長喔', unlocked: {'zone_2_2'}, ground: IslandGround(), placements: const [])));
    await tester.tap(k('visit-go'));
    await until(tester, () => shows('visit-sticker'), 'arrived');
    // the shelf is full: keeping asks which one makes way
    await tester.tap(k('visit-keep'));
    await until(tester, () => shows('replace-${'3'.padLeft(16, '0')}'), 'which one');
    await tester.ensureVisible(k('replace-${'3'.padLeft(16, '0')}'));
    await tester.tap(k('replace-${'3'.padLeft(16, '0')}'));
    await until(tester, () => find.text('已收藏').evaluate().isNotEmpty, 'kept');
    await tester.tap(k('visit-home'));
    await until(tester, () => shows('harvest-all'), 'home again');
    await w.close(tester);
  });
}
