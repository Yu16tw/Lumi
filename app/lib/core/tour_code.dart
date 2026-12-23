import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'island.dart';
import 'links.dart';
import 'look.dart';

/// The sightseeing code (訪友分享碼): what an island looks like, and nothing
/// else. Pure functions; no database, no preferences, no clock. The encoder can
/// only see a [TourIsland], which has no place for anything private.
const kTourHead = 'LUMITOUR1.';
const kMaxTourChars = 12000;

/// The unpacked size; a code that claims or yields more is refused.
const kMaxTourBytes = 32 * 1024;
const kMaxTourBuildings = 1000;
const kMaxIslandName = 12;
const kDefaultIslandName = '雲海空島';

/// A web link that opens the web version straight on the island. The code sits
/// after `#`, which a browser never sends to the server.
const kTourLinkMark = '#tour=';
String tourLink(String code) => '$kWebPlayUrl$kTourLinkMark$code';

/// The code inside a sightseeing link, or null when [text] holds no link. What
/// comes back is still untrusted: [readTour] checks it like any pasted code.
String? tourCodeInLink(String text) {
  final at = text.indexOf(kTourLinkMark);
  if (at < 0) return null;
  return RegExp(r'[A-Za-z0-9._\-]*').matchAsPrefix(text, at + kTourLinkMark.length)![0];
}

// ------------------------------------------------- frozen tables of the format
// The position in these lists is the number inside a code. Add only at the end;
// never reorder or remove. tour_code_test holds a copy of them.

const kTourTerrain = ['grass', 'cloud', 'water', 'flowers', 'snow', 'plaza', 'moss'];
const kTourPaths = ['stone', 'cobble', 'boardwalk', 'cloud_brick', 'stardust', 'moss', 'snow_pine', 'maple', 'sakura', 'glass'];
const kTourFriends = ['lumia', 'puffy', 'fiona', 'noah', 'milulu', 'yulian', 'nimo', 'vera', 'doris', 'chichiro'];
const kTourTimes = ['auto', 'dawn', 'day', 'dusk', 'night'];
const kTourWeathers = ['auto', 'clear', 'rain', 'mist'];
const kTourLooks = ['none', 'snowy_christmas'];
const kTourBuildings = [
  'cream_cloud_house', 'strawberry_cloud_cottage', 'mint_puff_house', 'moonbeam_loft', 'teapot_house', 'shell_house', //
  'cloud_tent', 'twin_cloud_villa', 'treehouse_nest', 'starlight_dorm', 'bell_tower', 'library_rotunda', 'potion_lab',
  'classroom_hall', 'spellbook_stack', 'star_post_office', 'crystal_lectern', 'scroll_archive', 'music_pavilion',
  'academy_gate', 'magic_greenhouse', 'tulip_bed', 'rose_arch', 'herb_planter', 'sunflower_patch', 'berry_bush',
  'topiary_puff', 'blossom_tree', 'vegetable_garden', 'hanging_planter', 'star_observatory', 'telescope_deck', 'orrery',
  'moon_dial', 'comet_vane', 'constellation_globe', 'star_hourglass', 'aurora_tower', 'planetarium_dome',
  'meteor_catcher', 'cloud_bench', 'tea_gazebo', 'hammock_tree', 'picnic_blanket', 'swing_seat', 'reading_nook',
  'hot_spring', 'nap_pod', 'cafe_cart', 'hearth_firepit', 'moon_lamp', 'star_lantern', 'glowmote_jar', 'crystal_lamp',
  'string_light_arch', 'mushroom_lamp', 'candle_cluster', 'paper_lantern_post', 'mini_lighthouse', 'aurora_orb',
  'stepping_stones', 'cobble_path', 'cloud_bridge', 'petal_path', 'wooden_boardwalk', 'star_tile', 'moss_steps',
  'crystal_path', 'cloud_signpost', 'garden_gate', 'starry_fountain', 'lily_pond', 'waterfall_rock', 'dew_basin',
  'cloud_pond', 'water_wheel', 'rain_cloud_planter', 'bubble_spring', 'brook_bridge', 'wishing_well',
  'puff_strawberry_cushion', 'stella_bell_perch', 'luna_moon_cradle', 'mushie_toadstool_ring', 'fluff_sewing_hut',
  'misty_dew_shrine', 'puff_slide_hill', 'stella_star_tower', 'luna_sleepy_lantern', 'friendship_plaza',
  'floating_teacups', 'giant_book_arch', 'candyfloss_tree', 'clockwork_windmill', 'rainbow_slide', 'bubble_machine',
  'hot_air_balloon', 'music_box', 'dream_carousel', 'kite_stand',
];

