// Little scenes between two friends, and the notes they drop into the mailbox.
// Only words and timing live here; the island and the mailbox show them.

import 'dart:math' as math;

import '../island/day_phase.dart';
import 'duets.dart';

/// How a friend talks: ways to start, to answer and to say goodbye, and two
/// things that are very much its own (for the notes).
class Voice {
  final List<String> open, reply, close, note;
  const Voice(this.open, this.reply, this.close, this.note);
}

const friendVoices = <String, Voice>{
  'lumia': Voice(
    ['路上沒著涼吧？', '我剛好在送信，順路看看你'],
    ['嗯，我記下來了', '別擔心，交給我'],
    ['早點回去休息喔', '信我會收好的'],
    ['今天的信我數了三遍，一封沒少。嗯，你也記得喝水。', '粉紅雛菊開了一朵。我替你多看了一眼。'],
  ),
  'puffy': Voice(
    ['你聞，泥土香香的', '要不要一起曬太陽？'],
    ['好呀，慢慢來', '唔……先吃一口再說'],
    ['我去澆水囉', '留一片圓葉子給你'],
    ['葉子今天圓圓的，看著看著就餓了。你吃飯了嗎？', '曬了一下午……整隻都暖暖的。分你一點喔。'],
  ),
  'fiona': Voice(
    ['你看我的尾巴蓬不蓬！', '燈一亮，你就會笑喔'],
    ['嘻嘻，被你發現了', '那要一起看嗎？'],
    ['晚點幫你留一盞燈', '亮晶晶的給你'],
    ['撿到一顆亮亮的小石頭，想第一個給你看。', '鈴蘭提燈今天特別好看。你走過的時候，它晃了一下喔。'],
  ),
  'noah': Voice(
    ['我才不是特地來找你的', '這頁魔法……算了，明天再看'],
    ['哼，勉強可以', '我、我本來就知道'],
    ['要睡了，別吵', '餅乾留一塊給我'],
    ['我沒有在想你，只是餅乾多了一塊。你要的話就拿去。', '下午三點的盹很重要。你也該歇一下，聽到沒。'],
  ),
  'milulu': Voice(
    ['跳過來！跳過來！', '我剛剛溜了三次滑梯！'],
    ['走走走！', '再一次再一次！'],
    ['我先衝囉！', '下次比賽！'],
    ['跳超高，差點摸到雲！下次換你喔，咩嗚！', '棉花糖色的天空耶！快抬頭看！'],
  ),
  'yulian': Voice(
    ['月亮好像聽得見……', '我畫了一彎小月牙'],
    ['嗯……輕輕的就好', '謝謝你，我很喜歡'],
    ['晚安，走慢一點', '願你有個軟軟的夢'],
    ['剛剛畫月牙，筆停了一下……是想到你了。', '觀星台很安靜。想安靜的時候，來坐一下吧。'],
  ),
  'nimo': Voice(
    ['呼……是你呀', '這朵雲很軟，要躺嗎？'],
    ['嗯，都可以喔', '不急不急'],
    ['我再睡五分鐘……', '晚安，雖然還很亮'],
    ['睜眼……看到你走過去。就安心……又睡了……', '聽說快下雨了。下雨的聲音很好睡，你也早點躺下吧。'],
  ),
  'vera': Voice(
    ['有一個故事，聽不聽？', '蠟燭還長，坐一會兒'],
    ['這我在書上讀過', '呵呵，有意思'],
    ['且聽下回分解', '茶要涼了，先走一步'],
    ['舊書裡掉出一片去年的葉子。有些事放著放著，就變好看了。', '我泡了一壺熱茶，故事講到一半。等你有空再接著說。'],
  ),
  'doris': Voice(
    ['那個……一起走好嗎？', '我、我提燈照你'],
    ['嗯！我可以的', '有你在就不怕了'],
    ['我去忙一下下', '回來再找你喔'],
    ['我今天自己走過那座橋了。有一點點怕，可是走過去了。', '草莓點心做好了，放在老地方。你慢慢來就好。'],
  ),
  'chichiro': Voice(
    ['我發現一條新小路！', '你猜我撿到什麼？'],
    ['哇，記下來了！', '一定很好玩'],
    ['下一站出發', '回來跟你說'],
    ['水邊有一塊扁扁的石頭，很適合發呆。我幫你記住位置了。', '光蝶今天飛得很低。我追了一段，想到可以跟你說。'],
  ),
};

/// One thing said in a scene: who (0 or 1) and what.
typedef SkitLine = ({int who, String line});

/// How often a pair with scenes of its own plays one of them.
const kDuetChance = 0.7;

/// Three turns: one starts, the other answers, the first says goodbye.
List<SkitLine> skitFor(String a, String b, math.Random rng) {
  final duet = duetOf(a, b);
  if (duet != null && rng.nextDouble() < kDuetChance) {
    final lines = duet.scenes[rng.nextInt(duet.scenes.length)];
    final lead = duet.first == a ? 0 : 1;
    return [for (final (i, line) in lines.indexed) (who: i == 1 ? 1 - lead : lead, line: line)];
  }
  String pick(List<String> l) => l[rng.nextInt(l.length)];
  final va = friendVoices[a], vb = friendVoices[b];
  if (va == null || vb == null) return const [];
  return [(who: 0, line: pick(va.open)), (who: 1, line: pick(vb.reply)), (who: 0, line: pick(va.close))];
}

// ------------------------------------------------------------------ notes

const noteFriends = ['lumia', 'puffy', 'fiona', 'noah', 'milulu', 'yulian', 'nimo', 'vera', 'doris', 'chichiro'];
const _hours = <DayPhase, String>{
  DayPhase.dawn: '清晨的雲是粉色的。',
  DayPhase.day: '今天的風很輕。',
  DayPhase.dusk: '黃昏了，影子變得好長。',
  DayPhase.night: '星星出來了。',
};

/// A note is stored as one number: who wrote it, at what hour, which of the two.
int noteCode(String friend, DayPhase phase, int variant) => noteFriends.indexOf(friend) * 100 + phase.index * 10 + variant;

/// Two or three short sentences. Unknown numbers give a gentle stand-in.
({String friend, String text}) noteOf(int code) {
  final i = code ~/ 100, p = code ~/ 10 % 10, v = code % 10;
  if (i < 0 || i >= noteFriends.length || p >= DayPhase.values.length) return (friend: 'lumia', text: '路過這裡，跟你打聲招呼。');
  final friend = noteFriends[i], note = friendVoices[friend]!.note;
  return (friend: friend, text: '${_hours[DayPhase.values[p]]}${note[v % note.length]}');
}

/// Notes are rare on purpose: one in [gap] at most, and never while one is unread.
const kNoteGapMs = 20 * 3600 * 1000;
