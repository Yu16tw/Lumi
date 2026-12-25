// The friends' little rooms: an ornament is in one place only, a failure moves
// nothing, and the page fits a small phone with large text.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cozy/items.dart';
import 'package:lumi/core/cozy/rooms.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/decor.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/island/decor_layer.dart';
import 'package:lumi/screens/friend_room.dart';
import 'package:lumi/widgets/room_painter.dart';
import 'package:lumi/widgets/study.dart';
import 'package:sqflite/sqflite.dart';

import 'support.dart';

void main() {
  late TestEnv env;
  late Database db;

  Future<void> own() async {
    await db.insert('friend_keepsakes',
        {'item_id': 'keepsake_noah', 'creature_id': 'noah', 'obtained_at': 1, 'grid_x': 20, 'grid_y': 21});
    await db.insert('festival_souvenirs', {'item_id': 'noel_sled', 'festival': 'winter', 'obtained_at': 2});
    await db.insert('cozy_trinkets', {'item_id': 'trinket_airship', 'theme': 'market', 'obtained_at': 3});
  }

  Future<DecorItem> item(String id) async => (await DecorRepo(db).load()).firstWhere((d) => d.id == id);

  Future<void> open() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    await own();
  }

  Future<void> shut() async {
    await db.close();
    await env.dispose();
  }

  group('data', () {
    setUp(open);
    tearDown(shut);

    test('ten places: six on the floor, two shelves, a desk and a sill', () {
      expect(kRoomSpots, hasLength(10));
      expect(kRoomSpotAt, hasLength(10));
      int count(SpotKind k) => kRoomSpots.where((s) => s == k).length;
      expect([for (final k in SpotKind.values) count(k)], [6, 2, 1, 1]);
    });

    test('into a room it leaves the island; onto the island it leaves the room', () async {
      final rooms = RoomRepo(db);
      await rooms.put('lumia', 0, await item('keepsake_noah'));
      expect((await item('keepsake_noah')).placed, isFalse);
      expect((await rooms.places())['keepsake_noah']!.room, 'lumia');

      await DecorRepo(db).place(await item('keepsake_noah'), 30, 31);
      expect((await item('keepsake_noah')).placed, isTrue);
      expect(await rooms.places(), isEmpty);
    });

    test('one room and one place at a time, and the place holds one thing', () async {
      final rooms = RoomRepo(db);
      await rooms.put('lumia', 0, await item('keepsake_noah'));
      await rooms.put('noah', 6, await item('keepsake_noah'));
      var at = await rooms.places();
      expect(at, hasLength(1));
      expect((at['keepsake_noah']!.room, at['keepsake_noah']!.spot), ('noah', 6));

      await rooms.put('noah', 6, await item('trinket_airship'));
      at = await rooms.places();
      expect(at.keys, ['trinket_airship']);
      expect((await item('keepsake_noah')).placed, isFalse, reason: 'put away, not lost');

      await rooms.flip('trinket_airship');
      expect((await rooms.places())['trinket_airship']!.flipped, isTrue);
      await rooms.remove('trinket_airship');
      expect(await rooms.places(), isEmpty);
    });

    test('a failure half way leaves it where it was', () async {
      final rooms = RoomRepo(db);
      await db.execute("CREATE TRIGGER boom BEFORE INSERT ON room_items BEGIN SELECT RAISE(ABORT, 'no'); END");
      await expectLater(rooms.put('lumia', 0, await item('keepsake_noah')), throwsA(isA<DatabaseException>()));
      final d = await item('keepsake_noah');
      expect((d.x, d.y), (20, 21));

      await db.execute('DROP TRIGGER boom');
      await rooms.put('lumia', 0, d);
      await db.execute("CREATE TRIGGER boom BEFORE DELETE ON room_items BEGIN SELECT RAISE(ABORT, 'no'); END");
      await expectLater(DecorRepo(db).place(await item('keepsake_noah'), 30, 31), throwsA(isA<DatabaseException>()));
      expect((await item('keepsake_noah')).placed, isFalse);
      expect((await rooms.places())['keepsake_noah']!.spot, 0);
    });

    test('something the player does not own cannot be put anywhere', () async {
      const ghost = DecorItem(DecorSource.trinket, 'trinket_felt_whale', 'market');
      await expectLater(RoomRepo(db).put('lumia', 0, ghost), throwsStateError);
      expect(await db.query('room_items'), isEmpty);
      expect(() => RoomRepo(db).put('lumia', 10, ghost), throwsArgumentError);
    });

    test('rooms leave the other ornaments on the island where they are', () async {
      await db.update('festival_souvenirs', {'grid_x': 5, 'grid_y': 6});
      await RoomRepo(db).put('lumia', 0, await item('trinket_airship'));
      final keep = await item('keepsake_noah'), sled = await item('noel_sled');
      expect((keep.x, keep.y, sled.x, sled.y), (20, 21, 5, 6));
    });

    test('every ornament has a name', () async {
      expect(decorName(await item('noel_sled')), '小木雪橇');
      expect(decorName(await item('trinket_airship')), '小飛船模型');
      expect(decorName(await item('keepsake_noah')), '小擺飾');
    });
  });

  testWidgets('the twelve market ornaments each have their own drawing', (tester) async {
    final keys = [for (final i in cozyItems.where((i) => i.kind == CozyKind.trinket)) i.id];
    expect(keys, hasLength(12));
    final seen = <String>{};
    await tester.runAsync(() async {
      for (final id in [...keys, 'unknown']) {
        final boundary = GlobalKey();
        await tester.pumpWidget(Center(
            child: RepaintBoundary(key: boundary, child: DecorThumb(DecorItem(DecorSource.trinket, id, 'market'), size: 52))));
        final image = await (boundary.currentContext!.findRenderObject()! as dynamic).toImage();
        final bytes = await image.toByteData();
        seen.add(String.fromCharCodes(bytes!.buffer.asUint8List()));
        image.dispose();
      }
    });
    expect(seen, hasLength(13));
  });

  group('page', () {
    Future<void> show(WidgetTester tester, {String friend = 'lumia', int hour = 22}) async {
      tester.view.physicalSize = const Size(360, 640) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await open();
        final store = makeStore(db, await testPrefs(), FakeBackend(), Clock(DateTime(2026, 12, 25, hour)));
        await store.load();
        Services.store = store;
      });
      await tester.pumpWidget(MaterialApp(
        theme: studyTheme(),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!),
        home: FriendRoomScreen(id: friend),
      ));
      await settle(tester);
    }

    Future<void> done(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(shut);
    }

    testWidgets('choose, turn and put away at 360x640 with large text', (tester) async {
      await show(tester);
      expect(find.text('露米婭的小窩'), findsOneWidget);
      await tester.tap(find.byKey(const Key('room-spot-4')));
      await settle(tester);
      expect(find.text('在島上'), findsOneWidget);
      await tester.tap(find.byKey(const Key('room-pick-keepsake_noah')));
      await settle(tester);
      expect(find.byKey(const Key('room-item-keepsake_noah')), findsOneWidget);

      await tester.tap(find.byKey(const Key('room-spot-4')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('room-remove')));
      await settle(tester);
      expect(find.byKey(const Key('room-item-keepsake_noah')), findsNothing);
      expect(tester.takeException(), isNull);
      await done(tester);
    });

    testWidgets('a friend with one single picture, and a whisper', (tester) async {
      await show(tester, friend: 'puffy', hour: 9);
      await tester.tap(find.byKey(const Key('room-friend')));
      await settle(tester);
      expect(find.text('點我一下，跟你說句悄悄話'), findsNothing);
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  });
}

/// The idle loop never settles, so time is moved along by hand.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}
