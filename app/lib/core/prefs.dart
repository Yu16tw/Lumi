import 'package:shared_preferences/shared_preferences.dart';

import '../data.dart' show heirOf;
import 'look.dart';

/// User preferences (SharedPreferences), versioned like the database: a newer
/// app only ever adds missing defaults and never resets a value the user set.
class Prefs {
  static const version = 4;
  static const _exportable = <String>{
    'nickname',
    'default_companion',
    'default_snooze',
    'default_notify_style',
    'default_sound',
    'onboarded',
    'island_time',
    'audio_bgm',
    'audio_ambience',
    'audio_sfx',
    'audio_muted',
    'island_notices',
    'island_rhythm',
    'quality_mode',
    'far_low_fps',
    'particles',
    'haptics',
    'reduced_motion',
    'high_contrast',
    'minimap_open',
    'tour_step',
    'book_tour_seen',
    'med_notice_seen',
    'weather_show',
    'weather_mode',
    'ambience_on',
    'festival_on',
    'text_size',
    'bold_marks',
    'building_favorites',
    'mood_stickers',
    'island_look',
    noteExtrasKey,
    noteDraftsKey,
    noteTagsKey,
    reminderExtrasKey,
    reminderStepsKey,
  };

  /// 委託的旗標與子任務勾選, keyed by reminder uid (see `ReminderExtras`).
  static const reminderExtrasKey = 'reminder_extras', reminderStepsKey = 'reminder_steps_done';

  String? get reminderExtras => _text(reminderExtrasKey);
  Future<void> setReminderExtras(String v) => sp.setString(reminderExtrasKey, v);
  String? get reminderStepsDone => _text(reminderStepsKey);
  Future<void> setReminderStepsDone(String v) => sp.setString(reminderStepsKey, v);

  String? _text(String k) => switch (sp.get(k)) { final String v => v, _ => null };

  /// Flags and ticks belong to the reminders they came with.
  Future<void> clearReminderData() async {
    await sp.remove(reminderExtrasKey);
    await sp.remove(reminderStepsKey);
  }

  /// 星光手札's extras, keyed by note id (see `NoteBook`).
  static const noteExtrasKey = 'note_extras', noteDraftsKey = 'note_drafts', noteTagsKey = 'note_tags';

  /// Note ids mean something only next to the notes they came with.
  Future<void> clearNoteData() async {
    for (final k in const [noteExtrasKey, noteDraftsKey, noteTagsKey]) {
      await sp.remove(k);
    }
  }

  static const _numbers = {'default_snooze', 'audio_bgm', 'audio_ambience', 'audio_sfx', 'particles', 'tour_step', 'text_size'};
  static const _switches = {
    'onboarded', 'audio_muted', 'island_notices', 'far_low_fps', 'haptics', 'reduced_motion', 'high_contrast', //
    'minimap_open', 'book_tour_seen', 'med_notice_seen', 'ambience_on', 'festival_on', 'weather_show', 'bold_marks',
  };

  final SharedPreferences sp;
  Prefs(this.sp);

  Future<void> migrate() async {
    final v = sp.getInt('prefs_version') ?? 0;
    Future<void> def(String k, Object val) async {
      if (sp.containsKey(k)) return;
      if (val is String) await sp.setString(k, val);
      if (val is int) await sp.setInt(k, val);
      if (val is bool) await sp.setBool(k, val);
    }

    if (v < 1) {
      await def('nickname', '');
      await def('default_companion', 'doris');
      await def('default_snooze', 10);
      await def('default_notify_style', 'sound_vibrate');
      await def('default_sound', 'chime');
      await def('onboarded', false);
    }
    if (v < 2) {
      // 1.4.0: sound, island notices, rhythm and picture quality
      await def('audio_bgm', 60);
      await def('audio_ambience', 50);
      await def('audio_sfx', 80);
      await def('audio_muted', false);
      await def('island_notices', false);
      await def('island_rhythm', 'standard');
      await def('quality_mode', 'flagship');
      await def('far_low_fps', true);
      await def('particles', 100);
      await def('haptics', true);
    }
    if (v < 3) {
      // 1.4.0, second part: comfort, map, island guide, medicine notice
      await def('reduced_motion', false);
      await def('high_contrast', false);
      await def('minimap_open', false);
      await def('tour_step', 0);
      await def('med_notice_seen', false);
    }
    if (v < 4) {
      // 1.5.0: weather, its sound, festivals and comfort
      await def('weather_mode', 'auto');
      await def('ambience_on', true);
      await def('festival_on', true);
      await def('text_size', 100);
      await def('bold_marks', false);
    }
    // Future versions: `if (v < 5) { ... }`: add, never clear.
    if (v != version) await sp.setInt('prefs_version', version);
  }

