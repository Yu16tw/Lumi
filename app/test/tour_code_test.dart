// The sightseeing code: round trip, hostile input, frozen number tables.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup_code.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/tour_code.dart';
import 'package:lumi/core/weather.dart';
import 'package:lumi/data.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

/// A code around any bytes, as an unfriendly sender could make it.
String codeOf(List<int> raw, {int? claim}) {
  final n = claim ?? raw.length;
  return '$kTourHead${base64Url.encode([n >> 8, n & 0xff, ...sha256.convert(raw).bytes.take(4), ...const ZLibEncoder().encodeBytes(raw)])}';
}

List<int> section(int tag, List<int> data) => [tag, data.length >> 8, data.length & 0xff, ...data];
final island1 = section(1, [1, 2, 3, 4, 5, 6, 7, 8, ...utf8.encode('島')]);
final zones1 = section(2, [0x03, 0xff, 0xff, 0xff]);

TourIsland full() {
  final ground = IslandGround();
  var i = 0;
  for (final z in kLand) {
    final c = zoneXY(z);
    for (final t in Terrain.values) {
      ground.set(c.zx * 12 + i % 12, c.zy * 12 + t.index, GroundCell(t, i % 2, i % 11 == 0 ? null : PathStyle.values[i % 11 - 1]));
      i++;
    }
  }
  final grid = IslandGrid(catalog: catalog, unlocked: {...kLand});
  var id = 1;
  for (var y = 12; y < 60 && grid.placements.length < 120; y += 4) {
    for (var x = 12; x < 60 && grid.placements.length < 120; x += 4) {
      final d = catalog.defs[(id * 7) % catalog.defs.length];
      if (grid.check(d, x, y) == PlaceProblem.outOfBounds || grid.check(d, x, y) == PlaceProblem.cloud) continue;
      grid.add(Placement(id: id, defId: d.id, x: x, y: y, flipped: id.isOdd, level: id % 5 + 1));
      id++;
    }
  }
  return TourIsland(uid: newIslandUid(math.Random(1)), name: '星星島', unlocked: {...kLand}, ground: ground,
      placements: grid.placements.values.toList(), friends: const {'noah': math.Point(30, 40), 'nimo': math.Point(31, 40)}, time: 'dusk', weather: 'rain');
}

List<String> shape(Iterable<Placement> p) => [for (final b in p) '${b.defId} ${b.x} ${b.y} ${b.flipped} ${b.level}']..sort();

