import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../island/day_phase.dart';
import '../widgets/comfort.dart' show Comfort;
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

/// The layers a piece of music comes in (docs/music_box_score.md, 4.1). A
/// piece without them is one file, such as a player's own imported music.
const kMusicLayers = ['main', 'bed', 'pulse'];

/// Length of one loop and of one phrase (four bars) of each piece, in seconds.
const kLoopSeconds = {'bgm_dawn': 72.0, 'bgm_day': 200 / 3, 'bgm_dusk': 80.0, 'bgm_night': 600 / 7};
const kPhraseSeconds = {'bgm_dawn': 7.2, 'bgm_day': 20 / 3, 'bgm_dusk': 8.0, 'bgm_night': 60 / 7};

/// The pieces of the screens (section 9 of the score); the island and the home
/// screen play the piece of the time of day instead.
const kScreenMusic = ['bgm_notes', 'bgm_notice', 'bgm_market', 'bgm_book', 'bgm_play', 'bgm_cozy'];

/// How long each friend's motif lasts (the score, section 3).
const kMotifSeconds = {
  'lumia': 2.9, 'puffy': 2.2, 'fiona': 2.6, 'noah': 3.1, 'milulu': 2.7, //
  'yulian': 3.7, 'nimo': 3.7, 'vera': 3.2, 'doris': 3.1, 'chichiro': 2.2,
};

/// Why a motif is asked for; a later one in this list may cut an earlier one off.
enum MotifMoment { pet, skit, commission }

/// One finished, interrupted or cut change of music.
class MusicFade {
  final String from, to, result;
  final Duration target, actual, waited;
  const MusicFade(this.from, this.to, this.target, this.actual, this.waited, this.result);

  static String _s(Duration d) => '${(d.inMilliseconds / 1000).toStringAsFixed(2)}s';

  @override
  String toString() => 'audio fade ${from.substring(4)}>${to.substring(4)} target=${_s(target)} actual=${_s(actual)} waited=${_s(waited)} result=$result';
}

/// The part that really makes noise; faked in tests. A lane is a name such as
/// `bgm/0`; every lane has its own looping player.
abstract class AudioBackend {
  /// With [held] the loop is made ready and waits for [releaseLoops], so that
  /// the layers of a piece start at the same moment.
  Future<void> startLoop(String lane, String asset, double volume, {bool held = false});
  Future<void> releaseLoops(List<String> lanes);
  Future<Duration?> loopPosition(String lane);
  Future<void> seekLoop(String lane, Duration to);

  /// The one player of the friends' motifs; [stopMotif] fades it out quickly.
  Future<void> playMotif(String asset, double volume);
  Future<void> stopMotif();
  Future<void> setLoopVolume(String lane, double volume);
  Future<void> stopLoop(String lane);
  Future<void> playOnce(String asset, double volume);
  Future<void> pauseLoops();
  Future<void> resumeLoops();
  Future<void> dispose();
}

class _Lane {
  _Lane(this.key, this.slot, this.id, [this.layer = '']);
  final String key, id, layer;
  final LoopSlot slot;

  String get sound => layer.isEmpty ? id : '${id}_$layer';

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
  AudioService(this.prefs, this.backend,
      {this.crossfade = const Duration(milliseconds: 2400),
      this.phaseFade = const Duration(milliseconds: 3200),
      this.screenFade = const Duration(milliseconds: 1600),
      this.motifDelay = const Duration(milliseconds: 350),
      DateTime Function()? clock})
    : clock = clock ?? DateTime.now;

  final Prefs prefs;
  final AudioBackend backend;

  /// How long music and ambience take to blend into the next piece. Zero
  /// switches at once.
  final Duration crossfade;

  /// The blend when the clock moves on to another time of day. It begins at the
  /// end of a phrase; a time picked by hand uses [crossfade] at once.
  final Duration phaseFade;

  /// The blend when another screen with its own music is opened or left.
  final Duration screenFade;
  final Duration motifDelay;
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

  // whose music it is: the piece of the island's time of day, or a screen's own
  String? _island, _screen;
  bool _routed = false, _atHome = false;

  // music: the layer mix, a change that waits for its phrase, the running blend
  final Map<String, double> _layer = {'main': 1, 'bed': 1, 'pulse': 1};
  bool _building = false;
  Duration? _musicFade;
  ({String id, DateTime since, DateTime at})? _pending;
  ({String from, String to, Duration target, Duration waited, DateTime since})? _fade;
  DateTime? _musicSince, _pausedAt, _synced;