// section tags; 5 is kept for the small ornaments of v1.5 (F2 / F3)
const _tIsland = 1, _tZones = 2, _tGround = 3, _tBuildings = 4, _tFriends = 6, _tSky = 7;

class TourError implements Exception {
  final String message;
  TourError(this.message);
  @override
  String toString() => message;
}

/// Everything a code carries.
class TourIsland {
  /// Random, 16 hex letters; says "the same island", not who owns it.
  final String uid;
  final String name;
  final Set<String> unlocked;
  final IslandGround ground;
  final List<Placement> placements;
  final Map<String, math.Point<int>> friends;
  final String time, weather;

  /// How the owner has dressed the island.
  final IslandLook look;

  /// Things the code holds that this version cannot show.
  final int skipped;
  const TourIsland({required this.uid, required this.name, required this.unlocked, required this.ground,
      required this.placements, this.friends = const {}, this.time = 'auto', this.weather = 'auto', this.look = IslandLook.none, this.skipped = 0});

  /// What the game needs to draw it. Starlight, inventory and friendship stay
  /// empty: they are never part of a code.
  IslandSnapshot snapshot() {
    final zones = [for (final z in unlocked) zoneXY(z)];
    double mid(int Function(({int zx, int zy})) f) =>
        zones.isEmpty ? kGrid / 2 : (zones.map(f).reduce((a, b) => a + b) / zones.length + 0.5) * kZoneCells;
    final camX = mid((z) => z.zx), camY = mid((z) => z.zy);
    return IslandSnapshot(unlocked, '', camX, camY, 0.6, const {}, placements, {
      for (final id in kTourFriends)
        id: CreatureState(id, friends[id]?.x ?? camX.floor(), friends[id]?.y ?? camY.floor(), 'idle', 0, null),
    }, 0, ground: ground);
  }
}

/// A name is only ever plain text: no control, line or direction characters.
String cleanIslandName(String raw) {
  final kept = raw.runes.where((r) =>
      !(r < 0x20 || (r >= 0x7f && r < 0xa0) || r == 0x061c || (r >= 0x200b && r <= 0x200f) ||
          (r >= 0x2028 && r <= 0x202e) || (r >= 0x2060 && r <= 0x206f) || (r >= 0xd800 && r <= 0xdfff) || r == 0xfeff));
  final name = String.fromCharCodes(String.fromCharCodes(kept).trim().runes.take(kMaxIslandName)).trim();
  return name.isEmpty ? kDefaultIslandName : name;
}

