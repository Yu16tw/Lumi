import 'dart:ui' as ui;

// The island's decoded-frame cache: LRU within a 256 MB budget (384 MB hard
// cap), 5 s idle disposal, missing frames remembered (silhouette fallback),
// nothing preloaded.

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/texture_cache.dart';

import 'support.dart';

class Img {
  Img(this.key, this.bytes);
  final String key;
  final int bytes;
  bool released = false;
}

class Harness {
  Harness({int budget = 100, int cap = 150, this.size = 40, int maxInFlight = 4}) {
    cache = TextureCache<Img>(
      load: (k) async {
        loads.add(k);
        if (k.startsWith('missing')) return null;
        if (k.startsWith('boom')) throw StateError('corrupt');
        final i = Img(k, size);
        made.add(i);
        return i;
      },
      sizeOf: (i) => i.bytes,
      release: (i) {
        expect(i.released, isFalse, reason: 'released twice: ${i.key}');
        i.released = true;
      },
      budgetBytes: budget,
      maxBytes: cap,
      maxInFlight: maxInFlight,
      clock: clock.call,
    );
  }

  final int size;
  final clock = Clock(DateTime(2026, 12, 21));
  final loads = <String>[];
  final made = <Img>[];
  late final TextureCache<Img> cache;

  Future<Img?> fetch(String k) async {
    cache.get(k);
    await pumpEventQueue();
    return cache.get(k);
  }
}

void main() {
  _shrunkTests();
  test('a page over the island borrows from the budget, oldest pictures first', () async {
    final h = Harness();
    h.cache.beginFrame();
    await h.fetch('a');
    await h.fetch('b');
    expect(h.cache.bytes, 80);
    h.cache.lend(30);
    expect(h.cache.bytes, 40);
    expect(h.cache.contains('b'), isTrue);
    h.cache.lend(0);
    h.cache.beginFrame();
    await h.fetch('a');
    expect(h.cache.bytes, 80);
  });

  test('defaults: 256 MB budget, 384 MB hard cap, 5 s idle', () {
    final c = TextureCache<Img>(load: (_) async => null, sizeOf: (i) => i.bytes, release: (_) {});
    expect(c.budgetBytes, 256 * 1024 * 1024);
    expect(c.maxBytes, 384 * 1024 * 1024);
    expect(c.idleEvict, const Duration(seconds: 5));
    expect(c.length, 0, reason: 'nothing is preloaded');
    expect(textureKey('assets/world/buildings/a/base_00.webp', 2), 'assets/world/buildings/a/base_00.webp@2');
  });

  test('loads on demand: null first (silhouette), image once decoded', () async {
    final h = Harness();
    expect(h.cache.get('a'), isNull);
    expect(h.loads, ['a']);
    h.cache.get('a');
    expect(h.loads, ['a'], reason: 'one decode in flight per key');
    await pumpEventQueue();
    expect(h.cache.get('a')!.key, 'a');
    expect(h.cache.bytes, 40);
  });

  test('over budget the least recently seen image goes first', () async {
    final h = Harness();
    h.cache.beginFrame();
    final a = await h.fetch('a');
    final b = await h.fetch('b');
    h.cache.beginFrame();
    h.cache.get('a'); // a seen again, b not
    final c = await h.fetch('c'); // 120 > 100
    expect(b!.released, isTrue);
    expect(a!.released, isFalse);
    expect(c!.released, isFalse);
    expect(h.cache.bytes, 80);
    expect(h.cache.contains('b'), isFalse);
  });

  test('images on screen this frame stay until the hard cap', () async {
    final h = Harness(budget: 100, cap: 150);
    h.cache.beginFrame();
    for (final k in ['a', 'b', 'c']) {
      await h.fetch(k);
    }
    expect(h.cache.bytes, 120, reason: 'over budget but all on screen: kept');
    await h.fetch('d'); // 160 > 150: oldest goes even though on screen
    expect(h.cache.bytes, lessThanOrEqualTo(150));
    expect(h.made.first.released, isTrue);
  });

  test('idle images are disposed after 5 s', () async {
    final h = Harness();
    final a = await h.fetch('a');
    final b = await h.fetch('b');
    h.clock.now = h.clock.now.add(const Duration(seconds: 3));
    h.cache.get('b');
    h.clock.now = h.clock.now.add(const Duration(seconds: 3));
    h.cache.sweep();
    expect(a!.released, isTrue);
    expect(b!.released, isFalse);
    h.clock.now = h.clock.now.add(const Duration(seconds: 6));
    h.cache.sweep();
    expect(b.released, isTrue);
    expect(h.cache.bytes, 0);
  });

  test('a missing or broken frame is remembered and never retried', () async {
    final h = Harness();
    expect(await h.fetch('missing/base_03.webp'), isNull);
    expect(await h.fetch('boom/base_00.webp'), isNull);
    for (var i = 0; i < 5; i++) {
      h.cache.get('missing/base_03.webp');
      h.cache.get('boom/base_00.webp');
    }
    await pumpEventQueue();
    expect(h.loads.where((k) => k.startsWith('missing')), hasLength(1));
    expect(h.loads.where((k) => k.startsWith('boom')), hasLength(1));
    expect(h.cache.isMissing('missing/base_03.webp'), isTrue);
    h.cache.clearMissing();
    h.cache.get('missing/base_03.webp');
    expect(h.loads.where((k) => k.startsWith('missing')), hasLength(2));
  });

  test('decodes are throttled and prefetch does not touch LRU order', () async {
    final h = Harness(budget: 1000, cap: 1000, maxInFlight: 2);
    for (final k in ['a', 'b', 'c', 'd']) {
      h.cache.request(k);
    }
    expect(h.loads, ['a', 'b'], reason: 'two decodes at a time');
    await pumpEventQueue();
    expect(h.loads, ['a', 'b', 'c', 'd']);
    expect(h.cache.length, 4);
  });

  test('dispose releases everything, including late decodes', () async {
    final h = Harness();
    final a = await h.fetch('a');
    h.cache.get('late');
    h.cache.dispose();
    await pumpEventQueue();
    expect(a!.released, isTrue);
    expect(h.made.every((i) => i.released), isTrue);
    expect(h.cache.get('again'), isNull);
    expect(h.loads, isNot(contains('again')));
  });
}

