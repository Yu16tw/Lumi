import 'package:flutter/material.dart';

/// LUMI brand palette (art bible §04).
class Lumi {
  static const cream = Color(0xFFFFF4E8);
  static const lavender = Color(0xFFE8D5AE); // 暖木書齋: light brass parchment
  static const pink = Color(0xFFF4D7E5);
  static const blue = Color(0xFFD8E7F5);
  static const vanilla = Color(0xFFF8E4A8);
  static const mint = Color(0xFFD9EBDD);
  static const peach = Color(0xFFF4CDBB);
  static const ink = Color(0xFF3B2A1F);
  static const inkSoft = Color(0xFF675140);
  static const deepLavender = Color(0xFF8A6242); // 暖木書齋: the walnut accent
}

class AnimClip {
  final String id;
  final String label;
  final int frames;
  final double fps;
  const AnimClip(this.id, this.label, this.frames, this.fps);
}

const clips = <AnimClip>[
  AnimClip('idle', '待機', 16, 10),
  AnimClip('happy', '開心跳', 16, 14),
  AnimClip('sleep', '睡覺', 16, 7),
];

const views = <String, String>{
  'front': '正面',
  'three_quarter': '3/4',
  'side': '側面',
  'back': '背面',
};

const poses = <String, String>{
  'idle': '待機',
  'happy': '開心',
  'sleep': '睡覺',
  'interact': '互動',
};

const expressionLabels = <String, String>{
  'default': '招牌表情',
  'joy': '大笑',
  'happy': '開心',
  'surprised': '驚訝',
  'shy': '害羞',
  'sad': '難過',
  'sleepy': '想睡',
  'love': '喜歡',
  'curious': '好奇',
};

/// Friends whose complete picture set has been rendered and exported. Written by
/// `art/pipeline/sync_assets.py`; the others use their portrait.
const animatedFriends = <String>{'lumia', 'puffy', 'fiona', 'noah', 'milulu', 'yulian', 'vera', 'chichiro'};

class Creature {
  final String id;
  final String name;
  final String zh;
  final String title;
  final String element;
  final String story;
  final List<String> traits;
  final List<String> likes;
  final Color main;
  final Color light;
  final Color deep;
  final List<String> expressions;

  /// Camera frame of every sprite (written by `art/pipeline/export_ultra.py`): world
  /// units covered by the image height, the height of the frame centre above the
  /// ground, and where the feet are across the image (0 left .. 1 right).
  final double frameSize;
  final double frameCenterZ;
  final double anchorX;

  const Creature({
    required this.id,
    required this.name,
    required this.zh,
    required this.title,
    required this.element,
    required this.story,
    required this.traits,
    required this.likes,
    required this.main,
    required this.light,
    required this.deep,
    required this.expressions,
    required this.frameSize,
    required this.frameCenterZ,
    this.anchorX = 0.5,
  });

  String get dir => 'assets/creatures/$id';

  /// The full picture set (turning, poses, expressions, loops, four walking
  /// directions) is in the app. Until then the finished portrait stands in, and
  /// the movement comes from the code (see widgets/sprite.dart, island_game.dart).
  bool get moving => animatedFriends.contains(id);
  String get still => '$dir/turn_three_quarter.webp';

  /// Which way the portrait looks, so it can be mirrored to face where it walks.
  bool get stillFacesLeft => const {'noah', 'nimo', 'chichiro'}.contains(id);

  /// Nimo's portrait is asleep: it stays curled up instead of hopping about.
  bool get stillAsleep => id == 'nimo';
  String view(String v) => moving ? '$dir/turn_$v.webp' : still;
  String pose(String p) => moving ? '$dir/pose_$p.webp' : still;
  String expr(String e) => moving ? '$dir/expr_$e.webp' : avatar;
  String get avatar => '$dir/avatar.webp';
  String get card => '$dir/card.webp';
  List<String> frames(AnimClip c) => moving
      ? List.generate(c.frames, (i) => '$dir/anim_${c.id}_${i.toString().padLeft(2, '0')}.webp')
      : [still];

  /// Where world ground (z = 0) sits in a sprite, measured from the top, as a
  /// fraction of the sprite height.
  double get groundFromTop => (frameCenterZ + frameSize / 2) / frameSize;
}

