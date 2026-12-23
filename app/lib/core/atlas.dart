/// 《雲海圖鑑》: one page for each of the 26 pieces of land. Nothing is stored for
/// it: a page is lit when its square is among the unlocked zones of the island,
/// so islands from before light up by themselves.
library;

import 'dart:convert';

import 'package:flutter/services.dart';

import 'land.dart';

const kAtlasAsset = 'assets/world/cloud_atlas_v1.json';

class AtlasPage {
  /// [series] and [friend] are ids; [landmark] is the building drawn on the plate.
  final String zone, name, series, friend, landmark, scene, story, hint;
  const AtlasPage({required this.zone, required this.name, required this.series, required this.friend,
      required this.landmark, required this.scene, required this.story, required this.hint});

  factory AtlasPage.fromJson(Map<String, dynamic> j) => AtlasPage(
        zone: j['zone'] as String,
        name: j['name'] as String,
        series: j['series'] as String,
        friend: j['friend'] as String,
        landmark: j['landmark'] as String,
        scene: j['scene'] as String,
        story: j['story'] as String,
        hint: j['hint'] as String,
      );
}

List<AtlasPage> parseAtlas(String json) {
  final m = jsonDecode(json) as Map<String, dynamic>;
  if (m['format'] != 'lumi-cloud-atlas') throw const FormatException('not a cloud atlas');
  return [for (final p in (m['pages'] as List).cast<Map<String, dynamic>>()) AtlasPage.fromJson(p)];
}

Future<List<AtlasPage>> loadAtlas([AssetBundle? bundle]) async =>
    parseAtlas(await (bundle ?? rootBundle).loadString(kAtlasAsset, cache: false));

/// How to get to a page that is still under the clouds, with the price and the
/// neighbours the island itself plays with.
String unlockClue(String zone, Set<String> unlocked) {
  String names(Iterable<String> zones) => zones.map((z) => '「${zoneNames[z]}」').join('或');
  if (canUnlockZone(zone, unlocked)) {
    final beside = zoneNeighbours(zone).where(unlocked.contains).take(1);
    return '它就在${names(beside)}旁邊。在空島點那片雲，用 ${zoneCost(zone, unlocked)} 星光就能撥開。';
  }
  return '從${names(zoneNeighbours(zone))}那一邊過去，路就會通到這裡。';
}
