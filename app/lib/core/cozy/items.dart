/// The 42 things on the little market. Every one is always on the shelf at the
/// same price. Ids are stored in cozy_trinkets / cozy_unlocks: never change or
/// reuse one.
library;

/// [trinket]s are kept in cozy_trinkets; the others in cozy_unlocks, under
/// `kind` = the enum name.
enum CozyKind { trinket, paper, sheet, headwear }

class CozyItem {
  final String id, nameZh;
  final CozyKind kind;

  /// Full price in starlight.
  final int starlight;

  /// The other way to pay: [goodsCount] of the workshop recipe [recipeId],
  /// worth about eight tenths of the starlight price.
  final String recipeId;
  final int goodsCount;
  const CozyItem(this.id, this.nameZh, this.kind, this.starlight, this.recipeId, this.goodsCount);
}

const _t = CozyKind.trinket, _p = CozyKind.paper, _s = CozyKind.sheet, _h = CozyKind.headwear;

const cozyItems = <CozyItem>[
  // ornaments
  CozyItem('trinket_airship', '小飛船模型', _t, 280, 'dew_bouquet', 5),
  CozyItem('trinket_cloud_clock', '雲朵音樂鐘', _t, 280, 'cloud_candy', 9),
  CozyItem('trinket_shell_lamp', '貝殼小燈', _t, 280, 'moon_tea', 4),
  CozyItem('trinket_star_sand', '星砂瓶', _t, 280, 'dew_bouquet', 5),
  CozyItem('trinket_teapot_pot', '茶壺盆栽', _t, 480, 'wish_cake', 5),
  CozyItem('trinket_felt_whale', '羊毛氈小鯨', _t, 480, 'mist_perfume', 4),
  CozyItem('trinket_moon_cushion', '月亮抱枕', _t, 480, 'wish_cake', 5),
  CozyItem('trinket_pinwheel', '紙風車', _t, 480, 'moon_tea', 6),
  CozyItem('trinket_book_tower', '迷你書塔', _t, 780, 'wish_cake', 8),
  CozyItem('trinket_honey_lamp', '蜂蜜罐燈', _t, 780, 'mist_perfume', 7),
  CozyItem('trinket_lily_chime', '鈴蘭風鈴架', _t, 780, 'wish_cake', 8),
  CozyItem('trinket_telescope', '望遠鏡小擺件', _t, 780, 'mist_perfume', 7),
  // letter papers
  CozyItem('paper_sakura', '櫻瓣信紙', _p, 240, 'mist_perfume', 2),
  CozyItem('paper_teatime', '午茶格紋信紙', _p, 240, 'moon_tea', 3),
  CozyItem('paper_cloudsea', '雲海藍信紙', _p, 240, 'dew_bouquet', 4),
  CozyItem('paper_envelope', '舊信封信紙', _p, 240, 'cloud_candy', 8),
  // music sheets: the ten friends' tunes, then the four hours of the day
  CozyItem('sheet_lumia', '露米婭的小曲', _s, 180, 'cloud_candy', 6),
  CozyItem('sheet_puffy', '帕菲的小曲', _s, 180, 'cloud_candy', 6),
  CozyItem('sheet_fiona', '菲歐娜的小曲', _s, 180, 'dew_bouquet', 3),
  CozyItem('sheet_noah', '諾亞的小曲', _s, 180, 'cloud_candy', 6),
  CozyItem('sheet_milulu', '米露露的小曲', _s, 180, 'cloud_candy', 6),
  CozyItem('sheet_yulian', '尤莉安的小曲', _s, 180, 'cloud_candy', 6),
  CozyItem('sheet_nimo', '妮夢的小曲', _s, 180, 'cloud_candy', 6),
  CozyItem('sheet_vera', '薇拉的小曲', _s, 180, 'dew_bouquet', 3),
  CozyItem('sheet_doris', '桃莉絲的小曲', _s, 180, 'wish_cake', 2),
  CozyItem('sheet_chichiro', '奇奇洛的小曲', _s, 180, 'dew_bouquet', 3),
  CozyItem('sheet_dawn', '晨曦曲', _s, 420, 'dew_bouquet', 7),
  CozyItem('sheet_day', '白天曲', _s, 420, 'wish_cake', 4),
  CozyItem('sheet_dusk', '黃昏曲', _s, 420, 'moon_tea', 6),
  CozyItem('sheet_night', '星空曲', _s, 420, 'moon_tea', 6),
  // hair clips (on the shelf once the wardrobe exists)
  CozyItem('clip_ribbon', '緞帶結', _h, 260, 'dew_bouquet', 5),
  CozyItem('clip_crown', '小皇冠夾', _h, 260, 'cloud_candy', 8),
  CozyItem('clip_strawberry', '草莓夾', _h, 260, 'cloud_candy', 8),
  CozyItem('clip_cloud', '雲朵夾', _h, 260, 'dew_bouquet', 5),
  CozyItem('clip_star', '星星夾', _h, 420, 'wish_cake', 4),
  CozyItem('clip_lily', '鈴蘭夾', _h, 420, 'moon_tea', 6),
  CozyItem('clip_butterfly', '蝴蝶夾', _h, 420, 'moon_tea', 6),
  CozyItem('clip_shell', '貝殼夾', _h, 420, 'wish_cake', 4),
  CozyItem('clip_snowflake', '雪花夾', _h, 680, 'mist_perfume', 6),
  CozyItem('clip_leaf', '葉片夾', _h, 680, 'wish_cake', 7),
  CozyItem('clip_teacup', '茶杯夾', _h, 680, 'mist_perfume', 6),
  CozyItem('clip_moonflower', '月光花夾', _h, 680, 'wish_cake', 7),
];

final _byId = {for (final i in cozyItems) i.id: i};

/// Null for an id this version does not know (a newer backup, a removed row).
CozyItem? cozyItem(String? id) => _byId[id];