String newIslandUid([math.Random? random]) {
  final r = random ?? math.Random.secure();
  return [for (var i = 0; i < 8; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}

Uint8List _uidBytes(String uid) =>
    Uint8List.fromList([for (var i = 0; i < 8; i++) int.parse(uid.substring(i * 2, i * 2 + 2), radix: 16)]);
String _hex(List<int> b) => [for (final v in b) v.toRadixString(16).padLeft(2, '0')].join();

String encodeTour(TourIsland t) {
  final out = BytesBuilder();
  void section(int tag, List<int> data) => out
    ..add([tag, data.length >> 8, data.length & 0xff])
    ..add(data);

  section(_tIsland, [..._uidBytes(t.uid), ...utf8.encode(cleanIslandName(t.name))]);
  var mask = 0;
  for (var i = 0; i < kLand.length; i++) {
    if (t.unlocked.contains(kLand[i])) mask |= 1 << i;
  }
  section(_tZones, [mask >> 24 & 0xff, mask >> 16 & 0xff, mask >> 8 & 0xff, mask & 0xff]);
  section(_tGround, [
    for (final z in kLand)
      for (var i = 0; i < kZoneCells * kZoneCells; i++)
        _cellByte(t.ground.at(zoneXY(z).zx * kZoneCells + i % kZoneCells, zoneXY(z).zy * kZoneCells + i ~/ kZoneCells)),
  ]);
  section(_tBuildings, [
    for (final p in t.placements.where((p) => kTourBuildings.contains(p.defId)).take(kMaxTourBuildings)) ...[
      kTourBuildings.indexOf(p.defId), p.x, p.y, (p.flipped ? 1 : 0) | (p.level.clamp(1, 5) << 1),
    ],
  ]);
  section(_tFriends, [
    for (final id in kTourFriends) ...[t.friends[id]?.x ?? 0xff, t.friends[id]?.y ?? 0xff],
  ]);
  // the third byte is only there for a dressed island; older versions read two
  section(_tSky, [
    math.max(0, kTourTimes.indexOf(t.time)),
    math.max(0, kTourWeathers.indexOf(t.weather)),
    if (t.look != IslandLook.none) math.max(0, kTourLooks.indexOf(t.look.key)),
  ]);

  final raw = out.takeBytes();
  // zlib, not gzip: a gzip header would carry the time the code was made
  final packed = const ZLibEncoder().encodeBytes(raw);
  return '$kTourHead${base64Url.encode([raw.length >> 8, raw.length & 0xff, ...sha256.convert(raw).bytes.take(4), ...packed]).replaceAll('=', '')}';
}

int _cellByte(GroundCell c) =>
    math.max(0, kTourTerrain.indexOf(c.terrain.id)) | (c.elevation == 1 ? 8 : 0) | ((c.path == null ? 0 : kTourPaths.indexOf(c.path!.id) + 1) << 4);

/// Reads a pasted code. Everything in it is treated as untrusted; the words of
/// an error never repeat what was pasted.
TourIsland readTour(String text, BuildingCatalog catalog) {
  if (text.length > kMaxTourChars * 2) throw TourError('這段內容太長了，不像是空島分享碼');
  var code = text.replaceAll(RegExp(r'[\s\uFEFF]'), '');
  if (!code.startsWith('{')) code = tourCodeInLink(code) ?? code;
  if (code.startsWith('LUMI1.') || code.startsWith('{')) {
    throw TourError('這是「備份」，不是分享碼。它裡面有你的私人資料，請不要傳給別人；要匯入請到設定');
  }
  if (code.startsWith(kHeartHead)) throw TourError('這是愛心回饋碼，請到「來訪紀念簿」貼上');
  if (!code.startsWith(kTourHead)) throw TourError('這不是空島分享碼');
  if (code.length > kMaxTourChars) throw TourError('這段內容太長了，不像是空島分享碼');
  try {
    return _parse(_unpack(code.substring(kTourHead.length)), catalog);
  } on TourError {
    rethrow;
  } catch (_) {
    throw _broken();
  }
}

TourError _broken() => TourError('分享碼不完整或損壞了，請重新複製整段');

Uint8List _unpack(String body) {
  final bytes = base64Url.decode(base64Url.normalize(body));
  if (bytes.length < 7) throw _broken();
  final length = bytes[0] << 8 | bytes[1];
  if (length > kMaxTourBytes) throw TourError('這段內容太大了，不像是空島分享碼');
  // stops while inflating, so a small code cannot fill the memory
  final raw = _Capped(length);
  const ZLibDecoder().decodeStream(InputMemoryStream(bytes.sublist(6)), raw);
  final data = raw.getBytes();
  if (data.length != length) throw _broken();
  final sum = sha256.convert(data).bytes;
  for (var i = 0; i < 4; i++) {
    if (sum[i] != bytes[2 + i]) throw _broken();
  }
  return data;
}

class _Capped extends OutputMemoryStream {
  final int max;
  _Capped(this.max);
  void _room(int n) {
    if (length + n > max) throw _broken();
  }

  @override
  void writeByte(int value) {
    _room(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _room(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _room(stream.length);
    super.writeStream(stream);
  }
}

TourIsland _parse(Uint8List raw, BuildingCatalog catalog) {
  final sections = <int, Uint8List>{};
  var skipped = 0;
  for (var i = 0; i < raw.length;) {
    if (i + 3 > raw.length) throw _broken();
    final tag = raw[i], n = raw[i + 1] << 8 | raw[i + 2];
    i += 3;
    if (i + n > raw.length) throw _broken();
    if (const {_tIsland, _tZones, _tGround, _tBuildings, _tFriends, _tSky}.contains(tag)) {
      sections[tag] = Uint8List.sublistView(raw, i, i + n);
    } else {
      skipped++; // from a newer version
    }
    i += n;
  }
  final island = sections[_tIsland], zones = sections[_tZones];
  if (island == null || island.length < 8 || zones == null || zones.length < 4) throw _broken();

  final mask = zones[0] << 24 | zones[1] << 16 | zones[2] << 8 | zones[3];
  final unlocked = {
    for (var i = 0; i < kLand.length; i++)
      if (mask >> i & 1 == 1) kLand[i],
  };

  final ground = IslandGround();
  final cells = sections[_tGround] ?? Uint8List(0);
  const perZone = kZoneCells * kZoneCells;
  for (var i = 0; i < cells.length && i < kLand.length * perZone; i++) {
    final b = cells[i];
    if (b == 0) continue;
    final z = zoneXY(kLand[i ~/ perZone]), c = i % perZone;
    final terrain = b & 7, path = b >> 4;
    if (terrain >= kTourTerrain.length || path > kTourPaths.length) skipped++;
    ground.set(z.zx * kZoneCells + c % kZoneCells, z.zy * kZoneCells + c ~/ kZoneCells, GroundCell(
        Terrain.of(terrain < kTourTerrain.length ? kTourTerrain[terrain] : null), b >> 3 & 1,
        path == 0 || path > kTourPaths.length ? null : PathStyle.of(kTourPaths[path - 1])));
  }

  final grid = IslandGrid(catalog: catalog, unlocked: unlocked);
  final b = sections[_tBuildings] ?? Uint8List(0);
  for (var i = 0; i + 4 <= b.length; i += 4) {
    final def = b[i] < kTourBuildings.length ? catalog[kTourBuildings[b[i]]] : null;
    final x = b[i + 1], y = b[i + 2];
    // out of bounds, under cloud or on top of another building: left out.
    // (the ground is not checked here; the owner's editor already did)
    if (def == null || grid.placements.length >= kMaxTourBuildings || grid.check(def, x, y) != PlaceProblem.none) {
      skipped++;
      continue;
    }
    grid.add(Placement(id: i ~/ 4 + 1, defId: def.id, x: x, y: y, flipped: b[i + 3] & 1 == 1, level: (b[i + 3] >> 1 & 7).clamp(1, 5)));
  }

  final f = sections[_tFriends] ?? Uint8List(0);
  final friends = <String, math.Point<int>>{
    for (var i = 0; i < kTourFriends.length && i * 2 + 2 <= f.length; i++)
      if (f[i * 2] < kGrid && f[i * 2 + 1] < kGrid) kTourFriends[i]: math.Point(f[i * 2], f[i * 2 + 1]),
  };
  final sky = sections[_tSky] ?? Uint8List(0);
  String pick(List<String> from, int i) => i < sky.length && sky[i] < from.length ? from[sky[i]] : from.first;

  return TourIsland(
    uid: _hex(island.sublist(0, 8)),
    name: cleanIslandName(utf8.decode(island.sublist(8), allowMalformed: true)),
    unlocked: unlocked,
    ground: ground,
    placements: grid.placements.values.toList(),
    friends: friends,
    time: pick(kTourTimes, 0),
    weather: pick(kTourWeathers, 1),
    look: IslandLook.of(pick(kTourLooks, 2)),
    skipped: skipped,
  );
}

// ---------------------------------------------------------- the heart reply

const kHeartHead = 'LUMIHEART1.';

/// Frozen like the tables above.
const kStickers = ['heart', 'flower', 'star', 'leaf', 'cloud'];

/// "I was on your island": which island, a sticker and a friend. No words, no
/// name, no time. Anyone can make one, so it is never worth anything in the game.
class HeartNote {
  final String islandUid, heartId, sticker, friendId;
  const HeartNote(this.islandUid, this.heartId, this.sticker, this.friendId);
}

String encodeHeart(HeartNote h) {
  final data = [..._uidBytes(h.islandUid), ..._uidBytes(h.heartId), math.max(0, kStickers.indexOf(h.sticker)), math.max(0, kTourFriends.indexOf(h.friendId))];
  return '$kHeartHead${base64Url.encode([...data, ...sha256.convert(data).bytes.take(4)]).replaceAll('=', '')}';
}

HeartNote readHeart(String text) {
  if (text.length > 400) throw TourError('這段內容太長了，不像是愛心回饋碼');
  final code = text.replaceAll(RegExp(r'[\s\uFEFF]'), '');
  if (code.startsWith(kTourHead)) throw TourError('這是空島分享碼，請到「拜訪朋友的島」貼上');
  if (!code.startsWith(kHeartHead)) throw TourError('這不是愛心回饋碼');
  try {
    final b = base64Url.decode(base64Url.normalize(code.substring(kHeartHead.length)));
    if (b.length == 22) {
      final sum = sha256.convert(b.sublist(0, 18)).bytes;
      if (List.generate(4, (i) => sum[i] == b[18 + i]).every((ok) => ok)) {
        // a sticker or friend from a newer version shows as the first one
        return HeartNote(_hex(b.sublist(0, 8)), _hex(b.sublist(8, 16)), kStickers[b[16] < kStickers.length ? b[16] : 0],
            kTourFriends[b[17] < kTourFriends.length ? b[17] : 0]);
      }
    }
  } catch (_) {}
  throw TourError('回饋碼不完整或損壞了，請重新複製整段');
}