/// The first six friends handed over to the new ten. Their stored friendship,
/// reminders and notes live on with the friend named here (see `adoptFriends`).
const heirOf = <String, String>{
  'puff': 'doris',
  'misty': 'chichiro',
  'mushie': 'puffy',
  'stella': 'fiona',
  'luna': 'yulian',
  'fluff': 'nimo',
};

const _exprStd = ['default', 'happy', 'surprised', 'shy', 'sad', 'sleepy', 'love', 'curious'];

/// The friend with this id, or the first one if it no longer exists.
Creature creatureById(String id) {
  final now = heirOf[id] ?? id; // notifications sent before the update still carry the old ids
  return creatures.firstWhere((c) => c.id == now, orElse: () => creatures.first);
}

const creatures = <Creature>[
  Creature(
    id: 'lumia',
    name: 'Lumia',
    zh: '露米婭',
    title: '抱著光球的守信貓頭鷹',
    element: '珍珠光',
    story: '學院每一封信都會先經過她的翅膀。'
        '懷裡的光球是她從第一道晨光裡撿到的，'
        '夜裡它會變暖，替迷路的信照亮回家的路。',
    traits: ['沉穩', '可靠', '愛操心'],
    likes: ['粉紅雛菊', '剛寫好的信', '抱緊光球'],
    main: Color(0xFFD9A878),
    light: Color(0xFFF6E3CE),
    deep: Color(0xFFA8713F),
    expressions: _exprStd,
    frameSize: 2.090,
    frameCenterZ: 0.951,
    anchorX: 0.4798,
  ),
  Creature(
    id: 'puffy',
    name: 'Puffy',
    zh: '帕菲',
    title: '戴著花環的溫室小園丁',
    element: '花草',
    story: '溫室裡最會睡、也最會照顧花的小熊貓。'
        '頭上的花環每天早上都會自己長出一朵新的花，'
        '手上那片圓葉其實是午餐，常常照顧到一半就被他吃掉。',
    traits: ['溫吞', '愛吃', '好脾氣'],
    likes: ['圓圓的葉子', '剛澆過水的泥土', '曬太陽'],
    main: Color(0xFF9DBDE0),
    light: Color(0xFFE3EEF6),
    deep: Color(0xFF5C83B4),
    expressions: _exprStd,
    frameSize: 2.201,
    frameCenterZ: 1.001,
    anchorX: 0.4200,
  ),
  Creature(
    id: 'fiona',
    name: 'Fiona',
    zh: '菲歐娜',
    title: '點亮花燈的水晶狐狸',
    element: '冰晶花',
    story: '額頭的冰晶花是流星落在雪地裡開出來的。'
        '她走過的地方，路燈會一盞一盞亮起來，'
        '胸前的藍水晶會跟著心情慢慢呼吸。',
    traits: ['溫暖', '愛笑', '有點小浪漫'],
    likes: ['鈴蘭提燈', '亮晶晶的東西', '被說尾巴很蓬'],
    main: Color(0xFFF2B27C),
    light: Color(0xFFFBE3CC),
    deep: Color(0xFFC9762F),
    expressions: _exprStd,
    frameSize: 2.560,
    frameCenterZ: 1.165,
    anchorX: 0.5679,
  ),
  Creature(
    id: 'noah',
    name: 'Noah',
    zh: '諾亞',
    title: '愛打瞌睡的小魔法師',
    element: '星月',
    story: '學院年紀最小的魔法師，帽子比頭還大。'
        '他會站著睡著，法杖上的藍星一閃才把他叫醒，'
        '醒來第一句話總是：「我沒有睡，我在思考。」',
    traits: ['慵懶', '聰明', '嘴硬'],
    likes: ['魔法書', '星星餅乾', '下午三點的打盹'],
    main: Color(0xFF8FA9D8),
    light: Color(0xFFDCE6F6),
    deep: Color(0xFF4A66A8),
    expressions: _exprStd,
    frameSize: 2.923,
    frameCenterZ: 1.330,
    anchorX: 0.4728,
  ),
  Creature(
    id: 'milulu',
    name: 'Milulu',
    zh: '米露露',
    title: '停不下來的小羊角',
    element: '彩虹雲',
    story: '有一對捲捲的小羊角和閃亮的翅膀，'
        '開心時翅膀會自己拍，鈴鐺也跟著響。'
        '大家都說，聽到叮噹聲就知道今天會有好事。',
    traits: ['活潑', '直率', '超愛跳'],
    likes: ['彩虹溜滑梯', '棉花糖', '被搔羊角後面'],
    main: Color(0xFFBDA4E8),
    light: Color(0xFFEDE3FA),
    deep: Color(0xFF7E60BE),
    expressions: _exprStd,
    frameSize: 2.226,
    frameCenterZ: 1.013,
    anchorX: 0.5706,
  ),
  Creature(
    id: 'yulian',
    name: 'Yulian',
    zh: '尤莉安',
    title: '畫月牙的星星棒女孩',
    element: '月光',
    story: '她用星星棒在夜空畫月牙，畫得不滿意就擦掉重來，'
        '所以有些晚上月亮會出來得比較晚。'
        '花籃裡裝的是要送給星星的花。',
    traits: ['夢幻', '細心', '說話輕輕的'],
    likes: ['月光', '小小的花', '安靜的觀星台'],
    main: Color(0xFFC3A6E6),
    light: Color(0xFFEFE4F8),
    deep: Color(0xFF8A62BE),
    expressions: _exprStd,
    frameSize: 2.626,
    frameCenterZ: 1.195,
    anchorX: 0.5064,
  ),
  Creature(
    id: 'nimo',
    name: 'Nimo',
    zh: '妮夢',
    title: '全學院最會睡的薄荷貓',
    element: '夢境',
    story: '頭上的小嫩芽靠她的夢長大，'
        '所以她有非常正當的理由一直睡覺。'
        '要出門時，會有一朵小雲來載她。',
    traits: ['愛睏', '溫柔', '不愛計較'],
    likes: ['午睡繭', '軟軟的雲', '下雨的聲音'],
    main: Color(0xFF9CD3C5),
    light: Color(0xFFDFF2EC),
    deep: Color(0xFF4E9C8A),
    expressions: _exprStd,
    frameSize: 2.249,
    frameCenterZ: 1.023,
    anchorX: 0.5800,
  ),
  Creature(
    id: 'vera',
    name: 'Vera',
    zh: '薇拉',
    title: '守著燭光的說書貓頭鷹',
    element: '燭光',
    story: '每天傍晚點亮玻璃瓶裡的蠟燭，'
        '為睡不著的大家說一個小故事。'
        '她說到一半會眨一隻眼，那代表接下來是祕密。',
    traits: ['溫厚', '幽默', '懂得很多'],
    likes: ['燭光', '舊故事書', '熱熱的茶'],
    main: Color(0xFFB4ACD0),
    light: Color(0xFFECE8F2),
    deep: Color(0xFF75699E),
    expressions: _exprStd,
    frameSize: 2.404,
    frameCenterZ: 1.094,
    anchorX: 0.5800,
  ),
  Creature(
    id: 'doris',
    name: 'Doris',
    zh: '桃莉絲',
    title: '提著燈的粉斗篷小鼠',
    element: '燈火',
    story: '個子很小，膽子也很小，'
        '可是天一黑，她就會披上斗篷替大家提燈帶路。'
        '工坊裡最細的活都是她那雙小手完成的。',
    traits: ['害羞', '勤勞', '其實很勇敢'],
    likes: ['提燈', '草莓點心', '有人走在旁邊'],
    main: Color(0xFFDE9CBC),
    light: Color(0xFFF8E0EA),
    deep: Color(0xFFB05A84),
    expressions: _exprStd,
    frameSize: 2.353,
    frameCenterZ: 1.070,
    anchorX: 0.4494,
  ),
  Creature(
    id: 'chichiro',
    name: 'Chichiro',
    zh: '奇奇洛',
    title: '揹著背包的光蝶旅行家',
    element: '晨霧',
    story: '背包裡裝著走遍雲海收集來的小東西。'
        '那隻藍色光蝶是在晨霧裡迷路時遇到的，'
        '從那天起，牠就一直停在他的手上。',
    traits: ['好奇', '樂觀', '記性很好'],
    likes: ['水邊的小路', '撿到的石頭', '光蝶'],
    main: Color(0xFF9CC0AC),
    light: Color(0xFFE2EEE4),
    deep: Color(0xFF53806A),
    expressions: _exprStd,
    frameSize: 2.160,
    frameCenterZ: 0.983,
    anchorX: 0.5787,
  ),
];
