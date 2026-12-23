// Scenes that only one certain pair of friends plays: ten pairs, every friend in
// two of them. [skitFor] in theatre.dart picks one up when the two meet.

/// [first] speaks the first and third line, [second] answers.
typedef Duet = ({String first, String second, List<List<String>> scenes});

const duets = <Duet>[
  (
    first: 'lumia',
    second: 'noah',
    scenes: [
      ['諾亞，這裡有你的一封信。', '……誰寄的。我才沒有在等。', '是餅乾屑寄的。嗯，在你衣角上。'],
      ['你書裡夾著我寫的便條呢。', '拿來當書籤而已。……唔，剛好而已。', '好，那我下次寫長一點。'],
    ],
  ),
  (
    first: 'noah',
    second: 'vera',
    scenes: [
      ['……那本書的後面，你看過吧。', '呵呵，看過。想聽嗎？', '不准說！……只准說貓有沒有回家。'],
      ['唔，借我一頁書籤。', '這片舊葉子給你，它讀過很多回了。', '哼，那它比你會保密。'],
    ],
  ),
  (
    first: 'vera',
    second: 'chichiro',
    scenes: [
      ['從前有一條路，書上只畫了一半。', '另一半我走過！盡頭有顆圓石頭喔。', '妙。那下回分解，換你來說。'],
      ['你的地圖邊邊，寫了好小的字。', '嘿嘿，是走到那裡想到的事。', '呵呵，那這可是一本遊記了。'],
    ],
  ),
  (
    first: 'chichiro',
    second: 'milulu',
    scenes: [
      ['嘿，我找到一條下坡小路！', '溜下去！溜下去！', '等等我畫個記號……喔，你已經到了。'],
      ['走不走？到橋那邊是三十七步。', '我跳！七步！', '哇，那我的地圖要加一種單位了。'],
    ],
  ),
  (
    first: 'milulu',
    second: 'puffy',
    scenes: [
      ['帕菲！看我跳過你！', '嗯……等一下，我先趴低一點。', '過去了！你是最軟的山！'],
      ['一起跑！一起跑！', '唔……我用滾的，可以嗎？', '滾比賽！咩嗚！'],
    ],
  ),
  (
    first: 'puffy',
    second: 'nimo',
    scenes: [
      ['喔……你的雲，聞起來像棉花糖。', '呼……可以聞，不可以咬喔……', '嗯……那我咬夢裡那一朵。'],
      ['太陽好暖。要不要……一起趴著。', '我已經……趴很久了……', '那我是晚到的那一塊麻糬。'],
    ],
  ),
  (
    first: 'nimo',
    second: 'yulian',
    scenes: [
      ['呼……月亮出來了，叫我一聲……', '噓，它剛剛偷偷看過你了。', '那……幫我跟它說晚安……'],
      ['我夢到星星……掉進枕頭裡。', '難怪今晚少一顆。先借你抱著吧。', '嗯……天亮前還它……'],
    ],
  ),
  (
    first: 'yulian',
    second: 'fiona',
    scenes: [
      ['你聽，星星好像在說話。', '耶，那我把燈調小一點點！', '嗯……這樣，兩邊都看得見了。'],
      ['我畫月牙，少了一點光……', '呀，尾巴借你照！不收錢喔。', '謝謝。那我把你也畫在旁邊。'],
    ],
  ),
  (
    first: 'fiona',
    second: 'doris',
    scenes: [
      ['桃莉絲，你的提燈我幫你擦亮囉！', '那、那個……我縫了個燈套給你。', '耶！燈會穿衣服了！我也想要一件。'],
      ['橋那邊我點了一排燈喔。', '是、是為了我怕黑嗎？', '嘿嘿，是為了好看。你剛好也看得見。'],
    ],
  ),
  (
    first: 'doris',
    second: 'lumia',
    scenes: [
      ['那、那個，這塊草莓點心……給你。', '嗯，你做的？我慢慢吃。', '有、有一邊歪掉了……那邊特別甜。'],
      ['我、我想寫信，可是只想到一句。', '一句就夠了。不急，我幫你捧著。', '那……收信人是你。我先跑了！'],
    ],
  ),
];

/// The duet of two friends in either order, or null.
Duet? duetOf(String a, String b) {
  for (final d in duets) {
    if ((d.first == a && d.second == b) || (d.first == b && d.second == a)) return d;
  }
  return null;
}
