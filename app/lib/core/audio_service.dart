import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'prefs.dart';

/// Three independent volume tracks, plus one mute switch for everything.
enum AudioTrack { bgm, ambience, sfx }

const audioTrackNames = <AudioTrack, String>{AudioTrack.bgm: '背景音樂', AudioTrack.ambience: '環境音', AudioTrack.sfx: '互動音效'};

const kAudioManifest = 'assets/data/audio_manifest.json';

/// One entry of the audio manifest.
class SoundFile {
  final String asset, category;
  final bool loop, ready;
  const SoundFile(this.asset, this.category, this.loop, this.ready);

  /// `assets/audio/ui/sfx_ui_tap.ogg` -> `sfx_ui_tap`
  String get id => asset.split('/').last.split('.').first;

  AudioTrack get track => switch (category) {
    'bgm' => AudioTrack.bgm,
    'ambience' => AudioTrack.ambience,
    _ => AudioTrack.sfx,
  };
}

/// The part that really makes noise; faked in tests.
abstract class AudioBackend {
  Future<void> startLoop(AudioTrack track, String asset, double volume);
  Future<void> setLoopVolume(AudioTrack track, double volume);
  Future<void> stopLoop(AudioTrack track);
  Future<void> playOnce(String asset, double volume);
  Future<void> pauseLoops();
  Future<void> resumeLoops();
  Future<void> dispose();
}

/// Sound for the whole app.
///
/// Sounds are optional by design: a file that is not in the manifest, not
/// finished yet, or not bundled in this build is skipped quietly, and an error
/// of the player never reaches the user. Reminders do not depend on this class;
/// their sounds belong to the Android notification channels.
class AudioService extends ChangeNotifier {
  AudioService(this.prefs, this.backend);

  final Prefs prefs;
  final AudioBackend backend;

  final Map<String, SoundFile> _files = {};
  Set<String> _bundled = const {};
  final Map<AudioTrack, String?> _wanted = {AudioTrack.bgm: null, AudioTrack.ambience: null};
  final Map<AudioTrack, String?> _playing = {AudioTrack.bgm: null, AudioTrack.ambience: null};
  final Set<String> _reported = {};
  bool _active = true;

  /// Sounds listed in the manifest (id -> file).
  Map<String, SoundFile> get files => Map.unmodifiable(_files);

  /// Reads the manifest and finds out which files this build really contains.
  Future<void> init({AssetBundle? bundle, Set<String>? bundled}) async {
    final b = bundle ?? rootBundle;
    try {
      final m = jsonDecode(await b.loadString(kAudioManifest)) as Map<String, dynamic>;
      for (final f in (m['files'] as List).cast<Map<String, dynamic>>()) {
        final s = SoundFile(f['file'] as String, f['category'] as String, f['loop'] == true, f['ready'] == true);
        _files[s.id] = s;
      }
      _bundled = bundled ?? (await AssetManifest.loadFromAssetBundle(b)).listAssets().where((a) => a.startsWith('assets/audio/')).toSet();
    } catch (e) {
      debugPrint('audio: no manifest, staying quiet ($e)');
    }
  }

  /// True when [id] can be heard in this build.
  bool has(String id) {
    final f = _files[id];
    return f != null && f.ready && _bundled.contains(f.asset);
  }

  // ---- volumes
  double volumeOf(AudioTrack t) => prefs.audioMuted ? 0 : prefs.audioVolume(t.name) / 100;

  Future<void> setVolume(AudioTrack t, int percent) async {
    await prefs.setAudioVolume(t.name, percent.clamp(0, 100));
    await _applyVolumes();
  }

  Future<void> setMuted(bool v) async {
    await prefs.setAudioMuted(v);
    await _applyVolumes();
  }

  Future<void> _applyVolumes() async {
    for (final t in const [AudioTrack.bgm, AudioTrack.ambience]) {
      final v = volumeOf(t);
      if (v <= 0 && _playing[t] != null) {
        await _safe(() => backend.stopLoop(t));
        _playing[t] = null;
      } else if (v > 0 && _playing[t] == null && _wanted[t] != null) {
        await _startWanted(t);
      } else if (_playing[t] != null) {
        await _safe(() => backend.setLoopVolume(t, v));
      }
    }
    notifyListeners();
  }

