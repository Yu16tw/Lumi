import 'package:flutter/material.dart';

/// LUMI brand palette (art bible §04).
class Lumi {
  static const cream = Color(0xFFFFF4E8);
  static const lavender = Color(0xFFD9C9F2);
  static const pink = Color(0xFFF4D7E5);
  static const blue = Color(0xFFD8E7F5);
  static const vanilla = Color(0xFFF8E4A8);
  static const mint = Color(0xFFD9EBDD);
  static const peach = Color(0xFFF4CDBB);
  static const ink = Color(0xFF3A2B3F);
  static const inkSoft = Color(0xFF6E5C78);
  static const deepLavender = Color(0xFF9C84D6);
}

class AnimClip {
  final String id;
  final String label;
  final int frames;
  final double fps;
  const AnimClip(this.id, this.label, this.frames, this.fps);
}

const clips = <AnimClip>[
  AnimClip('idle', '待機', 12, 10),
  AnimClip('happy', '開心跳', 12, 12),
  AnimClip('sleep', '睡覺', 10, 6),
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

  /// Camera frame of every sprite (`art/renders/legacy6/<id>/frame.json`): world units
  /// covered by the image height, and the frame centre height.
  final double frameSize;
  final double frameCenterZ;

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
  });

  String get dir => 'assets/creatures/$id';
  String view(String v) => '$dir/turn_$v.webp';
  String pose(String p) => '$dir/pose_$p.webp';
  String expr(String e) => '$dir/expr_$e.webp';
  String get avatar => '$dir/avatar.webp';
  String get card => '$dir/card.webp';
  List<String> frames(AnimClip c) =>
      List.generate(c.frames, (i) => '$dir/anim_${c.id}_${i.toString().padLeft(2, '0')}.webp');

  /// Where world ground (z = 0) sits in a sprite, measured from the top, as a
  /// fraction of the sprite height.
  double get groundFromTop => (frameCenterZ + frameSize / 2) / frameSize;
}

const _exprStd = ['default', 'happy', 'surprised', 'shy', 'sad', 'sleepy', 'love', 'curious'];

/// The friend with this id, or the first one if it no longer exists.
Creature creatureById(String id) => creatures.firstWhere((c) => c.id == id, orElse: () => creatures.first);

const creatures = <Creature>[
  Creature(
    id: 'puff',
    name: 'Puff',
    zh: '噗芙',
    title: '學院的迎賓毛球',
    element: '棉花糖雲',
    story: '每天清晨第一個跳到學院大門口迎接大家的粉紅毛球。'
        '它一笑，附近的雲朵就會被染成淡淡的草莓色。'
        '最大的煩惱是：毛太蓬，常常被風吹著滾下坡。',
    traits: ['熱情', '愛笑', '黏人'],
    likes: ['被抱抱', '草莓雲', '滾下草坡'],
    main: Color(0xFFF1B3C7),
    light: Lumi.pink,
    deep: Color(0xFFD9799A),
    expressions: _exprStd,
    frameSize: 3.49,
    frameCenterZ: 0.89,
  ),
  Creature(
    id: 'stella',
    name: 'Stella',
    zh: '星拉',
    title: '鐘塔上的數星星助教',
    element: '星光',
    story: '住在月亮塔頂端，負責在星象課上幫同學們點亮星星。'
        '藍色的捲毛是它收集的一小片夜空，'
        '翅膀在月光下會透出粉、橘、藍三種顏色。',
    traits: ['溫柔', '細心', '有點愛面子'],
    likes: ['流星', '暖暖的熱可可', '整齊的羽毛'],
    main: Color(0xFF8CCBEB),
    light: Lumi.blue,
    deep: Color(0xFF4E9FD0),
    expressions: _exprStd,
    frameSize: 4.02,
    frameCenterZ: 1.69,
  ),
  Creature(
    id: 'luna',
    name: 'Luna',
    zh: '露娜',
    title: '害羞的月光絨球',
    element: '月光',
    story: '一顆像紫色天鵝絨的小圓球，晚上會微微發亮。'
        '臉頰上的紅暈是它的心情溫度計：越害羞就越紅。'
        '兩隻小鰭手總是在不知所措地揮動。',
    traits: ['害羞', '安靜', '超級溫柔'],
    likes: ['月光浴', '被輕輕摸頭', '軟綿綿的枕頭'],
    main: Color(0xFFA685E2),
    light: Lumi.lavender,
    deep: Color(0xFF7A55C8),
    expressions: _exprStd,
    frameSize: 2.80,
    frameCenterZ: 0.87,
  ),
  Creature(
    id: 'mushie',
    name: 'Mushie',
    zh: '蘑希',
    title: '花園的蘑菇守護者',
    element: '森林',
    story: '學院花園的小園丁，長長的白毛裡藏著森林的香氣。'
        '它走過的地方，第二天就會冒出一圈小蘑菇。'
        '大尾巴是它的午睡毯子。',
    traits: ['勤勞', '慢條斯理', '愛照顧人'],
    likes: ['雨後的泥土味', '小紅菇', '午睡'],
    main: Color(0xFFE9DCCB),
    light: Lumi.mint,
    deep: Color(0xFFC2A68A),
    expressions: _exprStd,
    frameSize: 3.22,
    frameCenterZ: 1.27,
  ),
  Creature(
    id: 'fluff',
    name: 'Fluff',
    zh: '芙芙',
    title: '把雲縫成兜帽的小裁縫',
    element: '雲朵',
    story: '在學院的裁縫教室長大，用一朵最蓬鬆的雲替自己縫了一件兜帽。'
        '頭頂的毛球和流蘇是它最得意的作品，'
        '每次開心都會甩來甩去。',
    traits: ['手巧', '好奇', '有點小驕傲'],
    likes: ['軟軟的布料', '毛線球', '溫暖的靴子'],
    main: Color(0xFFF2C2BC),
    light: Lumi.peach,
    deep: Color(0xFFD98C86),
    expressions: _exprStd,
    frameSize: 3.31,
    frameCenterZ: 1.42,
  ),
  Creature(
    id: 'misty',
    name: 'Misty',
    zh: '米絲蒂',
    title: '收集晨露的霧之精靈',
    element: '晨霧',
    story: '每天天亮前在雲邊收集第一滴露水。'
        '捧在手心的那滴水會發出藍光，'
        '滴在枯萎的花上，花就會重新綻放。',
    traits: ['穩重', '善良', '說話輕輕的'],
    likes: ['清晨', '發光的水滴', '安靜的噴泉'],
    main: Color(0xFF9A9BE2),
    light: Lumi.blue,
    deep: Color(0xFF5E7ED2),
    expressions: _exprStd,
    frameSize: 3.34,
    frameCenterZ: 1.17,
  ),
];
