// The bridge between the economy and the screens, and what the game itself
// draws and hit-tests for it.

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/live.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/economy/surprises.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/island/island_game.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
BuildingDef first(String category, int w) => catalog.defs.firstWhere((d) => d.category == category && d.w == w);

void main() {
  late TestEnv env;
  late Database db;
  late Clock clock;
  late IslandRepo island;
  late IslandLife life;

  Future<int> put(BuildingDef d, int x, int y) async {
    await db.execute('INSERT OR REPLACE INTO island_inventory(building_def_id, owned_count, unlocked_at) VALUES(?, 9, 0)', [d.id]);
    return (await island.place(d.id, x, y)).id;
  }

  setUp(() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    await openAround24(db);
    clock = Clock(DateTime(2026, 12, 22, 10));
    island = IslandRepo(db, catalog, clock: clock.call);
    await island.load();
    life = IslandLife(EconomyRepo(db, catalog, clock: clock.call), await testPrefs());
    await life.arrive();
  });
  tearDown(() async {
    life.dispose();
    await db.close();
    await env.dispose();
  });

  test('before the first read everything is empty instead of null', () async {
    final fresh = IslandLife(life.repo, life.prefs);
    expect(fresh.loaded, isFalse);
    expect(fresh.snap.stock.isEmpty, isTrue);
    expect(fresh.level, 1);
    expect(fresh.ready, isEmpty);
    fresh.dispose();
  });

  test('the bar shows the way to the next level; a level-up is celebrated once', () async {
    await db.execute("INSERT OR REPLACE INTO economy_state(key, value) VALUES('xp', ?)", [xpForLevel(4) + (xpForLevel(5) - xpForLevel(4)) ~/ 2]);
    await life.refresh();
    expect(life.level, 4);
    expect(life.levelProgress, closeTo(0.5, 0.01));
    life.takeLevelUp();
    await db.execute("UPDATE economy_state SET value = ? WHERE key = 'xp'", [xpForLevel(6)]);
    await life.refresh();
    expect(life.takeLevelUp(), 6);
    expect(life.takeLevelUp(), isNull);
    await db.execute("UPDATE economy_state SET value = ? WHERE key = 'xp'", [xpForLevel(30) + 999]);
    await life.refresh();
    expect(life.levelProgress, 1);
    expect(life.xpToNext, 0);
  });

  test('resonance: sources, served buildings and the preview before placing agree', () async {
    final house = await put(first('cloud_homes', 2), 20, 20);
    final lamp = first('lighting', 1);
    expect(life.preview(lamp, 22, 20).served, 0, reason: 'the house is not read yet');
    await life.refresh();
    expect(life.preview(lamp, 22, 20).served, 1);
    expect(life.preview(lamp, 26, 20).served, 0);
    expect(life.preview(first('garden', 1), 22, 22).bonus, 0);

    final l = await put(lamp, 22, 20);
    await life.refresh();
    final p = life.building(house)!;
    expect(life.auraSources(p).map((q) => q.placementId), [l]);
    expect(life.served(life.building(l)!).map((q) => q.placementId), [house]);
    expect(life.auraFor(p), closeTo(0.10, 1e-9));
    expect(life.preview(first('garden', 1), 22, 22).bonus, closeTo(0.10, 1e-9));
    // moving the house away: it does not count itself, and loses the lamp
    expect(life.preview(p.def, 30, 30, moving: house).bonus, 0);
    expect(life.building(999), isNull);
  });

  test('ready buildings, progress and a refused trade', () async {
    final house = await put(first('cloud_homes', 2), 20, 20);
    await life.refresh();
    expect(life.ready, isEmpty);
    clock.now = clock.now.add(const Duration(minutes: 30));
    expect(life.progressOf(life.building(house)!), closeTo(0.5, 0.02));
    clock.now = clock.now.add(const Duration(minutes: 31));
    expect(life.ready[house]![Res.cloud], 3);
    var told = 0;
    life.addListener(() => told++);
    await expectLater(life.act((r) => r.collectAll()), throwsA(isA<IslandError>()), reason: 'the circle needs Lv.5');
    expect(told, 1, reason: 'the screens are told also when nothing changed');
    expect(life.ready[house]![Res.cloud], 3, reason: 'nothing was lost');
    expect((await life.act((r) => r.collect(house)))[Res.cloud], 3);
    expect(life.ready, isEmpty);
  });

  test('craftable amounts follow the scarcest material', () async {
    for (final (k, n) in [('dew', 9), ('cloud', 5), ('shard', 1)]) {
      await db.execute('INSERT OR REPLACE INTO resources(key, amount) VALUES(?, ?)', [k, n]);
    }
    await life.refresh();
    expect(life.craftable(recipeById['cloud_candy']!), 2); // 1 dew + 2 clouds
    expect(life.craftable(recipeById['moon_tea']!), 1);
    expect(life.craftable(recipeById['glass_lantern']!), 0);
  });

  test('relaxed rhythm of the settings is used', () async {
    await life.prefs.setIslandRhythm('relaxed');
    expect(life.rhythm, Rhythm.relaxed);
  });

  test('waiting times read naturally', () {
    expect(waitText(0), '現在');
    expect(waitText(61000), '2 分鐘');
    expect(waitText(3600000), '1 小時');
    expect(waitText(5400000), '1 小時 30 分');
  });

  test('the island draws finds, bubbles, levels and floating texts, and finds are easy to hit', () async {
    final ids = [
      for (final (i, c) in ['cloud_homes', 'garden', 'observatory', 'lighting', 'whimsical'].indexed)
        await put(first(c, c == 'lighting' ? 1 : 2), 14 + i * 4, 20),
    ];
    for (final (i, id) in ids.indexed) {
      await db.update('island_placements', {'level': i + 1}, where: 'id = ?', whereArgs: [id]);
    }
    clock.now = clock.now.add(const Duration(hours: 3));
    await life.arrive();
    final snap = await island.load();
    final g = IslandGame(
      catalog: catalog,
      snapshot: snap,
      onPersistCamera: (_, _, _) {},
      onCreatureMoved: (_, _, _) {},
      onInteract: (_, _) async => false,
      loadMeta: (_) async => null,
    )..onGameResize(Vector2(360, 760));
    g
      ..finds = [for (final (i, r) in Res.values.indexed) FoundItem(i + 1, r, 2, 22 + i, 25, i == 3)]
      ..harvests = life.ready
      ..selectedPlacement = ids.first;
    expect(g.harvests, isNotEmpty);
    for (var i = 0; i < 40; i++) {
      g.update(0.05);
    }
    for (final f in g.finds) {
      final at = g.worldToScreen(gridToWorld(f.x + 0.5, f.y + 0.5) - const Offset(0, 14));
      expect(g.findAt(at)!.id, f.id);
    }
    expect(g.findAt(const Offset(-500, -500)), isNull);

    g
      ..popAtPlacement(ids.first, '星露 +3', Res.dew)
      ..popAtCell(24, 24, '稀有！', Res.shard)
      ..popAtPlacement(12345, 'nothing there', Res.dew);
    void draw() {
      final rec = PictureRecorder();
      g.render(Canvas(rec));
      rec.endRecording().dispose();
    }

    draw();
    // the camera glides to the building; a drag of the player takes over
    g.showBuilding(ids.last);
    final from = g.cam;
    g.update(0.3);
    expect(g.cam, isNot(from));
    g.panBy(const Offset(5, 5));
    final held = g.cam;
    g.update(0.3);
    expect(g.cam, held);
    // what can be heard follows the camera
    Map<String, double> at(double x, double y) => (g..cam = gridToWorld(x, y)).soundscape();
    final garden = g.grid.placements[ids[1]]!;
    expect(at(garden.x + 1, garden.y + 1)['amb_garden_windchime'], closeTo(1, 0.05));
    expect(at(garden.x + 5, garden.y + 1)['amb_garden_windchime'], inExclusiveRange(0.05, 0.7));
    expect(at(garden.x + 14, garden.y + 1)['amb_garden_windchime'], 0);
    expect(at(24, 24)['amb_water_fountain'], 0, reason: 'no water on this island');
    expect(at(13, 24)['amb_cloud_mist']!, greaterThan(at(24, 24)['amb_cloud_mist']!));
    // build mode with the resonance range around the ghost
    g
      ..buildMode = true
      ..setGhost(first('water', 2), x: 30, y: 26);
    draw();
    g
      ..zoom = kMinZoom
      ..saver = true;
    draw();
  });

  test('a slow phone never shows friends as dots: the last good frame stays', () async {
    final snap = await IslandRepo(db, catalog).load();
    var now = DateTime(2026, 12, 22);
    final waiting = <(int, Completer<Image?>, Image)>[];
    var step = 0;
    final dot = await () {
      final r = PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 4, 4), Paint());
      return r.endRecording().toImage(4, 4);
    }();
    // every picture takes three rendered frames to arrive, and a rendered frame
    // takes two seconds: by then the animation is long somewhere else
    final cache = TextureCache<Image>(
      load: (_) {
        final c = Completer<Image?>();
        waiting.add((step + 3, c, dot));
        return c.future;
      },
      sizeOf: (_) => 64,
      release: (_) {},
      clock: () => now,
    );
    final g = IslandGame(catalog: catalog, snapshot: snap, onPersistCamera: (_, _, _) {}, onCreatureMoved: (_, _, _) {}, onInteract: (_, _) async => false, textures: cache);
    final a = g.actors.first..idleMeta = const SpriteMeta(anchorX: 160, anchorY: 300, ppu: 100, frames: 12, fps: 10, res: 320);
    final seen = <bool>[];
    for (; step < 60; step++) {
      now = now.add(const Duration(seconds: 2));
      cache.beginFrame();
      a.animT += 2.13;
      seen.add(g.frameOf(a) != null);
      cache.sweep();
      for (final w in waiting.where((w) => w.$1 <= step).toList()) {
        waiting.remove(w);
        w.$2.complete(w.$3);
      }
      await Future<void>.delayed(Duration.zero);
    }
    expect(seen.first, isFalse, reason: 'nothing is loaded at the very beginning');
    expect(seen.skip(12), everyElement(isTrue));
  });
}