  // ---- loops
  Future<void> _loop(AudioTrack t, String? id) async {
    if (_wanted[t] == id) return;
    _wanted[t] = id;
    if (_playing[t] != null) {
      await _safe(() => backend.stopLoop(t));
      _playing[t] = null;
    }
    await _startWanted(t);
  }

  Future<void> _startWanted(AudioTrack t) async {
    final id = _wanted[t];
    if (id == null || !_active || volumeOf(t) <= 0) return;
    if (!has(id)) return _skip(id);
    _playing[t] = id;
    await _safe(() => backend.startLoop(t, _files[id]!.asset, volumeOf(t)));
  }

  /// Music and ambience of a time of day: 'dawn', 'day', 'dusk' or 'night'.
  /// A piece that is still missing falls back to the daytime music.
  Future<void> scene(String phase, {String? ambience}) async {
    final bgm = 'bgm_$phase';
    await _loop(AudioTrack.bgm, has(bgm) ? bgm : 'bgm_day');
    await _loop(AudioTrack.ambience, ambience ?? (phase == 'night' ? 'amb_night_meadow' : 'amb_sky_breeze'));
  }

  Future<void> stopScene() async {
    await _loop(AudioTrack.bgm, null);
    await _loop(AudioTrack.ambience, null);
  }

  /// The app went to the background / came back.
  Future<void> setActive(bool active) async {
    if (_active == active) return;
    _active = active;
    if (!active) return _safe(backend.pauseLoops);
    await _safe(backend.resumeLoops);
    await _applyVolumes();
  }

  // ---- one-shots
  /// Plays a short sound by its id, e.g. `sfx_ui_tap`. Unknown ids are silent.
  Future<void> play(String id) async {
    if (!_active || volumeOf(AudioTrack.sfx) <= 0) return;
    if (!has(id)) return _skip(id);
    await _safe(() => backend.playOnce(_files[id]!.asset, volumeOf(AudioTrack.sfx)));
  }

  /// Voice of a friend: [kind] is 'pet', 'happy', 'pickup' or 'sleep'.
  Future<void> voice(String friend, String kind) => play('${friend}_$kind');

  void _skip(String id) {
    if (_reported.add(id)) debugPrint('audio: "$id" is not in this build, staying quiet');
  }

  Future<void> _safe(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (_reported.add('$e')) debugPrint('audio: $e');
    }
  }

  @override
  void dispose() {
    unawaited(_safe(backend.dispose));
    super.dispose();
  }
}

/// audioplayers implementation: one looping player per track and a small pool
/// for overlapping short sounds.
class PlayersBackend implements AudioBackend {
  final _loops = <AudioTrack, AudioPlayer>{};
  final _pool = <AudioPlayer>[];
  var _next = 0;
  static const _poolSize = 6;

  static final _mix = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none, // never stops the user's own music or podcast
    ),
  );

  static Source _source(String asset) => AssetSource(asset.replaceFirst('assets/', ''));

  @override
  Future<void> startLoop(AudioTrack track, String asset, double volume) async {
    final p = _loops.putIfAbsent(track, AudioPlayer.new);
    await p.setAudioContext(_mix);
    await p.setReleaseMode(ReleaseMode.loop);
    await p.play(_source(asset), volume: volume);
  }

  @override
  Future<void> setLoopVolume(AudioTrack track, double volume) async => _loops[track]?.setVolume(volume);

  @override
  Future<void> stopLoop(AudioTrack track) async => _loops[track]?.stop();

  @override
  Future<void> playOnce(String asset, double volume) async {
    if (_pool.length < _poolSize) {
      final p = AudioPlayer();
      await p.setAudioContext(_mix);
      await p.setReleaseMode(ReleaseMode.stop);
      _pool.add(p);
    }
    final p = _pool[_next++ % _pool.length];
    await p.stop();
    await p.play(_source(asset), volume: volume);
  }

  @override
  Future<void> pauseLoops() async {
    for (final p in _loops.values) {
      await p.pause();
    }
  }

  @override
  Future<void> resumeLoops() async {
    for (final p in _loops.values) {
      if (p.state == PlayerState.paused) await p.resume();
    }
  }

  @override
  Future<void> dispose() async {
    for (final p in [..._loops.values, ..._pool]) {
      await p.dispose();
    }
  }
}
