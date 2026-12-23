import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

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

/// Independent loops. Each has two lanes, so that one piece can fade out while
/// the next one fades in.
enum LoopSlot {
  bgm(AudioTrack.bgm),
  ambience(AudioTrack.ambience),

  /// Something close to the camera: a fountain, a greenhouse, the cloud sea.
  spot(AudioTrack.ambience),

  /// Rain or morning mist.
  weather(AudioTrack.ambience);

  const LoopSlot(this.track);
  final AudioTrack track;
}

/// The part that really makes noise; faked in tests. A lane is a name such as
/// `bgm/0`; every lane has its own looping player.
abstract class AudioBackend {
  Future<void> startLoop(String lane, String asset, double volume);
  Future<void> setLoopVolume(String lane, double volume);
  Future<void> stopLoop(String lane);
  Future<void> playOnce(String asset, double volume);
  Future<void> pauseLoops();
  Future<void> resumeLoops();
  Future<void> dispose();
}

class _Lane {
  _Lane(this.key, this.slot, this.id);
  final String key, id;
  final LoopSlot slot;

  /// 0..1 position of the fade and where it is going.
  double level = 0, sent = -1;
  bool rising = true;
}

/// Sound for the whole app.
///
/// Sounds are optional by design: a file that is not in the manifest, not
/// finished yet, or not bundled in this build is skipped quietly, and an error
/// of the player never reaches the user. Reminders do not depend on this class;
/// their sounds belong to the Android notification channels.
class AudioService extends ChangeNotifier {
  AudioService(this.prefs, this.backend, {this.crossfade = const Duration(milliseconds: 2400), DateTime Function()? clock})
    : clock = clock ?? DateTime.now;

  final Prefs prefs;
  final AudioBackend backend;

  /// How long music and ambience take to blend into the next piece. Zero
  /// switches at once.
  final Duration crossfade;
  final DateTime Function() clock;

  final Map<String, SoundFile> _files = {};
  Set<String> _bundled = const {};
  final Map<LoopSlot, String?> _wanted = {};
  final Map<LoopSlot, List<_Lane>> _lanes = {for (final s in LoopSlot.values) s: []};
  final Map<LoopSlot, double> _gain = {LoopSlot.bgm: 1, LoopSlot.ambience: 1, LoopSlot.spot: 0, LoopSlot.weather: 0};
  final Map<LoopSlot, double> _gainTo = {LoopSlot.bgm: 1, LoopSlot.ambience: 1, LoopSlot.spot: 0, LoopSlot.weather: 0};
  /// How much the general ambience steps back for something close, and for rain.
  double _nearby = 0, _rainy = 0;
  final Map<String, DateTime> _lastShot = {};
  final List<DateTime> _burst = [];
  final Set<String> _reported = {};
  Timer? _mixer;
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
  double volumeOf(AudioTrack t) =>
      prefs.audioMuted || t == AudioTrack.ambience && !prefs.ambienceOn ? 0 : prefs.audioVolume(t.name) / 100;

  /// The one switch for all ambient sounds; music and taps are not touched.
  Future<void> setAmbienceOn(bool v) async {
    await prefs.setAmbienceOn(v);
    await _applyVolumes();
    await _mix();
  }

  Future<void> setVolume(AudioTrack t, int percent) async {
    await prefs.setAudioVolume(t.name, percent.clamp(0, 100));
    await _applyVolumes();
  }

  Future<void> setMuted(bool v) async {
    await prefs.setAudioMuted(v);
    await _applyVolumes();
  }

  /// A moved slider or the mute switch works at once, without a fade.
  Future<void> _applyVolumes() async {
    for (final s in LoopSlot.values) {
      if (volumeOf(s.track) <= 0) {
        for (final l in _lanes[s]!.toList()) {
          await _drop(l);
        }
      } else if (_wanted[s] != null && _lanes[s]!.every((l) => l.id != _wanted[s])) {
        await _bringIn(s, at: 1);
      }
    }
    await _send();
    notifyListeners();
  }

  // ---- loops
  Future<void> _loop(LoopSlot s, String? id) async {
    if (_wanted[s] == id) return;
    _wanted[s] = id;
    await _bringIn(s);
    await _mix();
  }

