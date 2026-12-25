// "The Music Box on the Clouds": layered music, its blend from one time of day
// to the next, and the friends' motifs.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/audio_service.dart';
import 'package:lumi/core/prefs.dart';

import 'audio_and_settings_test.dart' show FakeAudio, FileBundle, ready;
import 'support.dart';

void main() {
  late FakeAudio fake;
  late Prefs prefs;
  late DateTime now;

  Future<AudioService> service({Duration crossfade = const Duration(milliseconds: 2400), DateTime? at}) async {
    now = at ?? DateTime(2026, 12, 23, 12);
    final a = AudioService(prefs, fake, crossfade: crossfade, motifDelay: Duration.zero, clock: () => now);
    await a.init(bundle: FileBundle(), bundled: ready);
    addTearDown(a.dispose);
    return a;
  }

  /// Time passes, for the clock and for the fades alike.
  Future<void> pass(AudioService a, Duration d) async {
    now = now.add(d);
    await a.advance(d);
  }

  setUp(() async {
    fake = FakeAudio();
    prefs = await testPrefs();
    await prefs.setAudioVolume('bgm', 100);
    await prefs.setAudioVolume('sfx', 100);
  });

  double heard(String layer) => fake.lanes[layer == 'main' ? 'bgm/0' : 'bgm/0/$layer']!.$2;

  test('a piece starts all its layers at the same moment', () async {
    final a = await service(crossfade: Duration.zero);
    await a.scene('day');
    expect(fake.released.single, ['bgm/0', 'bgm/0/bed', 'bgm/0/pulse']);
    expect([heard('main'), heard('bed'), heard('pulse')], [1.0, 1.0, 1.0]);
    await a.scene('dusk', manual: true);
    expect(fake.released.last, hasLength(2), reason: 'no beat in the evening');
  });

  test('building softens the bed; from 19:00 to 06:00 the beat rests but keeps running', () async {
    final a = await service();
    await a.scene('day');
    await pass(a, const Duration(seconds: 3));
    await a.setBuilding(true);
    await pass(a, const Duration(milliseconds: 400));
    expect(heard('bed'), lessThan(1.0));
    expect(heard('bed'), greaterThan(0.501));
    await pass(a, const Duration(seconds: 1));
    expect([heard('main'), heard('bed'), heard('pulse')], [1.0, closeTo(0.501, 1e-9), 1.0]);
    await a.setBuilding(false);
    await pass(a, const Duration(seconds: 1));
    expect(heard('bed'), 1.0);

    now = DateTime(2026, 12, 23, 19);
    await pass(a, const Duration(seconds: 1));
    expect(heard('pulse'), closeTo(0.5, 1e-6), reason: 'two seconds to go');
    await pass(a, const Duration(seconds: 2));
    expect(heard('pulse'), 0.0);
    expect(fake.lanes, contains('bgm/0/pulse'), reason: 'muted, not stopped, or it would come back out of step');
    now = DateTime(2026, 12, 24, 6);
    await pass(a, const Duration(seconds: 3));
    expect(heard('pulse'), 1.0);
  });

  test('a piece that starts at night has no beat from the first note', () async {
    final a = await service(at: DateTime(2026, 12, 23, 22));
    await a.scene('dawn');
    await pass(a, const Duration(seconds: 3));
    expect(heard('pulse'), 0.0);
  });

  test('the clock moving on waits for the phrase, blends inside the opening gate and notes the time', () async {
    final a = await service();
    await a.scene('day');
    await pass(a, const Duration(seconds: 3));
    await a.scene('dusk'); // 3 s into a phrase of 6.67 s
    expect(fake.lanes.keys.where((k) => k.startsWith('bgm/1')), isEmpty);
    await pass(a, const Duration(seconds: 3));
    expect(fake.lanes.keys.where((k) => k.startsWith('bgm/1')), isEmpty);
    await pass(a, const Duration(milliseconds: 700));
    expect(fake.lanes['bgm/1']!.$1, endsWith('bgm_dusk_main.ogg'));
    for (var i = 0; i < 40; i++) {
      await pass(a, const Duration(milliseconds: 100));
    }
    expect({for (final l in fake.lanes.values.where((l) => l.$1.contains('/bgm/'))) l.$1.contains('dusk')}, {true}, reason: 'the old piece is stopped');
    final f = a.fades.single;
    expect((f.from, f.to, f.result), ('bgm_day', 'bgm_dusk', 'done'));
    expect(f.actual.inMilliseconds, inInclusiveRange(3100, 3600));
    expect(f.waited.inMilliseconds, closeTo(3700, 50));
    expect('$f', startsWith('audio fade day>dusk target=3.20s actual=3.'));
  });

  test('a time picked by hand changes at once; slow, interrupted and cut are told apart', () async {
    final a = await service();
    await a.scene('day');
    await pass(a, const Duration(seconds: 3));
    await a.scene('night', manual: true);
    expect(fake.lanes['bgm/1']!.$1, endsWith('bgm_night_main.ogg'));
    now = now.add(const Duration(seconds: 2)); // the phone was busy: the clock ran on
    await pass(a, const Duration(seconds: 3));
    expect((a.fades.last.result, a.fades.last.target), ('slow', const Duration(milliseconds: 2400)));

    await a.scene('day', manual: true);
    await pass(a, const Duration(seconds: 1));
    await a.scene('dusk', manual: true);
    expect(a.fades.last.result, 'interrupted');
    await a.setActive(false);
    expect(a.fades.last.result, 'cut');
    await a.setActive(true);
    await pass(a, const Duration(seconds: 1));
    expect({for (final l in fake.lanes.values.where((l) => l.$1.contains('/bgm/'))) l.$1.contains('dusk')}, {true});
  });

  test('a layer that wandered off is put back beside the tune', () async {
    final a = await service();
    await a.scene('day');
    fake.positions.addAll({'bgm/0': const Duration(seconds: 20), 'bgm/0/bed': const Duration(milliseconds: 19980), 'bgm/0/pulse': const Duration(milliseconds: 19700)});
    await a.surroundings(const {});
    expect(fake.seeks, [('bgm/0/pulse', const Duration(seconds: 20))]);
  });

  test('motifs: one at a time, the order finished > scene > pat, and never too often', () async {
    final a = await service();
    await a.scene('day');
    await pass(a, const Duration(seconds: 3));
    await a.motif('lumia', MotifMoment.pet);
    expect(fake.motifs.single, ('assets/audio/motifs/motif_lumia.ogg', 1.0));
    await pass(a, const Duration(milliseconds: 200));
    expect(heard('main'), closeTo(0.631, 1e-3), reason: 'the tune makes room');
    expect(heard('bed'), 1.0);
    await a.motif('puffy', MotifMoment.pet); // busy, same rank
    expect(fake.motifs, hasLength(1));
    await a.motif('doris', MotifMoment.commission); // cuts in
    expect(fake.motifStops, 1);
    expect(fake.motifs.last.$1, endsWith('motif_doris.ogg'));
    await a.motif('noah', MotifMoment.skit); // lower than what is playing
    expect(fake.motifs, hasLength(2));
    await pass(a, const Duration(seconds: 5));
    await pass(a, const Duration(seconds: 1));
    expect(heard('main'), 1.0);
    await a.motif('noah', MotifMoment.skit); // under 8 s since the last one
    expect(fake.motifs, hasLength(2));
    await a.motif('noah', MotifMoment.commission); // a finished reminder always sounds
    expect(fake.motifs, hasLength(3));
    await pass(a, const Duration(seconds: 20));
    await a.motif('lumia', MotifMoment.pet); // the same friend again within a minute
    expect(fake.motifs, hasLength(3));
    await pass(a, const Duration(seconds: 40));
    await a.motif('lumia', MotifMoment.pet);
    expect(fake.motifs, hasLength(4));
    now = DateTime(2026, 12, 23, 20);
    await a.motif('vera', MotifMoment.commission);
    expect(fake.motifs.last.$2, closeTo(0.708, 1e-9), reason: 'softer at night');
    await prefs.setAudioMuted(true);
    await pass(a, const Duration(seconds: 20));
    await a.motif('vera', MotifMoment.commission);
    expect(fake.motifs, hasLength(5));
  });

  test('lengths of the motifs and loops agree with the score', () {
    final score = File('../docs/music_box_score.md').readAsStringSync();
    final secs = {for (final m in RegExp(r'^(\w+)\s+bpm=\d+\s+secs=([\d.]+)', multiLine: true).allMatches(score)) m[1]!: double.parse(m[2]!)};
    expect(kMotifSeconds, secs);
    for (final (p, bpm) in const [('dawn', 100), ('day', 108), ('dusk', 90), ('night', 84)]) {
      expect(kLoopSeconds['bgm_$p'], closeTo(40 * 3 * 60 / bpm, 1e-9));
      expect(kPhraseSeconds['bgm_$p'], closeTo(4 * 3 * 60 / bpm, 1e-9));
    }
  });
}
