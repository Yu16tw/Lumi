// The shared buttons sound once for each tap, and stay silent where the tap
// has a sound of its own.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/ui_sfx.dart';
import 'package:lumi/screens/codex.dart' show RoundBack;
import 'package:lumi/widgets/notice_ui.dart';
import 'package:lumi/widgets/ui.dart';

void main() {
  late List<String> heard;
  late int taps;
  void act() => taps++;

  setUp(() {
    UiSfx.reset();
    heard = [];
    taps = 0;
    UiSfx.output = (id) async => heard.add(id);
  });
  tearDown(UiSfx.reset);

  Future<void> tapOn(WidgetTester tester, Widget w) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: w))));
    await tester.tap(find.byWidget(w));
    await tester.pumpAndSettle();
  }

  final one = <String, Widget Function()>{
    'sfx_btn_tap': () => Pressable(onTap: act, child: const SizedBox(width: 80, height: 80, child: ColoredBox(color: Colors.white))),
    'sfx_btn_tap ': () => PuffyButton(label: '好', onTap: act),
    'sfx_btn_tap  ': () => NoteCard(tint: Colors.white, onTap: act, child: const Text('信')),
    'sfx_btn_toggle': () => SoftChoice(label: '諾亞', selected: false, onTap: act),
    'sfx_btn_tab': () => PillTabs(labels: const ['一'], index: 0, onChanged: (_) => act()),
    'sfx_btn_back': () => RoundBack(onTap: act),
  };
  for (final e in one.entries) {
    testWidgets('${e.value().runtimeType}: one tap, one sound, one action', (tester) async {
      await tapOn(tester, e.value());
      expect(heard, [e.key.trim()]);
      expect(taps, 1);
    });
  }

  testWidgets('sound: null acts in silence', (tester) async {
    await tapOn(tester, PuffyButton(label: '好', sound: null, onTap: act));
    await tapOn(tester, NoteCard(tint: Colors.white, sound: null, onTap: act, child: const Text('信')));
    expect(heard, isEmpty);
    expect(taps, 2);
  });

  testWidgets('a card that cannot be tapped has no sound', (tester) async {
    await tapOn(tester, const NoteCard(tint: Colors.white, child: Text('信')));
    expect(heard, isEmpty);
  });
}