  /// The last changes of music, newest last (debug only, never leaves the phone).
  final List<MusicFade> fades = [];

  // motifs
  DateTime? _motifUntil, _motifAt;
  MotifMoment? _motifNow;
  final Map<String, DateTime> _petAt = {};
  Timer? _motifWait;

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
    if (_fade != null && volumeOf(AudioTrack.bgm) <= 0) {
      _record('cut');
      _musicFade = null;
    }
    for (final s in LoopSlot.values) {
      if (volumeOf(s.track) <= 0) {
        for (final l in _lanes[s]!.toList()) {
          await _drop(l);
        }
      } else if (_wanted[s] != null && _pending == null && _lanes[s]!.every((l) => l.id != _wanted[s])) {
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

  /// The files a piece is made of: its layers, or itself; empty when missing.
  List<String> _layersOf(LoopSlot s, String id) {
    if (has(id)) return const [''];
    if (s != LoopSlot.bgm || !has('${id}_main')) return const [];
    return [for (final l in kMusicLayers) if (has('${id}_$l')) l];
  }

  /// Lets the wanted piece of [s] rise and everything else in it fall.
  Future<void> _bringIn(LoopSlot s, {double at = 0}) async {
    final id = _wanted[s], lanes = _lanes[s]!;
    for (final l in lanes) {
      l.rising = l.id == id;
    }
    if (id == null || !_active || volumeOf(s.track) <= 0 || lanes.any((l) => l.id == id)) return;
    final layers = _layersOf(s, id);
    if (layers.isEmpty) return _skip(id);
    // both places busy: the quieter piece makes room
    final playing = {for (final l in lanes) l.id: l.level};
    if (playing.length == 2) {
      final quieter = playing.entries.reduce((a, b) => a.value <= b.value ? a : b).key;
      for (final l in lanes.where((l) => l.id == quieter).toList()) {
        await _drop(l);
      }
    }
    final base = '${s.name}/${lanes.any((l) => l.key.split('/')[1] == '0') ? 1 : 0}';
    if (s == LoopSlot.bgm) {
      if (lanes.isEmpty) _layer.addAll(_layerTargets()); // no beat that fades away again at night
      _musicSince = clock();
    }
    final started = <_Lane>[];
    for (final layer in layers) {
      final l = _Lane(layer.isEmpty || layer == 'main' ? base : '$base/$layer', s, id, layer)
        ..level = at
        ..rising = id == _wanted[s]; // the screen may have changed while the last layer loaded
      lanes.add(l);
      l.sent = _volume(l);
      if (await _safe(() => backend.startLoop(l.key, _files[l.sound]!.asset, l.sent, held: layers.length > 1))) {
        started.add(l);
      } else {
        lanes.remove(l);
      }
    }
    if (layers.length > 1) await _safe(() => backend.releaseLoops([for (final l in started) l.key]));
  }

  Future<void> _drop(_Lane l) async {
    _lanes[l.slot]!.remove(l);
    await _safe(() => backend.stopLoop(l.key));
  }

  /// Equal power, so the sum of two pieces never dips in the middle.
  double _volume(_Lane l) =>
      volumeOf(l.slot.track) *
      _gain[l.slot]! *
      math.sin(l.level * math.pi / 2) *
      (l.slot == LoopSlot.bgm ? (_layer[l.layer.isEmpty ? 'main' : l.layer] ?? 1) * (l.id == 'bgm_night' ? _nightPiece : 1) : 1);

  /// The night music is heard 2 dB softer than it is mastered.
  static const _nightPiece = 0.794;

  /// Where each layer should be now: the bed steps back while building (-6 dB),
  /// the beat rests from 19:00 to 06:00, the tune makes room for a motif (-4 dB).
  Map<String, double> _layerTargets() {
    final now = clock();
    return {
      'main': _motifUntil != null && now.isBefore(_motifUntil!) ? 0.631 : 1,
      'bed': _building ? 0.501 : 1,
      'pulse': Comfort.isNight(now) ? 0 : 1,
    };
  }

  /// Build mode of the island.
  Future<void> setBuilding(bool on) async {
    _building = on;
    await _mix();
  }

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

  bool get _settled {
    final layers = _layerTargets();
    final music = _lanes[LoopSlot.bgm]!.isNotEmpty;
    return _pending == null &&
        (_motifUntil == null || !clock().isBefore(_motifUntil!)) &&
        (!music || layers.entries.every((e) => _layer[e.key] == e.value)) &&
        LoopSlot.values.every((s) => _gain[s] == _gainTo[s] && _lanes[s]!.every((l) => l.rising && l.level == 1));
  }

  static const _beat = Duration(milliseconds: 60);
  DateTime? _ticked;

  Future<void> _mix() async {
    if (crossfade == Duration.zero) return advance(const Duration(days: 1));
    if (_settled || _mixer != null || !_active) return;
    _ticked = clock();
    _mixer = Timer.periodic(_beat, (t) {
      // real time passed, not the number of ticks: a busy phone must not stretch a
      // fade (and never less than one beat, so a set-back clock cannot freeze it)
      final now = clock(), dt = now.difference(_ticked!);
      _ticked = now;
      unawaited(advance(dt < _beat ? _beat : dt).then((_) {
        if (_settled) {
          t.cancel();
          if (identical(_mixer, t)) _mixer = null;
        }
      }));
    });
  }

  /// Moves all fades on by [dt]. The mixer calls this by itself.
  @visibleForTesting
  Future<void> advance(Duration dt) async {
    double share(Duration d) => d == Duration.zero ? 1.0 : dt.inMicroseconds / d.inMicroseconds;
    double toward(double v, double to, double d) => v < to ? math.min(to, v + d) : math.max(to, v - d);
    final begins = _pending != null && !clock().isBefore(_pending!.at);
    if (begins) {
      await _changeMusic(_pending!.id, phaseFade, clock().difference(_pending!.since));
    }
    final step = crossfade == Duration.zero ? 1.0 : share(crossfade);
    // a blend that begins on this tick has not had any time yet
    final musicStep = crossfade == Duration.zero ? 1.0 : (begins ? 0.0 : share(_musicFade ?? crossfade));
    // seconds for the whole way of each layer; the tune comes back slower than it ducks
    final layers = _layerTargets();
    for (final (name, down, up) in const [('main', 200, 800), ('bed', 800, 800), ('pulse', 2000, 2000)]) {
      final to = layers[name]!;
      final travel = name == 'main' ? 0.369 : (name == 'bed' ? 0.499 : 1.0);
      _layer[name] = crossfade == Duration.zero ? to : toward(_layer[name]!, to, travel * share(Duration(milliseconds: to < _layer[name]! ? down : up)));
    }
    for (final s in LoopSlot.values) {
      _gain[s] = toward(_gain[s]!, _gainTo[s]!, step * 1.6);
      for (final l in _lanes[s]!.toList()) {
        l.level = toward(l.level, l.rising ? 1 : 0, s == LoopSlot.bgm ? musicStep : step);
        if (!l.rising && l.level == 0) await _drop(l);
      }
    }
    await _send();
    _finishFade();
  }

  void _record(String result) {
    final f = _fade!;
    _fade = null;
    final actual = clock().difference(f.since);
    if (result == 'done' && actual > f.target + const Duration(milliseconds: 400)) result = 'slow';
    fades.add(MusicFade(f.from, f.to, f.target, actual, f.waited, result));
    if (fades.length > 20) fades.removeAt(0);
    debugPrint('${fades.last}');
  }

  /// Done means: the new piece is at full level and the old one is stopped.
  void _finishFade() {
    if (_fade == null) return;
    final lanes = _lanes[LoopSlot.bgm]!;
    if (lanes.isNotEmpty && lanes.every((l) => l.id == _fade!.to && l.level == 1)) {
      _musicFade = null;
      _record('done');
    }
  }

  Future<void> _changeMusic(String id, Duration fade, Duration waited) async {
    _pending = null;
    final from = _wanted[LoopSlot.bgm];
    if (from == id) return;
    if (_fade != null) _record('interrupted'); // goes on from where the volumes are
    final heard = _lanes[LoopSlot.bgm]!.isNotEmpty && crossfade != Duration.zero;
    _musicFade = heard ? fade : null;
    if (heard && from != null) _fade = (from: from, to: id, target: fade, waited: waited, since: clock());
    await _loop(LoopSlot.bgm, id);
    if (!_lanes[LoopSlot.bgm]!.any((l) => l.id == id)) _fade = null; // nothing to blend into
  }

  /// Time until the running piece reaches the end of a phrase.
  Duration _untilPhraseEnd(String id) {
    final phrase = ((kPhraseSeconds[id] ?? 8) * 1000000).round();
    final played = clock().difference(_musicSince ?? clock()).inMicroseconds;
    return Duration(microseconds: phrase - played % phrase);
  }

  /// The three layers are three players without a shared clock: if one has
  /// wandered off by more than 80 ms it is put back beside the tune.
  Future<void> _resync() async {
    final now = clock();
    if (_synced != null && now.difference(_synced!) < const Duration(seconds: 10)) return;
    _synced = now;
    final lanes = _lanes[LoopSlot.bgm]!.where((l) => l.id == _wanted[LoopSlot.bgm] && l.layer.isNotEmpty).toList();
    final lead = lanes.where((l) => l.layer == 'main').firstOrNull;
    if (lead == null || !_active) return;
    final loop = ((kLoopSeconds[lead.id] ?? 0) * 1000).round();
    for (final l in lanes) {
      if (l == lead || loop == 0) continue;
      await _safe(() async {
        final a = await backend.loopPosition(lead.key), b = await backend.loopPosition(l.key);
        if (a == null || b == null) return;
        var off = (a - b).inMilliseconds % loop;
        if (off > loop / 2) off -= loop;
        if (off.abs() > 80) await backend.seekLoop(l.key, a);
      });
    }
  }

  // ---- motifs
  /// A friend's little tune: after a finished reminder or order, when a little
  /// scene begins, or for a pat. One at a time, never a queue.
  Future<void> motif(String friend, MotifMoment moment) async {
    final id = 'motif_$friend', now = clock();
    if (!_active || volumeOf(AudioTrack.sfx) <= 0) return;
    if (!has(id)) return _skip(id);
    bool within(DateTime? t, Duration d) => t != null && !now.isBefore(t) && now.difference(t) < d;
    if (moment == MotifMoment.pet && within(_petAt[friend], const Duration(minutes: 1))) return;
    final busy = _motifUntil != null && now.isBefore(_motifUntil!);
    if (busy && moment.index <= _motifNow!.index) return;
    if (moment != MotifMoment.commission && within(_motifAt, const Duration(seconds: 8))) return;
    if (moment == MotifMoment.pet) _petAt[friend] = now;
    _motifAt = now;
    _motifNow = moment;
    final length = Duration(milliseconds: ((kMotifSeconds[friend] ?? 3) * 1000).round());
    _motifUntil = now.add(motifDelay + length);
    _motifWait?.cancel();
    if (busy) await _safe(backend.stopMotif);
    final volume = volumeOf(AudioTrack.sfx) * (Comfort.isNight(now) ? 0.708 : 1); // -3 dB at night
    Future<void> start() async {
      if (!_active) return;
      await _safe(() => backend.playMotif(_files[id]!.asset, volume));
      await _mix();
    }

    if (motifDelay == Duration.zero) return start();
    _motifWait = Timer(motifDelay, () => unawaited(start()));
  }

  /// Music and ambience of a time of day: 'dawn', 'day', 'dusk' or 'night'.
  /// A piece that is still missing falls back to the daytime music.
  ///
  /// When the clock moves on, the music waits for the end of its phrase and then
  /// takes [phaseFade]; with [manual] (picked in the menu) it changes at once.
  Future<void> scene(String phase, {String? ambience, bool manual = false}) async {
    final wanted = 'bgm_$phase';
    final bgm = _layersOf(LoopSlot.bgm, wanted).isNotEmpty ? wanted : 'bgm_day';
    final playing = _lanes[LoopSlot.bgm]!.isNotEmpty;
    _island = bgm;
    if (_screen != null) {
      // a screen with its own music is in front; the island's waits behind it
    } else if (bgm == _wanted[LoopSlot.bgm]) {
      _pending = null;
    } else if (manual || !playing || crossfade == Duration.zero || !_active) {
      await _changeMusic(bgm, crossfade, Duration.zero);
    } else if (_pending?.id != bgm) {
      _pending = (id: bgm, since: clock(), at: clock().add(_untilPhraseEnd(_wanted[LoopSlot.bgm]!)));
    }
    await _loop(LoopSlot.ambience, ambience ?? (phase == 'night' ? 'amb_night_meadow' : 'amb_sky_breeze'));
    await _mix();
  }

  /// The screen in front has its own music ([piece], one of [kScreenMusic]), or
  /// null for the island's. A piece this build does not have keeps the island's.
  Future<void> screenMusic(String? piece) async {
    _routed = true;
    _atHome = false;
    _screen = piece != null && has(piece) ? piece : null;
    final next = _screen ?? _island;
    if (next == null) return;
    _pending = null;
    if (next != _wanted[LoopSlot.bgm]) await _changeMusic(next, screenFade, Duration.zero);
    await _mix();
  }

  /// The home screen: the island's music of this hour (or of the chosen time).
  Future<void> homeMusic() async {
    final choice = prefs.islandTime;
    final wanted = 'bgm_${choice == 'auto' ? phaseForHour(clock().hour).name : choice}';
    _island = _layersOf(LoopSlot.bgm, wanted).isNotEmpty ? wanted : 'bgm_day';
    await screenMusic(null);
    _atHome = true;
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
    await _resync();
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
    _building = false;
    // once the screens choose the music, leaving the island only ends its sounds
    if (!_routed) {
      _pending = null;
      if (_fade != null) _record('cut');
      _musicFade = null;
      _island = null;
    }
    _stepBack();
    for (final s in LoopSlot.values) {
      if (s != LoopSlot.bgm || !_routed) await _loop(s, null);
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
      _motifWait?.cancel();
      _motifUntil = null;
      await _safe(backend.stopMotif);
      _pausedAt = clock();
      // a blend does not go on in the background: back again, it is simply the new piece
      if (_pending != null) await _changeMusic(_pending!.id, Duration.zero, clock().difference(_pending!.since));
      if (_fade != null) _record('cut');
      _musicFade = null;
      for (final l in _lanes[LoopSlot.bgm]!.toList()) {
        if (!l.rising) {
          await _drop(l);
        } else {
          l.level = 1;
        }
      }
      await _safe(backend.pauseLoops);
      return;
    }
    if (_pausedAt != null && _musicSince != null) _musicSince = _musicSince!.add(clock().difference(_pausedAt!));
    await _safe(backend.resumeLoops);
    if (_atHome) await homeMusic(); // the hour may have moved on meanwhile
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
    _motifWait?.cancel();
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
  AudioPlayer? _motif;
  double _motifVolume = 0;

  static final _mix = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none, // never stops the user's own music or podcast
    ),
  );

  static Source _source(String asset) => AssetSource(asset.replaceFirst('assets/', ''));

  @override
  Future<void> startLoop(String lane, String asset, double volume, {bool held = false}) async {
    final p = _loops.putIfAbsent(lane, AudioPlayer.new);
    await p.setAudioContext(_mix);
    await p.setReleaseMode(ReleaseMode.loop);
    if (!held) return p.play(_source(asset), volume: volume);
    await p.stop();
    await p.setSource(_source(asset));
    await p.setVolume(volume);
  }

  @override
  Future<void> releaseLoops(List<String> lanes) async => Future.wait([for (final l in lanes) if (_loops[l] case final p?) p.resume()]);

  @override
  Future<Duration?> loopPosition(String lane) async => _loops[lane]?.getCurrentPosition();

  @override
  Future<void> seekLoop(String lane, Duration to) async => _loops[lane]?.seek(to);

  @override
  Future<void> playMotif(String asset, double volume) async {
    var p = _motif;
    if (p == null) {
      p = _motif = AudioPlayer();
      await p.setAudioContext(_mix);
      await p.setReleaseMode(ReleaseMode.stop);
    }
    await p.stop();
    _motifVolume = volume;
    await p.play(_source(asset), volume: volume);
  }

  @override
  Future<void> stopMotif() async {
    final p = _motif;
    if (p == null || p.state != PlayerState.playing) return;
    for (var i = 3; i > 0; i--) {
      await p.setVolume(_motifVolume * i / 4);
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    await p.stop();
  }

  @override
  Future<void> setLoopVolume(String lane, double volume) async => _loops[lane]?.setVolume(volume);

  @override
  Future<void> stopLoop(String lane) async => _loops[lane]?.release();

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
  Future<void> pauseLoops() async => Future.wait([for (final p in _loops.values) p.pause()]);

  @override
  Future<void> resumeLoops() async => Future.wait([for (final p in _loops.values) if (p.state == PlayerState.paused) p.resume()]);

  @override
  Future<void> dispose() async {
    for (final p in [..._loops.values, ..._pool, ?_motif]) {
      await p.dispose();
    }
  }
}
