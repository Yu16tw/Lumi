// The second batch of Cozy v2 on the island: the cover cards and the four parts
// of the drawer, the little market, the friends' rooms, small wishes and star
// fishing. Every page opens and leads back.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/audio_service.dart';
import 'package:lumi/core/cozy/rooms.dart';
import 'package:lumi/core/cozy/thanks.dart' show WishKind;
import 'package:lumi/core/cozy/wishes.dart';
import 'package:lumi/core/decor.dart';
import 'package:lumi/core/economy/live.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/friend_room.dart';
import 'package:lumi/screens/friend_story.dart';
import 'package:lumi/screens/handbook.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/market.dart';
import 'package:lumi/screens/star_fishing.dart';
import 'package:lumi/widgets/screen_music.dart';

import 'audio_and_settings_test.dart' show FakeAudio, FileBundle, ready;
import 'island_extras_test.dart' show app, gameOf, k, phone, shows, until;
import 'management_screens.dart';

void small(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  Future<World> island(WidgetTester tester, {double text = 1, Future<void> Function(World w)? before}) async {
    final w = World();
    await w.open(tester);
    if (before != null) await tester.runAsync(() => before(w));
    await tester.pumpWidget(app(IslandScreen(catalogJson: catalogJson), text: text));
    await until(tester, () => shows('open-more'), 'the island opens');
    return w;
  }

  Future<void> back(WidgetTester tester, Type page) async {
    await tester.binding.handlePopRoute();
    await until(tester, () => find.byType(page).evaluate().isEmpty, 'back from $page');
    expect(find.byType(IslandScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  /// One friend with one wish of this kind, and nobody else for a while.
  Future<void> Function(World) wishing(WishKind kind) => (w) async {
        final wish = (await WishBook.load()).all.firstWhere((v) => v.kind == kind);
        final now = w.clock().millisecondsSinceEpoch;
        await Services.store.db.insert('visitor_wishes', {'creature_id': wish.friend, 'wish_id': wish.id, 'arrived_at': now});
      };

  Future<int> open() async => (await Services.store.db.query('visitor_wishes', where: 'granted_at IS NULL')).length;

  testWidgets('360 x 640 at 130%: four parts, scrolls to the last entry, no new red dots', (tester) async {
    small(tester);
    final w = await island(tester, text: 1.3);
    await tester.tap(k('open-more'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(shows('cover-cards'), isTrue);
    for (final t in ['照顧小島', '玩一下', '收藏', '設定']) {
      expect(find.text(t), findsOneWidget);
    }
    for (final id in ['open-wishes', 'open-market', 'play-starfishing', 'decor-shelf']) {
      expect(find.descendant(of: k(id), matching: find.byType(Badge)), findsNothing, reason: id);
    }
    await tester.scrollUntilVisible(k('toggle-ambience'), 300, scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byWidgetPredicate((x) => x is Scrollable && x.axisDirection == AxisDirection.down)).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getRect(k('toggle-ambience')).bottom, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
    await w.close(tester);
  });

  testWidgets('更多 → market and star fishing open and lead back', (tester) async {
    phone(tester);
    final w = await island(tester);
    await openFromMore(tester, 'open-market');
    await until(tester, () => shows('market-starlight'), 'the shelf is there');
    await back(tester, MarketScreen);
    await openFromMore(tester, 'play-starfishing');
    await until(tester, () => shows('fishing-intro'), 'the line is ready');
    await back(tester, StarFishingScreen);
    await w.close(tester);
  });

  testWidgets('the three cover cards lead to the seasons, the market and a room', (tester) async {
    phone(tester);
    final w = await island(tester);
    Future<void> tapCard(String kind, int swipes) async {
      await tester.tap(k('open-more'));
      await until(tester, () => shows('cover-cards'), 'the drawer');
      await tester.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < swipes; i++) {
        await tester.drag(k('cover-cards'), const Offset(-300, 0));
        for (var n = 0; n < 12; n++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
      }
      await tester.tap(k('cover-$kind'));
      await tester.pump(const Duration(milliseconds: 600));
    }

    await tapCard('season', 0);
    await until(tester, () => find.byType(HandbookScreen).evaluate().isNotEmpty, 'the chapter of the seasons');
    await back(tester, HandbookScreen);
    await tapCard('market', 1);
    await until(tester, () => shows('market-starlight'), 'the market');
    await back(tester, MarketScreen);
    await tapCard('room', 2);
    await until(tester, () => shows('friend-room'), 'a room');
    await back(tester, FriendRoomScreen);
    await w.close(tester);
  });

  testWidgets('friend story → room; an ornament set in a room leaves the island', (tester) async {
    phone(tester);
    final w = await island(tester, before: (w) async {
      await Services.store.db.insert('cozy_trinkets', {'item_id': 'trinket_airship', 'theme': 'market', 'obtained_at': 1, 'grid_x': 21, 'grid_y': 25});
    });
    final game = gameOf(tester);
    await until(tester, () => game.decor.any((d) => d.id == 'trinket_airship' && d.placed), 'it stands on the island');
    await openFromMore(tester, 'open-friends');
    await until(tester, () => shows('friend-list'), 'ten friends');
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const FriendStoryScreen(id: 'noah')));
    await until(tester, () => shows('open-room'), 'the story has a door');
    expect(find.text('去諾亞的小窩坐坐'), findsOneWidget);
    await tester.tap(k('open-room'));
    await until(tester, () => shows('room-spot-0'), 'the room');
    await tester.runAsync(() async {
      final d = (await DecorRepo(Services.store.db).load()).singleWhere((d) => d.id == 'trinket_airship');
      await RoomRepo(Services.store.db).put('noah', 0, d);
    });
    nav.popUntil((r) => r.isFirst);
    await until(tester, () => game.decor.every((d) => !d.placed), 'the island knows at once');
    expect(tester.takeException(), isNull);
    await w.close(tester);
  });

  testWidgets('the heart beside a friend opens its wish; sitting together brings the postcard', (tester) async {
    phone(tester);
    final w = await island(tester, before: wishing(WishKind.sit));
    final game = gameOf(tester);
    await until(tester, () => game.wishers.isNotEmpty, 'a friend waits');
    final friend = game.wishers.single, bond = Services.store.bonds[friend] ?? 0;
    final a = game.actor(friend)!;
    game.flyTo(a.x, a.y);
    for (var i = 0; i < 80; i++) {
      game.update(0.05);
    }
    await tester.pump(const Duration(milliseconds: 100));
    final at = game.wishBubbles.single.at;
    await tester.tapAt(at);
    await until(tester, () => shows('wish-sheet') && find.text('陪牠坐一下').evaluate().isNotEmpty, 'its wish');
    await tester.tap(find.text('陪牠坐一下'));
    await until(tester, () => shows('thanks-card'), 'the postcard');
    await tester.binding.handlePopRoute();
    await until(tester, () => game.wishers.isEmpty, 'nobody waits any more');
    expect(Services.store.bonds[friend], greaterThanOrEqualTo(bond + kWishAffinity));
    expect(await tester.runAsync(open), 0);
    await w.close(tester);
  });

  testWidgets('a wish to play or for a picture stays when nothing was done', (tester) async {
    phone(tester);
    final w = await island(tester, before: (w) async {
      await wishing(WishKind.play)(w);
      await wishing(WishKind.photo)(w);
    });
    final game = gameOf(tester);
    await until(tester, () => game.wishers.isNotEmpty, 'friends wait');
    await openFromMore(tester, 'open-wishes');
    await until(tester, () => find.text('去玩一局').evaluate().isNotEmpty, 'the wish to play');
    await tester.ensureVisible(find.text('去玩一局').first);
    await tester.tap(find.text('去玩一局').first);
    await until(tester, () => shows('wish-play-starfishing'), 'which game');
    await tester.tap(k('wish-play-starfishing'));
    await until(tester, () => shows('fishing-intro'), 'the game');
    await back(tester, StarFishingScreen);
    await tester.pump(const Duration(seconds: 1));

    await openFromMore(tester, 'open-wishes');
    await until(tester, () => find.text('拍一張').evaluate().isNotEmpty, 'the wish for a picture');
    await tester.ensureVisible(find.text('拍一張').first);
    await tester.tap(find.text('拍一張').first);
    await until(tester, () => shows('camera-close'), 'the camera');
    await tester.tap(k('camera-close'));
    await until(tester, () => shows('open-more'), 'the island again');
    expect(shows('thanks-card'), isFalse);
    expect(await tester.runAsync(open), 2);
    // and the friends can still be asked
    await openFromMore(tester, 'open-wishes');
    await until(tester, () => shows('wish-sheet'), 'they wait');
    expect(tester.takeException(), isNull);
    await w.close(tester);
  });

  testWidgets('a sheet from the market is played in a room', (tester) async {
    phone(tester);
    final w = World();
    await w.open(tester);
    final sound = FakeAudio();
    await tester.runAsync(() async {
      final audio = AudioService(Services.store.prefs, sound, clock: w.clock.call);
      await audio.init(bundle: FileBundle(), bundled: ready);
      await audio.setVolume(AudioTrack.bgm, 100);
      Services.audio = audio;
      for (final id in ['sheet_dawn', 'sheet_noah']) {
        await Services.store.db.insert('cozy_unlocks', {'item_id': id, 'kind': 'sheet', 'obtained_at': 1});
      }
    });
    await tester.pumpWidget(app(const FriendRoomScreen(id: 'noah'), text: 1.3));
    await until(tester, () => shows('room-play-sheet_dawn') && shows('room-play-sheet_noah'), 'both can be asked for');
    await tester.ensureVisible(k('room-play-sheet_dawn'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(k('room-play-sheet_dawn'));
    await until(tester, () => sound.lanes.values.any((l) => l.$1.contains('bgm_dawn_main')), 'the piece plays');
    expect(tester.takeException(), isNull);
    Services.audio!.dispose();
    await w.close(tester);
  });

  testWidgets('new pages have their own music', (tester) async {
    final w = World();
    await w.open(tester);
    expect(musicOfScreen(const MarketScreen()), 'bgm_market');
    expect(musicOfScreen(const FriendRoomScreen(id: 'noah')), 'bgm_cozy');
    expect(musicOfScreen(StarFishingScreen(life: IslandLife(w.eco, Services.store.prefs))), 'bgm_play');
    expect(minigameNames.keys, containsAll(Minigame.values));
    await w.close(tester);
  });
}