  String get nickname => sp.getString('nickname') ?? '';
  Future<void> setNickname(String v) => sp.setString('nickname', v.trim());

  String get defaultCompanion {
    final v = sp.getString('default_companion') ?? 'doris';
    return heirOf[v] ?? v;
  }

  Future<void> setDefaultCompanion(String v) => sp.setString('default_companion', v);

  int get defaultSnooze => sp.getInt('default_snooze') ?? 10;
  Future<void> setDefaultSnooze(int v) => sp.setInt('default_snooze', v);

  String get defaultNotifyStyle => sp.getString('default_notify_style') ?? 'sound_vibrate';
  Future<void> setDefaultNotifyStyle(String v) => sp.setString('default_notify_style', v);

  String get defaultSound => sp.getString('default_sound') ?? 'chime';
  Future<void> setDefaultSound(String v) => sp.setString('default_sound', v);

  bool get onboarded => sp.getBool('onboarded') ?? false;
  Future<void> setOnboarded() => sp.setBool('onboarded', true);

  /// 空島時段: auto (follows the clock), dawn, day, dusk or night.
  String get islandTime => sp.getString('island_time') ?? 'auto';
  Future<void> setIslandTime(String v) => sp.setString('island_time', v);

  // ---- 1.4.0
  /// Volume of a track ('bgm', 'ambience', 'sfx') in percent.
  int audioVolume(String track) => sp.getInt('audio_$track') ?? 60;
  Future<void> setAudioVolume(String track, int percent) => sp.setInt('audio_$track', percent);
  bool get audioMuted => sp.getBool('audio_muted') ?? false;
  Future<void> setAudioMuted(bool v) => sp.setBool('audio_muted', v);

  /// Quiet notices about the island (mailbox, full storage). Completely
  /// separate from the reminders for medicine, water and notes.
  bool get islandNotices => sp.getBool('island_notices') ?? false;
  Future<void> setIslandNotices(bool v) => sp.setBool('island_notices', v);

  /// Each permission is asked for once while saving a reminder; after that only
  /// the line in 星光委託所 says so. Belongs to this phone, never in a backup.
  bool get notifAsked => sp.getBool('notif_asked') ?? false;
  Future<void> setNotifAsked() => sp.setBool('notif_asked', true);
  bool get exactAsked => sp.getBool('exact_asked') ?? false;
  Future<void> setExactAsked() => sp.setBool('exact_asked', true);

  bool get nightSoft => sp.getBool('night_soft') ?? true;
  Future<void> setNightSoft(bool v) => sp.setBool('night_soft', v);
  /// Show the next reminder's title on the Android home screen widget. Off until
  /// asked for, and never carried to another device with a backup.
  bool get widgetTitles => sp.getBool('widget_titles') ?? false;
  Future<void> setWidgetTitles(bool v) => sp.setBool('widget_titles', v);

  /// 'standard' (30 m / 1 h / 2 h) or 'relaxed' (1 h / 2 h / 4 h).
  String get islandRhythm => sp.getString('island_rhythm') ?? 'standard';
  Future<void> setIslandRhythm(String v) => sp.setString('island_rhythm', v);

  /// 'flagship' or 'saver'.
  String get qualityMode => sp.getString('quality_mode') ?? 'flagship';
  Future<void> setQualityMode(String v) => sp.setString('quality_mode', v);
  bool get farLowFps => sp.getBool('far_low_fps') ?? true;
  Future<void> setFarLowFps(bool v) => sp.setBool('far_low_fps', v);

  /// Particle density in percent.
  int get particles => sp.getInt('particles') ?? 100;
  Future<void> setParticles(int v) => sp.setInt('particles', v);
  bool get haptics => sp.getBool('haptics') ?? true;
  Future<void> setHaptics(bool v) => sp.setBool('haptics', v);

  /// Comfort: fewer moving things, and a soft but stronger contrast.
  bool get reducedMotion => sp.getBool('reduced_motion') ?? false;
  Future<void> setReducedMotion(bool v) => sp.setBool('reduced_motion', v);
  bool get highContrast => sp.getBool('high_contrast') ?? false;
  Future<void> setHighContrast(bool v) => sp.setBool('high_contrast', v);

