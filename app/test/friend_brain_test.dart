// The daily round: every friend in every slot, gatherings, and no walk into
// water or under the clouds.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/bonds.dart';
import 'package:lumi/core/ground.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/island/day_phase.dart';
import 'package:lumi/island/friend_brain.dart';
import 'package:lumi/island/roaming.dart';

void main() {
  final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
  const zones = {'zone_1_1', 'zone_1_2', 'zone_2_1', 'zone_2_2'};

  IslandGrid empty() => IslandGrid(catalog: catalog, unlocked: zones);

  /// One small building of each category, spread over the open land.
  IslandGrid village() {
    var id = 0;
    final seen = <String>{};
    final places = <Placement>[];
    for (final d in catalog.defs) {
      if (d.w != 1 || d.h != 1 || !seen.add(d.category)) continue;
      id++;
      places.add(Placement(id: id, defId: d.id, x: 15 + (id % 5) * 4, y: 15 + (id ~/ 5) * 5, flipped: false, placedAt: 0));
    }
    return IslandGrid(catalog: catalog, unlocked: zones, placements: places);
  }

  test('weather comes before the time of day', () {
    expect(slotOf(DayPhase.night, rain: 0.8, mist: 0.9), RoutineSlot.rain);
    expect(slotOf(DayPhase.dawn, mist: 0.9), RoutineSlot.mist);
    expect(slotOf(DayPhase.dusk, rain: 0.1), RoutineSlot.dusk);
  });

  test('ten friends have a place for all six slots; an empty island is no problem', () {
    expect(friendRoutines.keys.toSet(), kBondFriends.toSet());
    for (final id in kBondFriends) {
      for (final slot in RoutineSlot.values) {
        expect(routineLabel(id, slot), isNotEmpty);
        nextRoutine(id: id, from: const math.Point(20, 20), slot: slot, grid: empty(), rng: math.Random(1));
      }
    }
  });

  test('the same dice give the same walk, always on ground that can be stood on', () {
    final g = village();
    var walks = 0;
    for (final id in kBondFriends) {
      for (final slot in RoutineSlot.values) {
        Stroll? go() => nextRoutine(id: id, from: const math.Point(24, 24), slot: slot, grid: g, rng: math.Random(5));
        final a = go(), b = go();
        expect(a?.way, b?.way);
        if (a == null) continue;
        walks++;
        expect(a.doing, slot.name);
        expect(a.seconds, inInclusiveRange(25, 60));
        final end = a.way.last;
        expect(g.standable(end.x, end.y, floating: friendHabits[id]!.floats), isTrue, reason: '$id ${slot.name}');
        expect(g.isOpen(end.x, end.y), isTrue);
      }
    }
    expect(walks, greaterThan(30));
  });

  test('no more than four share one building', () {
    final g = village();
    final lamp = g.placements.values.firstWhere((p) => catalog[p.defId]!.category == 'lighting');
    final s = nextRoutine(
        id: 'fiona', from: const math.Point(24, 24), slot: RoutineSlot.night, grid: g, rng: math.Random(2), at: List.filled(kGatherCap, lamp.id));
    expect(s?.placement, isNot(lamp.id));
  });

  test('over a whole day every friend visits at least three places', () {
    final g = village();
    for (final (x, y, t) in [(22, 22, Terrain.flowers), (27, 22, Terrain.plaza), (22, 27, Terrain.water), (27, 27, Terrain.cloud)]) {
      g.ground.set(x, y, GroundCell(t, 0, null));
    }
    for (final id in kBondFriends) {
      final seen = <math.Point<int>>{};
      var from = const math.Point(24, 24);
      for (var i = 0; i < 48; i++) {
        final s = nextRoutine(id: id, from: from, slot: RoutineSlot.values[i % 6], grid: g, rng: math.Random(i));
        if (s != null) seen.add(from = s.way.last);
      }
      expect(seen.length, greaterThanOrEqualTo(3), reason: id);
    }
  });

  test('the words: two lines a slot, six secrets and a letter of 300 to 500', () {
    final book = BondBook.parse(File(kBondAsset).readAsStringSync());
    final all = <String>[];
    for (final (i, id) in kBondFriends.indexed) {
      for (final slot in RoutineSlot.values) {
        expect(book.routine(id, slot.name), hasLength(2), reason: '$id ${slot.name}');
        all.addAll(book.routine(id, slot.name));
      }
      expect(book.secrets(id), hasLength(6));
      all.addAll(book.secrets(id));
      expect(book.letter(i).from, id);
      expect(book.letter(i).text.replaceAll('\n', '').length, inInclusiveRange(300, 500), reason: id);
    }
    expect(all.toSet(), hasLength(all.length), reason: 'nothing is said twice');
    expect(book.letter(99).text, isNotEmpty);
  });
}
