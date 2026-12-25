// Every main screen has its own music: which screen gets which piece, the
// 1.6 s blend, and that mute and the island's hours still behave.

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/audio_service.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/screens/home.dart';
import 'package:lumi/screens/island.dart';
import 'package:lumi/screens/notes.dart';
import 'package:lumi/screens/notice.dart';
import 'package:lumi/screens/settings.dart';
import 'package:lumi/widgets/screen_music.dart';
import 'package:lumi/widgets/ui.dart';

import 'audio_and_settings_test.dart' show FakeAudio, FileBundle, ready;
import 'support.dart';

void main() {
  late FakeAudio fake;
  late Prefs prefs;
  late DateTime now;

  Future<AudioService> service({Set<String>? bundled}) async {
    now = DateTime(2026, 12, 25, 12);
    final a = AudioService(prefs, fake, clock: () => now);
    await a.init(bundle: FileBundle(), bundled: bundled ?? ready);
    addTearDown(a.dispose);
    return a;
  }

  Future<void> pass(AudioService a, [Duration d = const Duration(seconds: 3)]) async {
    now = now.add(d);
    await a.advance(d);
  }

  /// The music files that are playing, without folder and ending.
  Set<String> music() => {
    for (final e in fake.lanes.entries)
      if (e.key.startsWith('bgm/')) e.value.$1.split('/').last.split('.').first,
  };

  setUp(() async {
    fake = FakeAudio();
    prefs = await testPrefs();
    await prefs.setAudioVolume('bgm', 100);
  });

  test('the screen pieces are all in the manifest', () async {
    final a = await service();
    for (final id in kScreenMusic) {
      expect(a.has(id), isTrue, reason: id);
    }
  });

  test('a screen blends in over 1.6 s with equal power, and the same piece is not started again', () async {
    final a = await service();
    await a.homeMusic();
    await pass(a);
    expect(music(), {'bgm_day_main', 'bgm_day_bed', 'bgm_day_pulse'});

    await a.screenMusic('bgm_notes');
    await pass(a, const Duration(milliseconds: 800));
    final half = fake.lanes['bgm/1']!.$2;
    expect(half, closeTo(0.7071, 0.01));
    await pass(a, const Duration(milliseconds: 850));
    expect(music(), {'bgm_notes'});
    expect(a.fades.last.target, const Duration(milliseconds: 1600));
    expect(a.fades.last.result, 'done');

    final lane = fake.lanes.keys.single;
    await a.screenMusic('bgm_notes');
    expect(fake.lanes.keys.single, lane);
    expect(fake.lanes[lane]!.$2, closeTo(1, 1e-9));
  });

  test("the island's clock waits behind a screen, and leaving the island keeps the music", () async {
    final a = await service();
    await a.scene('day');
    await pass(a);
    await a.screenMusic('bgm_market');
    await pass(a);
    await a.scene('dusk'); // the island underneath notices the hour
    await pass(a);
    expect(music(), {'bgm_market'});
    await a.screenMusic(null);
    await pass(a);
    expect(music(), {'bgm_dusk_main', 'bgm_dusk_bed'});
    await a.stopScene(); // the island is closed
    await pass(a);
    expect(music(), {'bgm_dusk_main', 'bgm_dusk_bed'});
    expect(fake.lanes.keys.where((k) => !k.startsWith('bgm/')), isEmpty, reason: 'its wind and rain stop');
  });

  test('home plays the chosen time of day, and the hour of the clock on coming back to the app', () async {
    final a = await service();
    await prefs.setIslandTime('night');
    await a.homeMusic();
    await pass(a);
    expect(music(), {'bgm_night_main', 'bgm_night_bed'});
    await prefs.setIslandTime('auto');
    await a.setActive(false);
    now = DateTime(2026, 12, 25, 18);
    await a.setActive(true);
    await pass(a);
    expect(music(), {'bgm_dusk_main', 'bgm_dusk_bed'});
  });

  test('mute and the music slider still rule, whatever the screen', () async {
    final a = await service();
    await a.homeMusic();
    await a.setMuted(true);
    await a.screenMusic('bgm_cozy');
    expect(music(), isEmpty);
    await a.setMuted(false);
    expect(music(), {'bgm_cozy'});
    await a.setVolume(AudioTrack.bgm, 0);
    await a.screenMusic('bgm_play');
    expect(music(), isEmpty);
  });

  test('a build without a screen piece keeps the island music', () async {
    final a = await service(bundled: {for (final f in ready) if (!f.contains('bgm_book')) f});
    await a.homeMusic();
    await pass(a);
    await a.screenMusic('bgm_book');
    await pass(a);
    expect(music(), {'bgm_day_main', 'bgm_day_bed', 'bgm_day_pulse'});
  });

  test('screens are told apart, and of several route changes only the last is heard', () async {
    expect(musicOfScreen(const HomeScreen()), 'home');
    expect(musicOfScreen(const IslandScreen()), 'island');
    expect(musicOfScreen(const NotesScreen()), 'bgm_notes');
    expect(musicOfScreen(const StarryNoticeScreen()), 'bgm_notice');
    expect(musicOfScreen(const SettingsScreen()), 'bgm_cozy');

    final a = await service();
    final before = Services.audio;
    Services.audio = a;
    addTearDown(() => Services.audio = before);
    final router = ScreenMusic();
    router.didPush(fadeRoute<void>(const NotesScreen()), null);
    router.didPush(fadeRoute<void>(const SettingsScreen()), null);
    await Future<void>.delayed(Duration.zero);
    expect(music(), {'bgm_cozy'});
  });
}