  /// Lets the wanted piece of [s] rise and everything else in it fall.
  Future<void> _bringIn(LoopSlot s, {double at = 0}) async {
    final id = _wanted[s], lanes = _lanes[s]!;
    for (final l in lanes) {
      l.rising = l.id == id;
    }
    if (id == null || !_active || volumeOf(s.track) <= 0 || lanes.any((l) => l.id == id)) return;
    if (!has(id)) return _skip(id);
    // both lanes busy: the quieter one makes room
    if (lanes.length == 2) await _drop(lanes[0].level <= lanes[1].level ? lanes[0] : lanes[1]);
    final key = '${s.name}/${lanes.any((l) => l.key.endsWith('/0')) ? 1 : 0}';
    final l = _Lane(key, s, id)..level = at;
    lanes.add(l);
    l.sent = _volume(l);
    if (!await _safe(() => backend.startLoop(key, _files[id]!.asset, l.sent))) lanes.remove(l);
  }

  Future<void> _drop(_Lane l) async {
    _lanes[l.slot]!.remove(l);
    await _safe(() => backend.stopLoop(l.key));
  }

  /// Equal power, so the sum of two pieces never dips in the middle.
  double _volume(_Lane l) => volumeOf(l.slot.track) * _gain[l.slot]! * math.sin(l.level * math.pi / 2);

  Future<void> _send() async {
    for (final s in LoopSlot.values) {
      for (final l in _lanes[s]!.toList()) {
        final v = _volume(l);
        if ((v - l.sent).abs() < 0.004 && (l.level > 0 && l.level < 1 || v == l.sent)) continue;
        l.sent = v;
        await _safe(() => backend.setLoopVolume(l.key, v));
      }
    }
  }

  bool get _settled =>
      LoopSlot.values.every((s) => _gain[s] == _gainTo[s] && _lanes[s]!.every((l) => l.rising && l.level == 1));

  static const _beat = Duration(milliseconds: 60);

  Future<void> _mix() async {
    if (crossfade == Duration.zero) return advance(const Duration(days: 1));
    if (_settled || _mixer != null) return;
    _mixer = Timer.periodic(_beat, (t) {
      unawaited(advance(_beat));
      if (_settled) {
        t.cancel();
        _mixer = null;
      }
    });
  }

  /// Moves all fades on by [dt]. The mixer calls this by itself.
  @visibleForTesting
  Future<void> advance(Duration dt) async {
    final step = crossfade == Duration.zero ? 1.0 : dt.inMicroseconds / crossfade.inMicroseconds;
    double toward(double v, double to, double d) => v < to ? math.min(to, v + d) : math.max(to, v - d);
    for (final s in LoopSlot.values) {
      _gain[s] = toward(_gain[s]!, _gainTo[s]!, step * 1.6);
      for (final l in _lanes[s]!.toList()) {
        l.level = toward(l.level, l.rising ? 1 : 0, step);
        if (!l.rising && l.level == 0) await _drop(l);
      }
    }
    await _send();
  }

  /// Music and ambience of a time of day: 'dawn', 'day', 'dusk' or 'night'.
  /// A piece that is still missing falls back to the daytime music.
  Future<void> scene(String phase, {String? ambience}) async {
    final bgm = 'bgm_$phase';
    await _loop(LoopSlot.bgm, has(bgm) ? bgm : 'bgm_day');
    await _loop(LoopSlot.ambience, ambience ?? (phase == 'night' ? 'amb_night_meadow' : 'amb_sky_breeze'));
  }

  /// What the camera is close to: sound id -> 0 (far) .. 1 (right here). The
  /// closest one is heard on top of the general ambience, which steps back.
  Future<void> surroundings(Map<String, double> near) async {
    String? best = _wanted[LoopSlot.spot];
    // a small lead is needed to take over, so two equal sources do not flicker
    var top = best == null ? 0.05 : (near[best] ?? 0) + 0.08;
    for (final e in near.entries) {
      if (e.value > top) {
        top = e.value;
        best = e.key;
      }
    }
    final k = best == null ? 0.0 : (near[best] ?? 0).clamp(0.0, 1.0);
    _gainTo[LoopSlot.spot] = k;
    _nearby = k;
    _stepBack();
    await _loop(LoopSlot.spot, k <= 0.02 ? null : best);
    await _mix();
  }

