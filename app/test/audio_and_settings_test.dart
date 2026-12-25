// Sound engine, lore data and the 1.4.0 settings: sounds are optional, three
// tracks are independent, and island notices never touch real reminders.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/audio_service.dart';
import 'package:lumi/core/economy/notices.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/economy/surprises.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/lore.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

class FakeAudio implements AudioBackend {
  /// lane -> (asset, volume)
  final lanes = <String, (String, double)>{};

  /// What can be heard per slot; during a crossfade the louder lane.
  Map<LoopSlot, (String, double)> get loops => {
    for (final s in LoopSlot.values)
      if (lanes.entries.where((e) => e.key.startsWith('${s.name}/')).toList() case final l when l.isNotEmpty)
        s: (l..sort((a, b) => b.value.$2.compareTo(a.value.$2))).first.value,
  };
  final shots = <(String, double)>[];
  bool broken = false, paused = false;
  void _b() {
    if (broken) throw StateError('no decoder');
  }

  @override
  Future<void> startLoop(String t, String a, double v, {bool held = false}) async {
    _b();
    lanes[t] = (a, v);
  }

  final released = <List<String>>[];
  final positions = <String, Duration>{};
  final seeks = <(String, Duration)>[];
  final motifs = <(String, double)>[];
  var motifStops = 0;
  @override
  Future<void> releaseLoops(List<String> l) async => released.add(l);
  @override
  Future<Duration?> loopPosition(String l) async => positions[l];
  @override
  Future<void> seekLoop(String l, Duration to) async => seeks.add((l, to));
  @override
  Future<void> playMotif(String a, double v) async => motifs.add((a, v));
  @override
  Future<void> stopMotif() async => motifStops++;

  @override
  Future<void> setLoopVolume(String t, double v) async => lanes[t] = (lanes[t]!.$1, v);
  @override
  Future<void> stopLoop(String t) async => lanes.remove(t);
  @override
  Future<void> playOnce(String a, double v) async {
    _b();
    shots.add((a, v));
  }

  @override
  Future<void> pauseLoops() async => paused = true;
  @override
  Future<void> resumeLoops() async => paused = false;
  @override
  Future<void> dispose() async {}
}

class FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

final manifest = jsonDecode(File(kAudioManifest).readAsStringSync()) as Map<String, dynamic>;
final ready = {for (final f in (manifest['files'] as List).cast<Map<String, dynamic>>()) if (f['ready'] == true) f['file'] as String};

