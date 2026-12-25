/// What the wide cover cards say. At most three: the season, the little market
/// and the friends' rooms. Pure Dart, worked out from the date alone.
library;

import '../economy/rules.dart';
import '../festival.dart';

enum CoverKind { season, market, room }

class Cover {
  final CoverKind kind;
  final String title, line;

  /// Who stands on the card, and the building picture beside them.
  final String friend, prop;
  const Cover(this.kind, this.title, this.line, this.friend, this.prop);
}

const _seasonNames = {Festival.spring: '春天', Festival.summer: '夏天', Festival.autumn: '秋天', Festival.winter: '冬天'};

const _seasonLines = {
  Festival.spring: '花慢慢開了。想走走的時候，島上一直有路。',
  Festival.summer: '風把雲吹得很高。找個陰涼處坐一下也好。',
  Festival.autumn: '葉子一片一片換顏色，不急。',
  Festival.winter: '天亮得晚一點。燈先幫你點著。',
};

const _festivalLines = {
  Festival.spring: '草地適合鋪野餐墊了。春花野餐週每年都會回來。',
  Festival.summer: '水面上漂著小燈。夏夜雲泉祭每年都會回來。',
  Festival.autumn: '書攤擺出來了。秋日書香市集每年都會回來。',
  Festival.winter: '雪落得很慢。雪燈節每年都會回來。',
};

/// The cards for [now]. With [festivals] off (the player's setting) the season
/// card only speaks of the season. A friend takes turns on each card by day.
List<Cover> coversFor(DateTime now, {bool festivals = true, bool market = true, bool room = true}) {
  final friends = friendSpecs.keys.toList();
  final day = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(2026)).inDays;
  String friend(int slot) => friends[(day + slot * 3) % friends.length];
  final festival = festivals ? festivalAt(now) : null;
  final season = seasonOf(now);
  return [
    Cover(CoverKind.season, festival?.nameZh ?? _seasonNames[season]!,
        festival == null ? _seasonLines[season]! : _festivalLines[festival]!, friend(0), 'hot_air_balloon'),
    if (market) Cover(CoverKind.market, '雲海小市集', '船今天停在岸邊。想看看就上來，下次也在。', friend(1), 'cafe_cart'),
    if (room) Cover(CoverKind.room, '夥伴小窩', '架上又多擺了一盞小燈。', friend(2), 'reading_nook'),
  ];
}
