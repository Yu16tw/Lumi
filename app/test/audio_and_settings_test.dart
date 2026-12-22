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
  final loops = <AudioTrack, (String, double)>{};
  final shots = <(String, double)>[];
  bool broken = false, paused = false;
  void _b() {
    if (broken) throw StateError('no decoder');
  }

  @override
  Future<void> startLoop(AudioTrack t, String a, double v) async {
    _b();
    loops[t] = (a, v);
  }

  @override
  Future<void> setLoopVolume(AudioTrack t, double v) async => loops[t] = (loops[t]!.$1, v);
  @override
  Future<void> stopLoop(AudioTrack t) async => loops.remove(t);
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
      audio = AudioService(prefs, fake);
      await audio.init(bundle: FileBundle(), bundled: ready);
    });

    test('the manifest matches art/audio: 62 sounds, 59 ready, 3 music pieces to come', () {
      final src = jsonDecode(File('../art/audio/audio_manifest.json').readAsStringSync()) as Map<String, dynamic>;
      expect({for (final f in src['files'] as List) (f as Map)['file']}, {for (final f in audio.files.values) f.asset});
      expect(audio.files, hasLength(62));
      expect(ready, hasLength(59));
      expect(audio.files.values.where((f) => !f.ready).map((f) => f.id).toSet(), {'bgm_dawn', 'bgm_dusk', 'bgm_night'});
    });

    test('missing, unknown or broken sounds stay silent and never throw', () async {
      await audio.play('sfx_that_does_not_exist');
      await audio.voice('lumia', 'pet');                           // not chosen yet
      expect(fake.shots, isEmpty);
      final empty = AudioService(prefs, fake);
      await empty.init(bundle: FileBundle(), bundled: const {});    // a build without the licensed files
      await empty.play('sfx_ui_tap');
      await empty.scene('day');
      expect(fake.shots, isEmpty);
      expect(fake.loops, isEmpty);
      fake.broken = true;
      await audio.play('sfx_ui_tap');
      await audio.scene('day');
      final none = AudioService(prefs, fake);
      await none.play('sfx_ui_tap');                               // before init
    });

    test('three independent volumes and one mute', () async {
      await audio.scene('day');
      expect(fake.loops.keys, containsAll([AudioTrack.bgm, AudioTrack.ambience]));
      await audio.setVolume(AudioTrack.bgm, 30);
      expect(fake.loops[AudioTrack.bgm]!.$2, closeTo(0.30, 1e-9));
      expect(fake.loops[AudioTrack.ambience]!.$2, closeTo(0.50, 1e-9), reason: 'the others do not move');
      await audio.setVolume(AudioTrack.bgm, 0);
      expect(fake.loops.keys, [AudioTrack.ambience]);
      await audio.setVolume(AudioTrack.bgm, 45);
      expect(fake.loops[AudioTrack.bgm]!.$2, closeTo(0.45, 1e-9), reason: 'comes back by itself');
      await audio.setMuted(true);
      expect(fake.loops, isEmpty);
      await audio.play('sfx_ui_tap');
      expect(fake.shots, isEmpty);
      await audio.setMuted(false);
      expect(fake.loops[AudioTrack.bgm]!.$2, closeTo(0.45, 1e-9), reason: 'mute remembers the sliders');
      await audio.play('sfx_ui_tap');
      expect(fake.shots.single.$1, 'assets/audio/ui/sfx_ui_tap.ogg');
    });

    test('scenes: missing music falls back to the daytime piece, night has its meadow', () async {
      await audio.scene('night');
      expect(fake.loops[AudioTrack.bgm]!.$1, endsWith('bgm_day.ogg'));
      expect(fake.loops[AudioTrack.ambience]!.$1, endsWith('amb_night_meadow.ogg'));
      await audio.setActive(false);
      expect(fake.paused, isTrue);
      await audio.play('sfx_ui_tap');
      expect(fake.shots, isEmpty, reason: 'nothing plays in the background');
      await audio.setActive(true);
      await audio.stopScene();
      expect(fake.loops, isEmpty);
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
