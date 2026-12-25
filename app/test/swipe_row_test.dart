// W2: the swipe row and the undo strip.

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/cues.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/widgets/swipe_row.dart';
import 'package:lumi/widgets/undo_bar.dart';

import 'management_screens.dart';

void main() {
  late List<String> done;
  late SwipeGroup rows;
  setUp(() {
    done = [];
    rows = SwipeGroup();
  });

  SwipeAction act(String name) => SwipeAction(label: name, icon: Icons.check, onPressed: () => done.add(name));

  Widget row(String id) => SwipeRow(
        key: ValueKey(id),
        group: rows,
        leftSwipe: SwipeSide(full: act('完成$id')),
        rightSwipe: SwipeSide(buttons: [act('延後$id'), act('標記$id')], full: act('延後選單$id')),
        child: GestureDetector(
          onTap: () => done.add('打開$id'),
          child: Container(height: 64, color: Colors.white, alignment: Alignment.center, child: Text('列$id')),
        ),
      );

  /// A 400 wide screen, so the threshold of one button side is 160.
  Future<void> show(WidgetTester tester, {bool calm = false, EdgeInsets edges = EdgeInsets.zero}) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(400, 600), disableAnimations: calm, systemGestureInsets: edges),
        child: Scaffold(body: ListView(children: [row('甲'), row('乙'), const SizedBox(height: 900)])),
      ),
    ));
  }

  double left(WidgetTester tester, String id) => tester.getTopLeft(find.text('列$id')).dx;

  /// Moves a finger by [dx] past the slop that starts a drag, without lifting.
  Future<TestGesture> pull(WidgetTester tester, String id, double dx, {Offset? from}) async {
    final g = await tester.startGesture(from ?? tester.getCenter(find.text('列$id')));
    await g.moveBy(Offset(30 * dx.sign, 0));
    await g.moveBy(Offset(dx, 0));
    await tester.pump();
    return g;
  }

  Future<void> swipe(WidgetTester tester, String id, double dx) async {
    final g = await pull(tester, id, dx);
    // held still first, so that no flick is read into it
    await g.up(timeStamp: const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  testWidgets('past the threshold it acts on letting go, not before', (tester) async {
    await show(tester);
    final home = left(tester, '甲');
    final g = await pull(tester, '甲', -180);
    expect(done, isEmpty);
    await g.up();
    await tester.pumpAndSettle();
    expect(done, ['完成甲']);
    expect(left(tester, '甲'), home);
  });

  testWidgets('short of the threshold, or pulled back, nothing happens', (tester) async {
    await show(tester);
    final home = left(tester, '甲');
    await swipe(tester, '甲', -120);
    final g = await pull(tester, '甲', -200);
    await g.moveBy(const Offset(100, 0));
    await g.up();
    await tester.pumpAndSettle();
    expect(done, isEmpty);
    expect(left(tester, '甲'), home);
  });

  testWidgets('half way shows the buttons; all the way does the full action', (tester) async {
    await show(tester);
    final home = left(tester, '甲');
    await swipe(tester, '甲', 100);
    expect(left(tester, '甲'), home + 2 * kSwipeButtonWidth);
    expect(done, isEmpty);
    await tester.tap(find.text('標記甲'));
    await tester.pumpAndSettle();
    expect(done, ['標記甲']);
    expect(left(tester, '甲'), home);
    // two buttons are 144 wide, so the threshold moves out to 176
    await swipe(tester, '甲', 170);
    expect(done, ['標記甲']);
    rows.closeAll();
    await tester.pumpAndSettle();
    await swipe(tester, '甲', 200);
    expect(done, ['標記甲', '延後選單甲']);
  });

  testWidgets('only one row is open, a tap closes it, scrolling closes it', (tester) async {
    await show(tester);
    final home = left(tester, '甲');
    await swipe(tester, '甲', 100);
    await swipe(tester, '乙', 100);
    expect(left(tester, '甲'), home);
    expect(left(tester, '乙'), home + 144);
    await tester.tap(find.text('列乙'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(left(tester, '乙'), home);
    expect(done, isEmpty, reason: 'the tap that closes a row does not open it');
    await tester.tap(find.text('列乙'));
    expect(done, ['打開乙']);
    await swipe(tester, '甲', 100);
    await tester.drag(find.byType(ListView), const Offset(0, -40));
    await tester.pumpAndSettle();
    expect(left(tester, '甲'), home);
  });

  testWidgets('a drag starting in the back gesture area is left alone', (tester) async {
    await show(tester, edges: const EdgeInsets.symmetric(horizontal: 24));
    final home = left(tester, '甲');
    final y = tester.getCenter(find.text('列甲')).dy;
    for (final (x, dx) in [(10.0, 250.0), (390.0, -250.0)]) {
      final g = await pull(tester, '甲', dx, from: Offset(x, y));
      expect(left(tester, '甲'), home);
      await g.up();
      await tester.pumpAndSettle();
    }
    expect(done, isEmpty);
    await swipe(tester, '甲', -200);
    expect(done, ['完成甲']);
  });

  testWidgets('it springs back gently, or at once when motion is turned down', (tester) async {
    await show(tester);
    final home = left(tester, '甲');
    var g = await pull(tester, '甲', -100);
    await g.up(timeStamp: const Duration(seconds: 1));
    var furthest = home;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (left(tester, '甲') > furthest) furthest = left(tester, '甲');
    }
    expect(furthest, greaterThan(home), reason: 'it goes a little past');
    expect(furthest - home, lessThan(16));
    expect(left(tester, '甲'), home);

    await show(tester, calm: true);
    g = await pull(tester, '甲', -100);
    await g.up(timeStamp: const Duration(seconds: 1));
    await tester.pump();
    expect(left(tester, '甲'), home);
  });

  testWidgets('every action is there for a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester);
    final node = tester.getSemantics(find.byType(SwipeRow).first);
    final names = [for (final id in node.getSemanticsData().customSemanticsActionIds!) CustomSemanticsAction.getAction(id)!.label];
    expect(names, unorderedEquals(['完成甲', '延後甲', '標記甲', '延後選單甲']));
    node.owner!.performAction(node.id, SemanticsAction.customAction, CustomSemanticsAction.getIdentifier(const CustomSemanticsAction(label: '完成甲')));
    await tester.pumpAndSettle();
    expect(done, ['完成甲']);
    handle.dispose();
  });

  testWidgets('one tick on crossing the threshold, none with vibration off', (tester) async {
    final felt = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'HapticFeedback.vibrate') felt.add('${c.arguments}'.split('.').last);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    var now = DateTime(2026, 12, 25, 9);
    hapticClock = () => now;
    addTearDown(() => hapticClock = DateTime.now);
    final w = World();
    await w.open(tester);
    await show(tester);

    var g = await pull(tester, '甲', -120);
    expect(felt, isEmpty);
    await g.moveBy(const Offset(-60, 0));
    await g.moveBy(const Offset(-20, 0));
    expect(felt, ['selectionClick']);
    await g.moveBy(const Offset(120, 0));
    await g.up();
    await tester.pumpAndSettle();
    expect(felt, ['selectionClick']);

    felt.clear();
    now = now.add(const Duration(seconds: 1));
    await tester.runAsync(() => Services.store.prefs.setHaptics(false));
    g = await pull(tester, '甲', -200);
    await g.up();
    await tester.pumpAndSettle();
    expect(felt, isEmpty);
    expect(done, ['完成甲']);
    await w.close(tester);
  });

  undoStrip();
}

