import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data.dart';
import 'notice_ui.dart';
import 'study.dart';

/// Away for longer than this and a friend says hello. The card never says how
/// long it was, and nothing is counted or taken away.
const kWelcomeBackAfter = Duration(hours: 48);

/// Whether to greet: there was an earlier visit and it is more than 48 hours
/// ago. A clock set back simply stays quiet.
bool shouldWelcomeBack(int? lastSeenMs, DateTime now) =>
    lastSeenMs != null && now.difference(DateTime.fromMillisecondsSinceEpoch(lastSeenMs)) > kWelcomeBackAfter;

/// One or two lines per friend, in the voices of docs/writing_style_guide.md.
const kWelcomeLines = <String, List<String>>{
  'lumia': ['嗯，你來了。不急，先坐一下，燈我幫你捧著。', '茶還溫著。想做什麼，等喝完再想也可以。'],
  'puffy': ['嗯……是你喔。我留了一塊餅乾，沒有偷吃。大概。', '喔，你來啦。今天的雲，軟得像剛出爐的麵包。'],
  'fiona': ['呀！你來啦！我剛好點了一盞燈，快來看！', '嘿嘿，歡迎！我攢了好多亮晶晶的小事要說耶。'],
  'noah': ['……唔。來了啊。位子沒人坐，剛好而已。', '呵啊……我只是剛好醒著。……外面風大，進來。'],
  'milulu': ['咩嗚！你來了！抱抱！', '咩！花開了！一起看看！'],
  'yulian': ['噓……你聽，星星在打招呼。', '今晚的風很輕。……你來得剛好。'],
  'nimo': ['……唔，是你呀……枕頭分你一半……呼。', '夢裡剛剛……就在等你開門……呼。'],
  'vera': ['從前從前，有個人推開了門。歡迎回來，這一頁才剛翻開。', '書籤還夾在原來的地方。下回分曉的事，今天慢慢看。'],
  'doris': ['那、那個……歡迎回來。我縫了一個小墊子，你坐坐看？', '啊，你、你來了。線頭剛剛收好，時間正好呢。'],
  'chichiro': ['嘿！你來啦！我發現一條新的小路，走不走？', '嘿，地圖上多畫了一朵雲，帶你去看看？'],
};

/// A random friend and line.
({String friend, String line}) pickWelcome([math.Random? random]) {
  final r = random ?? math.Random();
  final friend = kWelcomeLines.keys.elementAt(r.nextInt(kWelcomeLines.length));
  final lines = kWelcomeLines[friend]!;
  return (friend: friend, line: lines[r.nextInt(lines.length)]);
}

/// The card itself, over a soft veil; a tap outside puts it away too.
class WelcomeBackCard extends StatelessWidget {
  final String friend, line;
  final VoidCallback onIsland, onClose;
  const WelcomeBackCard({super.key, required this.friend, required this.line, required this.onIsland, required this.onClose});

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
          child: GestureDetector(onTap: onClose, child: ColoredBox(color: Wood.walnutDeep.withValues(alpha: 0.35))),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Material(
                  key: const Key('welcome-back'),
                  type: MaterialType.transparency,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    decoration: studyPaper(),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      CompanionFace(creature: friend, expression: 'happy', size: 96),
                      const SizedBox(height: 8),
                      Text('${creatureById(friend).zh}在門口等你',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Lumi.ink)),
                      const SizedBox(height: 10),
                      Text(line,
                          key: const Key('welcome-line'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 15, height: 1.6, color: Lumi.ink)),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(key: const Key('welcome-island'), onPressed: onIsland, child: const Text('收下，回空島看看')),
                      ),
                      TextButton(key: const Key('welcome-stay'), onPressed: onClose, child: const Text('先待在這裡')),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);
}