  /// Larger, darker status marks. Their shapes tell them apart either way.
  bool get boldMarks => sp.getBool('bold_marks') ?? false;
  Future<void> setBoldMarks(bool v) => sp.setBool('bold_marks', v);

  bool get minimapOpen => sp.getBool('minimap_open') ?? false;
  Future<void> setMinimapOpen(bool v) => sp.setBool('minimap_open', v);

  /// Step of the island guide, 0..3; [tourDone] when finished or skipped.
  static const tourDone = 4;
  int get tourStep => sp.getInt('tour_step') ?? 0;

  /// The one card that points at the handbook button has been shown.
  bool get bookTourSeen => sp.getBool('book_tour_seen') ?? false;
  Future<void> setBookTourSeen() => sp.setBool('book_tour_seen', true);
  Future<void> setTourStep(int v) => sp.setInt('tour_step', v);

  /// "Only a personal record, no medical advice" has been read.
  bool get medNoticeSeen => sp.getBool('med_notice_seen') ?? false;
  Future<void> setMedNoticeSeen(bool v) => sp.setBool('med_notice_seen', v);

  // ---- 1.5.0: the switch for the weather pictures (read with a fallback)
  bool get weatherShown => sp.getBool('weather_show') ?? true;
  Future<void> setWeatherShown(bool v) => sp.setBool('weather_show', v);

  // ---- 1.5.0
  static const weatherModes = ['auto', 'clear', 'rain', 'mist'];
  static const textSizes = [100, 115, 130];

  String get weatherMode {
    final v = sp.getString('weather_mode');
    return weatherModes.contains(v) ? v! : 'auto';
  }

  Future<void> setWeatherMode(String v) => sp.setString('weather_mode', v);

  /// Weather and island ambience; the volume itself is kept while off.
  bool get ambienceOn => sp.getBool('ambience_on') ?? true;
  Future<void> setAmbienceOn(bool v) => sp.setBool('ambience_on', v);
  bool get festivalOn => sp.getBool('festival_on') ?? true;
  Future<void> setFestivalOn(bool v) => sp.setBool('festival_on', v);

  /// 雪絨聖誕 and whatever looks come later. Off until chosen; read with a
  /// fallback, so it needs no new prefs_version.
  IslandLook get islandLook => IslandLook.of(sp.getString('island_look'));
  Future<void> setIslandLook(IslandLook v) => sp.setString('island_look', v.key);

  /// The app's own text size in percent, on top of the phone's.
  int get textSize {
    final v = sp.getInt('text_size');
    return textSizes.contains(v) ? v! : 100;
  }

  Future<void> setTextSize(int v) => sp.setInt('text_size', v);

  /// Starred buildings in the shop, kept as one comma-separated line.
  Set<String> get favoriteBuildings => {...?sp.getString('building_favorites')?.split(',').where((id) => id.isNotEmpty)};
  Future<void> setFavoriteBuildings(Set<String> ids) => sp.setString('building_favorites', ids.join(','));
  /// When the app was last in front, for the welcome-back card. Belongs to this
  /// phone, never in a backup.
  int? get lastSeen => sp.getInt('last_seen');
  Future<void> setLastSeen(DateTime v) => sp.setInt('last_seen', v.millisecondsSinceEpoch);

  String? get lastTimeZone => sp.getString('last_tz');
  Future<void> setLastTimeZone(String v) => sp.setString('last_tz', v);

  String? get lastAutoBackup => sp.getString('last_auto_backup');
  Future<void> setLastAutoBackup(String v) => sp.setString('last_auto_backup', v);

  Map<String, Object> exportAll() => {
        for (final k in _exportable)
          if (sp.get(k) != null) k: sp.get(k)!,
      };

  Future<void> importAll(Map<String, dynamic> m) async {
    for (final e in m.entries) {
      if (!_exportable.contains(e.key)) continue;
      final v = e.value;
      // a value of the wrong kind would break every later read, so it is left out
      if (_switches.contains(e.key)) {
        if (v is bool) await sp.setBool(e.key, v);
      } else if (_numbers.contains(e.key)) {
        if (v is num) await sp.setInt(e.key, v.toInt());
      } else if (v is String) {
        await sp.setString(e.key, v);
      }
    }
  }
}
