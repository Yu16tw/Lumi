import 'package:shared_preferences/shared_preferences.dart';

/// User preferences (SharedPreferences), versioned like the database: a newer
/// app only ever adds missing defaults and never resets a value the user set.
class Prefs {
  static const version = 1;
  static const _exportable = <String>{
    'nickname',
    'default_companion',
    'default_snooze',
    'default_notify_style',
    'default_sound',
    'onboarded',
    'island_time',
  };

  final SharedPreferences sp;
  Prefs(this.sp);

  Future<void> migrate() async {
    final v = sp.getInt('prefs_version') ?? 0;
    if (v < 1) {
      Future<void> def(String k, Object val) async {
        if (sp.containsKey(k)) return;
        if (val is String) await sp.setString(k, val);
        if (val is int) await sp.setInt(k, val);
        if (val is bool) await sp.setBool(k, val);
      }

      await def('nickname', '');
      await def('default_companion', 'puff');
      await def('default_snooze', 10);
      await def('default_notify_style', 'sound_vibrate');
      await def('default_sound', 'chime');
      await def('onboarded', false);
    }
    // Future versions: `if (v < 2) { ... }` — add, never clear.
    if (v != version) await sp.setInt('prefs_version', version);
  }

  String get nickname => sp.getString('nickname') ?? '';
  Future<void> setNickname(String v) => sp.setString('nickname', v.trim());

  String get defaultCompanion => sp.getString('default_companion') ?? 'puff';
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
      if (v is String) await sp.setString(e.key, v);
      if (v is int) await sp.setInt(e.key, v);
      if (v is bool) await sp.setBool(e.key, v);
    }
  }
}