void _shrunkTests() {
  test('the web way to a smaller picture: right size, right colours, the large one is freed', () async {
    final r = ui.PictureRecorder(), c = ui.Canvas(r);
    c.drawRect(const ui.Rect.fromLTWH(0, 0, 40, 80), ui.Paint()..color = const ui.Color(0xFFFF0000));
    c.drawRect(const ui.Rect.fromLTWH(40, 0, 40, 80), ui.Paint()..color = const ui.Color(0xFF0000FF));
    final big = await r.endRecording().toImage(80, 80);
    for (final down in [2, 4]) {
      final small = shrunk(big.clone(), down);
      expect((small.width, small.height), (80 ~/ down, 80 ~/ down));
      final px = (await small.toByteData())!.buffer.asUint8List(), w = small.width;
      expect(px.sublist(4 * (w * 3 + 2), 4 * (w * 3 + 2) + 4), [255, 0, 0, 255]);
      expect(px.sublist(4 * (w * 3 + w - 3), 4 * (w * 3 + w - 3) + 4), [0, 0, 255, 255]);
      small.dispose();
    }
    final same = big.clone();
    expect(identical(shrunk(same, 1), same), isTrue);
    final given = big.clone();
    shrunk(given, 2);
    expect(given.debugDisposed, isTrue);
  });

  test('pictures held elsewhere count against the same budget', () async {
    final h = Harness();
    h.cache.get('a');
    h.cache.get('b');
    await pumpEventQueue();
    h.cache.beginFrame();
    h.cache.reserved = 40;
    h.cache.sweep();
    expect(h.cache.bytes, 40);
  });

}
