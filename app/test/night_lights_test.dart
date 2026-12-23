// Night lights must never flicker: two or more glowing buildings next to each
// other, on a device with little picture memory (iPhone browser: 96 MB) and slow
// decoding. The old rules threw away exactly the picture that was needed next.

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/texture_cache.dart';
import 'package:lumi/island/island_game.dart';
import 'package:lumi/island/loops.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

void main() {
  late TestEnv env;
  late Database db;
  late IslandSnapshot snap;
  setUp(() async {
    env = await TestEnv.create();
    db = await env.open(kDbVersion);
    await openAround24(db);
    snap = await IslandRepo(db, catalog).load();
  });
  tearDown(() async {
    await db.close();
    await env.dispose();
  });

  final glowing = catalog.defs.where((d) => d.hasEmissive).toList()..sort((a, b) => b.w.compareTo(a.w));

  for (final n in [1, 2, 5, 12, 30]) {
    test('$n glowing buildings: light in every frame, picture and light belong together', () async {
      final dot = await () {
        final r = PictureRecorder();
        Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 2, 2), Paint());
        return r.endRecording().toImage(2, 2);
      }();
      final bytes = Expando<int>(), names = Expando<String>();
      final waiting = <(int, String, Completer<Image?>)>[];
      var step = 0, decodes = 0;
      var now = DateTime(2026, 12, 22, 21);
      final cache = TextureCache<Image>(
        budgetBytes: 96 << 20,
        load: (k) {
          decodes++;
          final c = Completer<Image?>();
          waiting.add((step + 3, k, c)); // three rendered frames until a picture is there
          return c.future;
        },
        sizeOf: (i) => bytes[i]!,
        release: (i) => i.dispose(),
        clock: () => now,
      );
      final g = IslandGame(
        catalog: catalog,
        snapshot: snap,
        onPersistCamera: (_, _, _) {},
        onCreatureMoved: (_, _, _) {},
        onInteract: (_, _) async => false,
        textures: cache,
        loadMeta: (a) async => File(a).existsSync() ? File(a).readAsStringSync() : null,
      )..onGameResize(Vector2(390, 760));
      final defs = glowing.take(n).toList();
      for (final d in defs) {
        g.metaFor(d);
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));

      var dark = 0, mixed = 0, looked = 0, late = 0;
      final warm = 60 * 4;
      for (; step < 60 * 10; step++) {
        now = now.add(const Duration(milliseconds: 16));
        cache.beginFrame();
        for (final d in defs) {
          final f = g.loopFrame(d, g.metaFor(d)!, true);
          if (step < warm) continue;
          looked++;
          if (f == null || f.light == null || f.glow < 1) {
            dark++;
            continue;
          }
          final a = RegExp(r'_(\d\d)\.webp').firstMatch(names[f.image]!)![1], b = RegExp(r'_(\d\d)\.webp').firstMatch(names[f.light!]!)![1];
          if (a != b) mixed++;
        }
        if (step == 60 * 7) late = decodes; // thirty loops need a few seconds to arrive
        g.update(1 / 60);
        for (final w in waiting.where((w) => w.$1 <= step).toList()) {
          waiting.remove(w);
          final img = dot.clone();
          final m = RegExp(r'buildings/(\w+)/.*@(\d)').firstMatch(w.$2)!;
          final side = g.metaFor(catalog[m[1]!]!)!.res ~/ int.parse(m[2]!);
          bytes[img] = side * side * 4;
          names[img] = w.$2;
          w.$3.complete(img);
        }
        await Future<void>.delayed(Duration.zero);
      }
      expect(looked, greaterThan(300));
      expect(dark, 0, reason: 'a frame without light is a flicker');
      expect(mixed, 0, reason: 'light of another moment jumps about');
      expect(cache.bytes, lessThanOrEqualTo(96 << 20));
      expect(decodes - late, 0, reason: 'everything fits, nothing is loaded again and again');
      // ignore: avoid_print
      print('$n: ${cache.bytes >> 20} MB, ${g.loops.plans.values.toSet()}');
    });
  }

  test('plans: always within the budget, few buildings stay in full quality', () {
    LoopNeed need(int i, int res, [int frames = 16]) => LoopNeed('b$i', res, frames, lit: true);
    final one = planLoops([need(0, 768)], 96 << 20);
    expect(one['b0'], const LoopPlan(1, 1));
    for (final n in [2, 6, 20, 60, 100]) {
      final needs = [for (var i = 0; i < n; i++) need(i, const [512, 768, 1024][i % 3])];
      final p = planLoops(needs, 96 << 20);
      expect(needs.fold(0, (s, x) => s + p[x.id]!.bytes(x)), lessThanOrEqualTo(96 << 20), reason: '$n');
    }
  });

  test('a smaller plan is taken at once, a larger one only after a calm moment', () {
    final pl = LoopPlanner(96 << 20);
    var t = 0.0;
    void run(double seconds, int n) {
      for (final end = t + seconds; t < end; t += 1 / 60) {
        for (var i = 0; i < n; i++) {
          pl.see(LoopNeed('b$i', 1024, 16, lit: true), t);
        }
        pl.update(t, down: 1, step: 1, still: false);
      }
    }

    run(1, 1);
    final alone = pl.planOf('b0');
    run(0.1, 4);
    expect(pl.planOf('b0').bytes(const LoopNeed('b0', 1024, 16, lit: true)), lessThan(alone.bytes(const LoopNeed('b0', 1024, 16, lit: true))));
    final crowded = pl.planOf('b0');
    run(2, 1);
    expect(pl.planOf('b0'), crowded, reason: 'the others may come back into view');
    run(5, 1);
    expect(pl.planOf('b0'), alone);
  });

  test('glow is added light: the shader never covers what is behind it', () {
    final src = File('shaders/day_night_emissive.frag').readAsStringSync();
    expect(src, contains('b.a);'), reason: 'alpha comes from the building alone, so overlapping halos do not depend on the order');
    final game = File('lib/island/island_game.dart').readAsStringSync();
    expect('.fragmentShader()'.allMatches(game), isEmpty, reason: 'shaders are reused; a new one per frame is never freed on the web');
  });
}