void undoStrip() => group('undo strip', () {
      late UndoController undo;
      late List<String> done;
      setUp(() {
        undo = UndoController();
        done = [];
      });

      Future<void> show(WidgetTester tester, {bool reader = false, double scale = 1}) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: const Size(360, 640), accessibleNavigation: reader, textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: Column(children: [const Spacer(), UndoBar(controller: undo)])),
          ),
        ));
      }

      UndoNotice notice(String what, {bool extra = false}) => UndoNotice(
            '完成了「$what」',
            onUndo: () => done.add('復原$what'),
            extraLabel: extra ? '留進手札' : null,
            onExtra: extra ? () => done.add('留$what') : null,
          );

      testWidgets('stays six seconds', (tester) async {
        await show(tester);
        undo.show(notice('買菜'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        expect(find.text('復原'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('復原'), findsNothing);
        expect(done, isEmpty);
      });

      testWidgets('only the latest can be taken back, and only once', (tester) async {
        await show(tester);
        undo.show(notice('買菜'));
        await tester.pump(const Duration(seconds: 4));
        undo.show(notice('澆花'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 4));
        expect(find.text('完成了「澆花」'), findsOneWidget, reason: 'a new notice starts the six seconds again');
        expect(find.text('完成了「買菜」'), findsNothing);
        await tester.tap(find.text('復原'));
        await tester.tap(find.text('復原'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(done, ['復原澆花']);
      });

      testWidgets('with a screen reader on it waits', (tester) async {
        await show(tester, reader: true);
        undo.show(notice('買菜'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(minutes: 1));
        expect(find.text('復原'), findsOneWidget);
      });

      testWidgets('a second button, and large letters on a narrow phone', (tester) async {
        await show(tester, scale: 1.3);
        undo.show(notice('把冬天的厚外套送去洗衣店然後順便買牛奶', extra: true));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('留進手札'));
        await tester.pumpAndSettle();
        expect(done, ['留把冬天的厚外套送去洗衣店然後順便買牛奶']);
        expect(undo.current, isNull);
      });
    });