  /// The sound of the weather, 0..1 each. Under rain the general ambience steps
  /// back to 40 %.
  Future<void> weather({double rain = 0, double mist = 0}) async {
    final id = rain > 0.02 && rain >= mist ? 'amb_soft_rain' : (mist > 0.02 ? 'amb_dawn_mist' : null);
    final k = id == null ? 0.0 : (id == 'amb_soft_rain' ? rain : mist).clamp(0.0, 1.0);
    _gainTo[LoopSlot.weather] = k;
    // without the rain file there is nothing to make room for
    _rainy = id == 'amb_soft_rain' && has(id!) ? k : 0;
    _stepBack();
    await _loop(LoopSlot.weather, id);
    await _mix();
  }

  void _stepBack() => _gainTo[LoopSlot.ambience] = math.min(1 - 0.5 * _nearby, 1 - 0.6 * _rainy);

  Future<void> stopScene() async {
    _gainTo[LoopSlot.spot] = 0;
    _gainTo[LoopSlot.weather] = 0;
    _nearby = _rainy = 0;
    _stepBack();
    for (final s in LoopSlot.values) {
      await _loop(s, null);
    }
    await _mix();
  }

  /// The app went to the background / came back.
  Future<void> setActive(bool active) async {
    if (_active == active) return;
    _active = active;
    if (!active) {
      _mixer?.cancel();
      _mixer = null;
      await _safe(backend.pauseLoops);
      return;
    }
    await _safe(backend.resumeLoops);
    await _applyVolumes();
    await _mix();
  }

  // ---- one-shots
  /// The same sound again within this time is left out: quick taps would only
  /// pile up into a crackle.
  Duration cooldownOf(String id) => switch (_files[id]?.category) {
    'creatures' => const Duration(milliseconds: 350),
    'ui' => const Duration(milliseconds: 80),
    _ => const Duration(milliseconds: 120),
  };

  /// At most this many different sounds may start within a quarter second.
  static const kBurst = 5;

  bool _tooSoon(String id) {
    final now = clock();
    final last = _lastShot[id];
    if (last != null && !now.isBefore(last) && now.difference(last) < cooldownOf(id)) return true;
    _burst.removeWhere((t) => now.isBefore(t) || now.difference(t) > const Duration(milliseconds: 250));
    if (_burst.length >= kBurst) return true;
    _burst.add(now);
    _lastShot[id] = now;
    return false;
  }

  /// Plays a short sound by its id, e.g. `sfx_ui_tap`. Unknown ids are silent.
  Future<void> play(String id) async {
    if (!_active || volumeOf(AudioTrack.sfx) <= 0) return;
    if (!has(id)) return _skip(id);
    if (_tooSoon(id)) return;
    await _safe(() => backend.playOnce(_files[id]!.asset, volumeOf(AudioTrack.sfx)));
  }

  /// Voice of a friend: [kind] is 'pet', 'happy', 'pickup' or 'sleep'.
  Future<void> voice(String friend, String kind) => play('${friend}_$kind');

  void _skip(String id) {
    if (_reported.add(id)) debugPrint('audio: "$id" is not in this build, staying quiet');
  }

  /// False when the player refused; the app goes on without that sound.
  Future<bool> _safe(Future<void> Function() f) async {
    try {
      await f();
      return true;
    } catch (e) {
      if (_reported.add('$e')) debugPrint('audio: $e');
      return false;
    }
  }

  @override
  void dispose() {
    _mixer?.cancel();
    unawaited(_safe(backend.dispose));
    super.dispose();
  }
}

/// audioplayers implementation: one looping player per lane and a small pool
/// for overlapping short sounds.
class PlayersBackend implements AudioBackend {
  final _loops = <String, AudioPlayer>{};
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
  Future<void> startLoop(String lane, String asset, double volume) async {
    final p = _loops.putIfAbsent(lane, AudioPlayer.new);
    await p.setAudioContext(_mix);
    await p.setReleaseMode(ReleaseMode.loop);
    await p.play(_source(asset), volume: volume);
  }

  @override
  Future<void> setLoopVolume(String lane, double volume) async => _loops[lane]?.setVolume(volume);

  @override
  Future<void> stopLoop(String lane) async => _loops[lane]?.stop();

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