void main() {
  test('round trip: every cell, building, friend and the sky come back', () {
    for (final t in [
      full(),
      TourIsland(uid: '00' * 8, name: '', unlocked: {...kFirstZones}, ground: IslandGround(), placements: const []),
    ]) {
      final code = encodeTour(t);
      expect(code.length, lessThanOrEqualTo(kMaxTourChars));
      final r = readTour(code, catalog);
      expect(r.uid, t.uid);
      expect(r.name, t.name.isEmpty ? kDefaultIslandName : t.name);
      expect(r.unlocked, t.unlocked);
      expect(r.ground.cells, t.ground.cells);
      expect(shape(r.placements), shape(t.placements));
      expect(r.friends, t.friends);
      expect((r.time, r.weather), (t.time, t.weather));
      expect(r.skipped, 0);
    }
  });

  test('wrapped lines and spaces from a chat app are fine', () {
    final code = encodeTour(full());
    final wrapped = [for (var i = 0; i < code.length; i += 40) code.substring(i, math.min(i + 40, code.length))].join('\r\n ');
    expect(readTour('\uFEFF  $wrapped\n', catalog).name, '星星島');
  });

  test('damaged codes are refused gently, and never crash', () {
    final code = encodeTour(full());
    final r = math.Random(3);
    for (var i = 0; i < 300; i++) {
      final at = kTourHead.length + r.nextInt(code.length - kTourHead.length);
      final bad = [
        code.substring(0, at),
        '${code.substring(0, at)}${code[at] == 'A' ? 'B' : 'A'}${code.substring(at + 1)}',
        '$kTourHead${base64Url.encode(List.generate(r.nextInt(200), (_) => r.nextInt(256)))}',
      ][i % 3];
      try {
        // a changed last letter may only touch padding bits: then it is the same island
        expect(readTour(bad, catalog).name, '星星島');
      } on TourError catch (e) {
        expect(e.message, isNot(contains(bad.length > 20 ? bad.substring(10, 20) : '\u0000')));
      }
    }
    for (final bad in ['', 'hello', kTourHead, '$kTourHead!!!!', 'x' * 100000, '$kTourHead${'A' * 20000}']) {
      expect(() => readTour(bad, catalog), throwsA(isA<TourError>()));
    }
  });

  test('false lengths and compression bombs stop early', () {
    final raw = [...island1, ...zones1];
    expect(readTour(codeOf(raw), catalog).name, '島');
    for (final claim in [0, raw.length - 1, raw.length + 1, 40000]) {
      expect(() => readTour(codeOf(raw, claim: claim), catalog), throwsA(isA<TourError>()), reason: '$claim');
    }
    final bomb = codeOf(Uint8List(8 * 1000 * 1000), claim: 100);
    expect(bomb.length, lessThan(2 * kMaxTourChars));
    expect(() => readTour(bomb, catalog), throwsA(isA<TourError>()));
  });

  test('unknown sections and buildings, overlaps and out of bounds are left out and counted', () {
    final code = codeOf([
      ...island1,
      ...zones1,
      ...section(99, [1, 2, 3]),
      // a house, the same cells again, an unknown building, off the grid
      ...section(4, [0, 30, 30, 2, 0, 30, 30, 2, 250, 40, 40, 2, 0, 200, 200, 2]),
    ]);
    final r = readTour(code, catalog);
    expect(r.placements.map((p) => p.defId), ['cream_cloud_house']);
    expect(r.skipped, 4);
  });

  test('a name is only plain text, at most twelve signs', () {
    expect(cleanIslandName('  雲\n朵\u202E島\u200B\u0007  '), '雲朵島');
    expect(cleanIslandName('一二三四五六七八九十甲乙丙丁'), '一二三四五六七八九十甲乙');
    expect(cleanIslandName('\u2066\u2069'), kDefaultIslandName);
  });

  test('the two kinds of code point each other the right way', () {
    expect(() => readTour('LUMI1.abc', catalog), throwsA(isA<TourError>().having((e) => e.message, 'message', contains('備份'))));
    expect(() => readBackup(encodeTour(full())), throwsA(isA<BackupError>().having((e) => e.message, 'message', contains('拜訪'))));
  });

  test('frozen number tables: append only', () {
    expect(kTourTerrain.join(','), 'grass,cloud,water,flowers,snow,plaza,moss');
    expect(kTourPaths.join(','), 'stone,cobble,boardwalk,cloud_brick,stardust,moss,snow_pine,maple,sakura,glass');
    expect(kTourWeathers, WeatherChoice.values.map((w) => w.name));
    expect(kTourFriends.join(','), 'lumia,puffy,fiona,noah,milulu,yulian,nimo,vera,doris,chichiro');
    expect(sha256.convert(utf8.encode(kTourBuildings.join(','))).toString(), '6bf5d97e59a9d14ad41ed5b6d892d2da50bbb445d37fff896ebb493a5532770e');
    // everything that exists has a number
    expect(kTourTerrain.toSet(), containsAll(Terrain.values.map((t) => t.id)));
    expect(kTourPaths.toSet(), containsAll(PathStyle.values.map((p) => p.id)));
    expect(kTourFriends.toSet(), containsAll(creatures.map((c) => c.id)));
    expect(kTourBuildings.toSet(), containsAll(catalog.defs.map((d) => d.id)));
    expect(kTourBuildings.length, lessThan(256));
  });
}
