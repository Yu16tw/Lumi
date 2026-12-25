import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/audio_service.dart';
import 'package:lumi/core/services.dart';
import 'package:lumi/core/ui_sfx.dart';

import 'audio_and_settings_test.dart' show FakeAudio, FileBundle;
import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  late List<String> heard;
  void later(int ms) => now = now.add(Duration(milliseconds: ms));

  setUp(() {
    UiSfx.reset();
    now = DateTime(2026, 12, 25, 12);
    heard = [];
    UiSfx.clock = () => now;
    UiSfx.output = (id) async => heard.add(id);
  });
  tearDown(() {
    UiSfx.reset();
    Services.audio = null;
  });

  test('each kind of tap has its own sound', () {
    for (final s in UiSound.values) {
      UiSfx.play(s);
    }
    expect(heard, [for (final n in ['tap', 'confirm', 'back', 'tab', 'reward', 'toggle']) 'sfx_btn_$n']);
  });

  test('the same sound rests for 70 ms, another one does not wait', () {
    UiSfx.play(UiSound.tap);
    later(69);
    UiSfx.play(UiSound.tap);
    UiSfx.play(UiSound.back);
    expect(heard, ['sfx_btn_tap', 'sfx_btn_back']);
    later(1);
    UiSfx.play(UiSound.tap);
    expect(heard.last, 'sfx_btn_tap');
    expect(heard, hasLength(3));
    now = now.subtract(const Duration(hours: 1));
    UiSfx.play(UiSound.tap);
    expect(heard, hasLength(4), reason: 'a clock set back');
  });

  test('uiTap sounds and then acts; no sound or no action stays as it is', () {
    var taps = 0;
    void act() => taps++;
    uiTap(act, UiSound.confirm)!();
    expect(heard, ['sfx_btn_confirm']);
    expect(taps, 1);
    expect(uiTap(act, null), same(act));
    expect(uiTap(null), isNull);
  });

  test('mute and the interaction volume of the settings apply', () async {
    UiSfx.output = null;
    final fake = FakeAudio();
    final prefs = await testPrefs();
    final audio = AudioService(prefs, fake, crossfade: Duration.zero, clock: () => now);
    await audio.init(bundle: FileBundle(), bundled: {for (final s in UiSound.values) 'assets/audio/ui/${s.id}.ogg'});
    Services.audio = audio;
    Future<void> press() async {
      later(1000);
      UiSfx.play(UiSound.reward);
      await pumpEventQueue();
    }

    await audio.setMuted(true);
    await press();
    expect(fake.shots, isEmpty);
    await audio.setMuted(false);
    await audio.setVolume(AudioTrack.sfx, 0);
    await press();
    expect(fake.shots, isEmpty);
    await audio.setVolume(AudioTrack.sfx, 40);
    await press();
    expect(fake.shots.single.$1, 'assets/audio/ui/sfx_btn_reward.ogg');
    expect(fake.shots.single.$2, closeTo(0.4, 1e-9));
  });
}