void main() {
  group('audio', () {
    late FakeAudio fake;
    late Prefs prefs;
    late AudioService audio;
    setUp(() async {
      fake = FakeAudio();
      prefs = await testPrefs();
      audio = AudioService(prefs, fake, crossfade: Duration.zero);
      await audio.init(bundle: FileBundle(), bundled: ready);
    });

    test('the manifest matches art/audio: 115 sounds, all made by the project itself', () {
      final src = jsonDecode(File('../art/audio/audio_manifest.json').readAsStringSync()) as Map<String, dynamic>;
      expect({for (final f in src['files'] as List) (f as Map)['file']}, {for (final f in audio.files.values) f.asset});
      expect(audio.files, hasLength(115));
      expect(audio.files.values.where((f) => !f.ready), isEmpty);
      for (final f in src['files'] as List) {
        expect((f as Map)['license'], startsWith('保留所有權利'), reason: '${f['file']}');
      }
      for (final friend in ['lumia', 'puffy', 'fiona', 'noah', 'milulu', 'yulian', 'nimo', 'vera', 'doris', 'chichiro']) {
        for (final kind in ['pet', 'happy', 'pickup', 'sleep']) {
          expect(audio.has('${friend}_$kind'), isTrue, reason: '$friend $kind');
        }
      }
    });

    test('missing, unknown or broken sounds stay silent and never throw', () async {
      await audio.play('sfx_that_does_not_exist');
      await audio.voice('nobody', 'pet');
      expect(fake.shots, isEmpty);
      final empty = AudioService(prefs, fake, crossfade: Duration.zero);
      await empty.init(bundle: FileBundle(), bundled: const {});    // a build without the licensed files
      await empty.play('sfx_ui_tap');
      await empty.scene('day');
      expect(fake.shots, isEmpty);
      expect(fake.loops, isEmpty);
      fake.broken = true;
      await audio.play('sfx_ui_tap');
      await audio.scene('day');
      final none = AudioService(prefs, fake, crossfade: Duration.zero);
      await none.play('sfx_ui_tap');                               // before init
    });

    test('three independent volumes and one mute', () async {
      await audio.scene('day');
      expect(fake.loops.keys, containsAll([LoopSlot.bgm, LoopSlot.ambience]));
      await audio.setVolume(AudioTrack.bgm, 30);
      expect(fake.loops[LoopSlot.bgm]!.$2, closeTo(0.30, 1e-9));
      expect(fake.loops[LoopSlot.ambience]!.$2, closeTo(0.50, 1e-9), reason: 'the others do not move');
      await audio.setVolume(AudioTrack.bgm, 0);
      expect(fake.loops.keys, [LoopSlot.ambience]);
      await audio.setVolume(AudioTrack.bgm, 45);
      expect(fake.loops[LoopSlot.bgm]!.$2, closeTo(0.45, 1e-9), reason: 'comes back by itself');
      await audio.setMuted(true);
      expect(fake.loops, isEmpty);
      await audio.play('sfx_ui_tap');
      expect(fake.shots, isEmpty);
      await audio.setMuted(false);
      expect(fake.loops[LoopSlot.bgm]!.$2, closeTo(0.45, 1e-9), reason: 'mute remembers the sliders');
      await audio.play('sfx_ui_tap');
      expect(fake.shots.single.$1, 'assets/audio/ui/sfx_ui_tap.ogg');
    });

    test('scenes: missing music falls back to the daytime piece, night has its meadow', () async {
      await audio.scene('night');
      if (!audio.has('bgm_night_main')) expect(fake.loops[LoopSlot.bgm]!.$1, endsWith('bgm_day_main.ogg'));
      expect(fake.loops[LoopSlot.ambience]!.$1, endsWith('amb_night_meadow.ogg'));
      await audio.setActive(false);
      expect(fake.paused, isTrue);
      await audio.play('sfx_ui_tap');
      expect(fake.shots, isEmpty, reason: 'nothing plays in the background');
      await audio.setActive(true);
      await audio.stopScene();
      expect(fake.loops, isEmpty);
    });

    test('dawn to dusk is a crossfade: equal power, two lanes, nothing left over', () async {
      final slow = AudioService(prefs, fake, crossfade: const Duration(seconds: 2));
      // two music pieces that are really there, whatever the owner has imported
      await slow.init(bundle: FileBundle(), bundled: {...ready, for (final p in ['dawn', 'dusk', 'night']) 'assets/audio/bgm/bgm_${p}_main.ogg'});
      addTearDown(slow.dispose);
      await slow.scene('day', ambience: 'amb_sky_breeze');
      expect(fake.lanes['bgm/0']!.$2, 0, reason: 'starts silent');
      await slow.advance(const Duration(seconds: 1));
      final half = fake.lanes['bgm/0']!.$2;
      expect(half, closeTo(0.60 * 0.7071, 0.03));
      await slow.advance(const Duration(seconds: 1));
      expect(fake.lanes['bgm/0']!.$2, closeTo(0.60, 1e-6));

      await slow.scene('day', ambience: 'amb_night_meadow');
      expect(fake.lanes.keys, containsAll(['ambience/0', 'ambience/1']));
      await slow.advance(const Duration(seconds: 1));
      final a = fake.lanes['ambience/0']!.$2, b = fake.lanes['ambience/1']!.$2;
      expect(a * a + b * b, closeTo(0.25, 0.02), reason: 'the loudness does not dip in the middle');
      // changing one's mind half way goes back without a jump or a third player
      await slow.scene('day', ambience: 'amb_sky_breeze');
      expect(fake.lanes['ambience/0']!.$2, closeTo(a, 1e-9));
      await slow.advance(const Duration(seconds: 3));
      expect(fake.lanes.keys.where((k) => k.startsWith('ambience')), ['ambience/0']);
      await slow.stopScene();
      await slow.advance(const Duration(seconds: 3));
      expect(fake.lanes, isEmpty);
    });

    test('flicking through the hours never stacks players, also across a visit to the background', () async {
      final slow = AudioService(prefs, fake, crossfade: const Duration(seconds: 2));
      await slow.init(bundle: FileBundle(), bundled: {...ready, for (final p in ['dawn', 'dusk', 'night']) 'assets/audio/bgm/bgm_${p}_main.ogg'});
      addTearDown(slow.dispose);
      for (var round = 0; round < 3; round++) {
        for (final p in ['dawn', 'day', 'dusk', 'night']) {
          await slow.scene(p, manual: true);
          await slow.advance(const Duration(milliseconds: 150));
          expect({for (final k in fake.lanes.keys.where((k) => k.startsWith('bgm'))) k.split('/')[1]}.length, lessThanOrEqualTo(2), reason: '$p $round');
        }
      }
      await slow.setActive(false);
      await slow.scene('dawn');
      expect(fake.paused, isTrue);
      await slow.setActive(true);
      await slow.advance(const Duration(seconds: 3));
      expect({for (final k in fake.lanes.keys.where((k) => k.startsWith('bgm'))) k.split('/')[1]}, hasLength(1));
      expect(fake.loops[LoopSlot.bgm]!.$1, endsWith('bgm_dawn_main.ogg'));
      await slow.stopScene();
      await slow.advance(const Duration(seconds: 3));
    });

    test('the closest thing is heard on top, the general ambience steps back', () async {
      await audio.scene('day');
      await audio.surroundings({'amb_water_fountain': 0.8, 'amb_garden_windchime': 0.3, 'amb_cloud_mist': 0});
      expect(fake.loops[LoopSlot.spot]!.$1, endsWith('amb_water_fountain.ogg'));
      expect(fake.loops[LoopSlot.spot]!.$2, closeTo(0.5 * 0.8, 1e-6));
      expect(fake.loops[LoopSlot.ambience]!.$2, closeTo(0.5 * 0.6, 1e-6));
      // nearly equal: no flicker between the two
      await audio.surroundings({'amb_water_fountain': 0.50, 'amb_garden_windchime': 0.55});
      expect(fake.loops[LoopSlot.spot]!.$1, endsWith('amb_water_fountain.ogg'));
      await audio.surroundings({'amb_water_fountain': 0.2, 'amb_garden_windchime': 0.7});
      expect(fake.loops[LoopSlot.spot]!.$1, endsWith('amb_garden_windchime.ogg'));
      await audio.surroundings(const {});
      expect(fake.loops.keys, isNot(contains(LoopSlot.spot)));
      expect(fake.loops[LoopSlot.ambience]!.$2, closeTo(0.5, 1e-6));
    });

    test('rain fades in over the ambience, mist takes its place, and a clear sky ends both', () async {
      final slow = AudioService(prefs, fake, crossfade: const Duration(seconds: 2));
      await slow.init(bundle: FileBundle(), bundled: ready);
      addTearDown(slow.dispose);
      await slow.scene('day');
      await slow.advance(const Duration(seconds: 3));
      await slow.weather(rain: 1);
      await slow.advance(const Duration(milliseconds: 100));
      expect(fake.loops[LoopSlot.weather]!.$2, lessThan(0.1), reason: 'no sudden rain');
      await slow.advance(const Duration(seconds: 3));
      expect(fake.loops[LoopSlot.weather]!.$1, endsWith('amb_soft_rain.ogg'));
      expect(fake.loops[LoopSlot.weather]!.$2, closeTo(0.5, 1e-6));
      expect(fake.loops[LoopSlot.ambience]!.$2, closeTo(0.5 * 0.4, 1e-6));
      // standing by the fountain as well: the quieter of the two wishes wins
      await slow.surroundings({'amb_water_fountain': 1});
      await slow.advance(const Duration(seconds: 3));
      expect(fake.loops[LoopSlot.ambience]!.$2, closeTo(0.5 * 0.4, 1e-6));

      await slow.weather(mist: 1);
      await slow.advance(const Duration(milliseconds: 500));
      expect(fake.lanes.keys.where((k) => k.startsWith('weather')), hasLength(2), reason: 'a crossfade');
      await slow.advance(const Duration(seconds: 3));
      expect(fake.loops[LoopSlot.weather]!.$1, endsWith('amb_dawn_mist.ogg'));
      await slow.weather();
      await slow.surroundings(const {});
      await slow.advance(const Duration(seconds: 3));
      expect(fake.loops.keys, isNot(contains(LoopSlot.weather)));
      expect(fake.loops[LoopSlot.ambience]!.$2, closeTo(0.5, 1e-6));
      await slow.stopScene();
      await slow.advance(const Duration(seconds: 3));
    });

    test('the ambience switch silences only ambient sounds and keeps the volume', () async {
      await audio.scene('day');
      await audio.weather(rain: 1);
      await audio.setAmbienceOn(false);
      expect(fake.loops.keys, [LoopSlot.bgm]);
      expect(prefs.audioVolume('ambience'), 50);
      await audio.setAmbienceOn(true);
      expect(fake.loops.keys, containsAll([LoopSlot.ambience, LoopSlot.weather]));
      expect(fake.loops[LoopSlot.weather]!.$2, closeTo(0.5, 1e-6));
    });

    test('a build without the rain file stays quiet and keeps the ambience', () async {
      final bare = AudioService(prefs, fake, crossfade: Duration.zero);
      await bare.init(bundle: FileBundle(), bundled: {for (final f in ready) if (!f.contains('amb_soft_rain')) f});
      await bare.scene('day');
      await bare.weather(rain: 1);
      expect(fake.loops.keys, isNot(contains(LoopSlot.weather)));
      expect(fake.loops[LoopSlot.ambience]!.$2, closeTo(0.5, 1e-6));
    });

    test('rapid taps do not pile up', () async {
      var now = DateTime(2026, 12, 22, 12);
      final a = AudioService(prefs, fake, crossfade: Duration.zero, clock: () => now);
      await a.init(bundle: FileBundle(), bundled: ready);
      for (var i = 0; i < 20; i++) {
        await a.play('sfx_ui_tap');
        now = now.add(const Duration(milliseconds: 10));
      }
      expect(fake.shots.length, 3, reason: '200 ms of hammering are three clicks');
      fake.shots.clear();
      now = now.add(const Duration(seconds: 1));
      for (final f in a.files.values.where((f) => f.ready && f.category == 'creatures')) {
        await a.play(f.id);
      }
      expect(fake.shots.length, AudioService.kBurst, reason: 'never more than a handful at once');
      // a clock that was set back must not silence anything
      now = now.subtract(const Duration(hours: 1));
      fake.shots.clear();
      await a.play('sfx_ui_tap');
      expect(fake.shots, hasLength(1));
    });

    test('licensed files are not part of the repository', () {
      final r = Process.runSync('git', ['ls-files', 'assets/audio', '../art/audio']).stdout as String;
      expect(r.split('\n').where((l) => RegExp(r'\.(ogg|mp3|flac|m4a|wav)$').hasMatch(l)), isEmpty);
    });
  });

  group('settings', () {
    test('old preferences survive, new ones get gentle defaults', () async {
      SharedPreferences.setMockInitialValues({'prefs_version': 1, 'nickname': '小米', 'default_snooze': 15, 'island_time': 'dusk', 'default_sound': 'bell'});
      final p = Prefs(await SharedPreferences.getInstance());
      await p.migrate();
      expect((p.nickname, p.defaultSnooze, p.islandTime, p.defaultSound), ('小米', 15, 'dusk', 'bell'));
      expect((p.audioVolume('bgm'), p.audioVolume('ambience'), p.audioVolume('sfx'), p.audioMuted), (60, 50, 80, false));
      expect(p.islandNotices, isFalse, reason: 'island notices are opt-in');
      expect((p.islandRhythm, p.qualityMode, p.haptics), ('standard', 'flagship', true));
      await p.setAudioVolume('bgm', 5);
      await p.migrate();
      expect(p.audioVolume('bgm'), 5);
      final copy = await testPrefs();
      await copy.importAll(p.exportAll());
      expect(copy.audioVolume('bgm'), 5, reason: 'part of the backup');
    });

    test('island notices: opt-in, one at a time, daytime only, apart from reminders', () async {
      final now = DateTime(2026, 12, 22, 14);
      ({int at, Beat beat}) at(DateTime t) => (at: t.millisecondsSinceEpoch, beat: Beat.mail);
      expect(IslandNotifier.wanted(enabled: false, now: now, next: at(now)), isNull);
      expect(IslandNotifier.wanted(enabled: true, now: now, next: null), isNull);
      expect(IslandNotifier.wanted(enabled: true, now: now, next: at(now))!.at, DateTime(2026, 12, 22, 16));
      expect(IslandNotifier.wanted(enabled: true, now: now, next: at(DateTime(2026, 12, 22, 22)))!.at, DateTime(2026, 12, 23, 9));
      expect(IslandNotifier.wanted(enabled: true, now: now, next: at(DateTime(2026, 12, 23, 3)))!.at, DateTime(2026, 12, 23, 9));

      final env = await TestEnv.create();
      final db = await env.open(kDbVersion);
      final backend = FakeBackend();
      final clock = Clock(DateTime(2026, 12, 22, 10));
      final prefs = await testPrefs();
      final store = makeStore(db, prefs, backend, clock);
      await store.load();
      await store.saveReminder(store.draft(categoryKey: 'med').copyWith(title: '吃藥', times: [480, 1200], startDate: dateOnly(clock.now)));
      await store.syncNotifications();
      final mine = backend.scheduled.keys.toSet();
      expect(mine, isNotEmpty);

      final eco = EconomyRepo(db, BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync()), clock: clock.call);
      await eco.arrive();
      final island = IslandNotifier(backend);
      await prefs.setIslandNotices(true);
      await island.sync(eco, prefs, clock.now);
      await island.sync(eco, prefs, clock.now);
      final extra = backend.scheduled.keys.toSet().difference(mine);
      expect(extra, {kIslandNoticeBase});
      expect(backend.scheduled[kIslandNoticeBase]!.actions, isFalse);
      await store.syncNotifications();
      expect(backend.scheduled.keys.toSet(), {...mine, kIslandNoticeBase}, reason: 'a reminder sync leaves it alone');
      await prefs.setIslandNotices(false);
      await island.sync(eco, prefs, clock.now);
      expect(backend.scheduled.keys.toSet(), mine, reason: 'switching it off removes nothing but itself');
      await db.close();
      await env.dispose();
    });
  });

  group('lore', () {
    final lore = Lore.parse(File(kLoreAsset).readAsStringSync());

    test('ten friends, 5 stories and at least 18 lines each, 50 letters', () {
      expect(lore.friends.toSet(), friendSpecs.keys.toSet());
      final lines = <String>[], stories = <String>[];
      for (final f in lore.friends) {
        expect(lore.nameOf(f), friendSpecs[f]!.nameZh);
        final s = lore.storiesOf(f);
        expect(s, hasLength(5));
        expect([for (final x in s) x.unlockAffinity], [0, 10, 30, 70, 150]);
        stories.addAll(s.map((e) => e.text));
        final l = lore.allLines(f);
        expect(l.length, greaterThanOrEqualTo(18), reason: f);
        lines.addAll(l);
        for (final t in ['dawn', 'day', 'dusk', 'night', 'late']) {
          expect(lore.linesOf(f, 'time', t), isNotEmpty);
        }
        for (final w in ['sunny', 'rain', 'wind', 'snow']) {
          expect(lore.linesOf(f, 'weather', w), isNotEmpty);
        }
        for (final r in ['soon', 'done', 'snoozed', 'skipped', 'all_done']) {
          expect(lore.linesOf(f, 'reminder', r), isNotEmpty);
        }
        expect(lore.linesOf(f, 'touch').length, greaterThanOrEqualTo(3));
      }
      expect(lines.length, greaterThanOrEqualTo(180));
      expect(lines.toSet(), hasLength(lines.length), reason: 'no line is used twice');
      expect(stories.toSet(), hasLength(50));
      final letters = lore.letters;
      expect(letters, hasLength(kLetterCount));
      expect(letters.map((l) => l.text).toSet(), hasLength(kLetterCount));
      expect(letters.map((l) => l.from).toSet(), friendSpecs.keys.toSet());
      expect(lore.eventCount, kEventTexts);
      expect(lore.event(0, 'puffy'), startsWith('帕菲'));
    });

    test('building lines belong to the favourites of the design and exist in the catalog', () {
      final ids = {for (final b in (jsonDecode(File('assets/world/buildings_catalog.json').readAsStringSync()) as Map)['buildings'] as List) (b as Map)['id']};
      final raw = jsonDecode(File(kLoreAsset).readAsStringSync()) as Map;
      final all = <String>{};
      for (final f in (raw['friends'] as Map).values) {
        final b = (((f as Map)['lines'] as Map)['building'] as Map).keys.cast<String>();
        expect(b, hasLength(3));
        all.addAll(b);
      }
      expect(all, hasLength(30), reason: 'nobody shares a favourite');
      expect(all.difference(ids.cast<String>()), isEmpty);
    });

    test('never blames, never counts days, never names the first cast', () {
      final text = File(kLoreAsset).readAsStringSync();
      for (final w in ['連續簽到', '你又忘', '怎麼還沒', '偷懶', '懶惰', '失望', '懲罰', '扣好感', '噗芙', '星拉', '露娜', '蘑希', '芙芙', '米絲蒂']) {
        expect(text.contains(w), isFalse, reason: w);
      }
    });

    test('bubbles avoid the last few lines', () {
      final l = lore.linesOf('milulu', 'touch');
      for (var i = 0; i < 40; i++) {
        expect(lore.pick(l, Random(i), l.take(2)), l[2]);
      }
      expect(lore.pick(const [], Random(1)), isNull);
      expect(lore.pick([l.first], Random(1), [l.first]), l.first);
    });
  });
}
