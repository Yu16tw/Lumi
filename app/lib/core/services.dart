import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'audio_service.dart';
import 'backup.dart';
import 'backup_code.dart';
import 'db.dart';
import 'home_widget.dart';
import 'host.dart';
import 'economy/notices.dart';
import 'models.dart';
import 'notif_copy.dart';
import 'prefs.dart';
import 'scheduler.dart';
import 'store.dart';
import 'undo_store.dart';

const _channels = <String, String>{
  'lumi_chime_v': '星光鈴・震動',
  'lumi_chime_q': '星光鈴',
  'lumi_bell_v': '雲朵鐘・震動',
  'lumi_bell_q': '雲朵鐘',
  'lumi_default_v': '手機預設音・震動',
  'lumi_default_q': '手機預設音',
  'lumi_none_v': '只有震動',
  'lumi_none_q': '靜音通知',
};

/// flutter_local_notifications implementation of [NotifBackend].
/// Everything the app wants from the system's notifications.
abstract class AppNotifBackend implements NotifBackend {
  bool get exact;

  /// False where nothing can ring while the app is closed (web).
  bool get canRing;
  Future<void> init(void Function(NotificationResponse) onResponse);
  Future<void> refreshPermissions();
  Future<bool> notificationsEnabled();
  Future<bool> requestNotifications();
  Future<bool> requestExact();
  Future<NotificationResponse?> launchResponse();
}

/// Web version: a browser page can not set an alarm for later. Reminders are
/// shown inside the app, and the settings say so plainly.
class SilentNotifBackend implements AppNotifBackend {
  @override
  bool get exact => false;
  @override
  bool get canRing => false;
  @override
  Future<void> init(void Function(NotificationResponse) onResponse) async {}
  @override
  Future<void> refreshPermissions() async {}
  @override
  Future<bool> notificationsEnabled() async => false;
  @override
  Future<bool> requestNotifications() async => false;
  @override
  Future<bool> requestExact() async => false;
  @override
  Future<NotificationResponse?> launchResponse() async => null;
  @override
  Future<List<PendingNotif>> pending() async => const [];
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<void> cancelAll() async {}
  @override
  Future<void> schedule(NotifSpec s) async {}
}

/// Android, and iPhone when the app is side-loaded.
class AndroidNotifBackend implements AppNotifBackend {
  final plugin = FlutterLocalNotificationsPlugin();
  @override
  bool exact = false;
  @override
  bool get canRing => true;
  IOSFlutterLocalNotificationsPlugin? get _ios => plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> init(void Function(NotificationResponse) onResponse) async {
    await plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_stat_lumi'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory('lumi', actions: [
              DarwinNotificationAction.plain('done', '完成', options: {DarwinNotificationActionOption.foreground}),
              DarwinNotificationAction.plain('snooze', '稍後提醒', options: {DarwinNotificationActionOption.foreground}),
            ]),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: onResponse,
    );
    for (final e in _channels.entries) {
      final parts = e.key.split('_');
      final sound = parts[1];
      await _android?.createNotificationChannel(AndroidNotificationChannel(
        e.key,
        e.value,
        description: 'LUMI 星光委託所的提醒',
        importance: Importance.high,
        playSound: sound != 'none',
        sound: (sound == 'chime' || sound == 'bell') ? RawResourceAndroidNotificationSound('lumi_$sound') : null,
        enableVibration: parts[2] == 'v',
      ));
    }
    await _android?.createNotificationChannel(const AndroidNotificationChannel(
      kIslandChannel,
      '雲海空島（安靜）',
      description: '漂浮信箱等空島小消息，和提醒完全分開',
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
    ));
    await refreshPermissions();
  }

  @override
  Future<void> refreshPermissions() async {
    exact = _ios != null || (await _android?.canScheduleExactNotifications() ?? false);
  }

  @override
  Future<bool> notificationsEnabled() async => _ios != null ? (await _ios!.checkPermissions())?.isEnabled ?? false : await _android?.areNotificationsEnabled() ?? false;
  @override
  Future<bool> requestNotifications() async =>
      _ios != null ? await _ios!.requestPermissions(alert: true, sound: true) ?? false : await _android?.requestNotificationsPermission() ?? false;
  @override
  Future<bool> requestExact() async {
    await _android?.requestExactAlarmsPermission();
    await refreshPermissions();
    return exact;
  }

  @override
  Future<NotificationResponse?> launchResponse() async {
    final d = await plugin.getNotificationAppLaunchDetails();
    return (d?.didNotificationLaunchApp ?? false) ? d!.notificationResponse : null;
  }

  @override
  Future<List<PendingNotif>> pending() async =>
      (await plugin.pendingNotificationRequests()).map((r) => PendingNotif(r.id, r.payload)).toList();

  @override
  Future<void> cancel(int id) => plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => plugin.cancelAll();

  @override
  Future<void> schedule(NotifSpec s) async {
    final quiet = !s.actions;
    final at = tz.TZDateTime(tz.local, s.at.year, s.at.month, s.at.day, s.at.hour, s.at.minute);
    final details = AndroidNotificationDetails(
      s.channel,
      _channels[s.channel] ?? 'LUMI',
      channelDescription: quiet ? '漂浮信箱等空島小消息，和提醒完全分開' : 'LUMI 星光委託所的提醒',
      importance: quiet ? Importance.low : Importance.high,
      priority: quiet ? Priority.low : Priority.high,
      icon: 'ic_stat_lumi',
      largeIcon: DrawableResourceAndroidBitmap(s.largeIcon),
      color: const Color(0xFF9C84D6),
      category: quiet ? AndroidNotificationCategory.status : AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(s.body),
      actions: quiet
          ? const []
          : const [
              AndroidNotificationAction('done', '完成', showsUserInterface: true),
              AndroidNotificationAction('snooze', '稍後提醒', showsUserInterface: true),
            ],
    );
    await plugin.zonedSchedule(
      id: s.id,
      scheduledDate: at,
      notificationDetails: NotificationDetails(android: details, iOS: DarwinNotificationDetails(categoryIdentifier: quiet ? null : 'lumi', presentSound: !quiet)),
      androidScheduleMode: exact && !quiet ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      title: s.title,
      body: s.body,
      payload: s.payload,
      matchDateTimeComponents: switch (s.match) {
        'time' => DateTimeComponents.time,
        'dow' => DateTimeComponents.dayOfWeekAndTime,
        'dom' => DateTimeComponents.dayOfMonthAndTime,
        _ => null,
      },
    );
  }
}

/// Opens a file through Android's document picker (no storage permission).
class BackupFiles {
  static Future<bool> save(String name, String content) => hostSaveText(name, content);
  static Future<String?> open() => hostOpenText();
}

class Boot {
  final AppStore? store;
  final DbOpenResult db;
  final Prefs prefs;
  final String backupDir;

  /// The web version is already open in another tab.
  final bool busy;
  Boot(this.store, this.db, this.prefs, this.backupDir, {this.busy = false});
}

/// App-wide services, created once in [bootstrap].
class Services {
  static AppStore? _store;
  static AppStore get store => _store!;
  static set store(AppStore s) => _store = s;

  /// False until the data has been opened.
  static bool get ready => _store != null;
  static late AppNotifBackend notif;
  static late String backupDir;
  static UndoStore? undo;
  static String timeZone = 'UTC';

  /// Null in tests and until the app has started: sound is always optional.
  static AudioService? audio;

  /// A notification the user tapped; the UI consumes it.
  static final pendingTap = ValueNotifier<({NotifTarget target, String? action})?>(null);
}

Future<String> _setLocalTimeZone() async {
  tzdata.initializeTimeZones();
  try {
    final info = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(info.identifier));
    return info.identifier;
  } catch (_) {
    // Fall back to any zone with the device's current offset.
    final off = DateTime.now().timeZoneOffset;
    for (final l in tz.timeZoneDatabase.locations.values) {
      if (tz.TZDateTime.now(l).timeZoneOffset == off) {
        tz.setLocalLocation(l);
        return l.name;
      }
    }
    return 'UTC';
  }
}

Future<Boot> bootstrap() async {
  Services.timeZone = await _setLocalTimeZone();
  final prefs = Prefs(await SharedPreferences.getInstance());
  await prefs.migrate();
  // two tabs writing one database would ruin it
  if (!await hostLock()) return Boot(null, const DbOpenResult(), prefs, '', busy: true);
  final HostStorage host;
  try {
    host = await hostStorage();
  } catch (e) {
    return Boot(null, DbOpenResult(error: e), prefs, '');
  }
  final backupDir = host.snapshots;
  Services.backupDir = backupDir;
  Services.undo = hostUndoStore(backupDir);
  final res = await openLumiDb(
    factory: host.factory,
    path: host.dbPath,
    backupDir: host.dbBackups,
    copyAside: host.copyAside,
    shared: host.shared,
  );
  if (!res.ok) return Boot(null, res, prefs, backupDir);

  final AppNotifBackend notif = kWebApp ? SilentNotifBackend() : AndroidNotifBackend();
  Services.notif = notif;
  if (kWebApp) unawaited(hostKeepStorage());
  final store = AppStore(db: res.db!, prefs: prefs, scheduler: ReminderScheduler(notif));
  Services.store = store;
  await store.load();
  try {
    store.notifCopy = await NotifCopy.load(prefs.sp);
  } catch (e) {
    debugPrint('notification lines not loaded: $e');
  }
  try {
    await notif.init(_onNotification);
    final launch = await notif.launchResponse();
    if (launch != null) _onNotification(launch);
    await store.syncNotifications();
    await prefs.setLastTimeZone(Services.timeZone);
  } catch (e) {
    debugPrint('notification setup failed: $e');
  }
  HomeWidget.follow(store);
  final audio = AudioService(prefs, PlayersBackend());
  Services.audio = audio;
  unawaited(audio.init());
  unawaited(autoSnapshot(res.db!, prefs, backupDir).catchError((Object e) {
    debugPrint('auto backup failed: $e');
    return null;
  }));
  return Boot(store, res, prefs, backupDir);
}

void _onNotification(NotificationResponse r) {
  final t = ReminderScheduler.parse(r.payload, DateTime.now());
  if (t == null) return;
  Services.pendingTap.value = (target: t, action: r.actionId);
}

/// Called when the app comes back to the foreground: picks up a time-zone or
/// date change and permission changes, then re-syncs the schedule.
Future<void> onResume() async {
  try {
    final zone = await _setLocalTimeZone();
    Services.timeZone = zone;
    await Services.notif.refreshPermissions();
    await Services.store.syncNotifications();
    await Services.store.prefs.setLastTimeZone(zone);
    Services.store.touch();
  } catch (e) {
    debugPrint('resume sync failed: $e');
  }
}

/// Handles a notification action / tap that was queued in [Services.pendingTap].
Future<String?> handleTap(({NotifTarget target, String? action}) t) async {
  final s = Services.store;
  final r = s.reminderById(t.target.reminderId);
  if (r == null || r.deleted) return null;
  // an alert from before an import may carry the number of another reminder
  final at = t.target.occurrence;
  if (t.target.uid != null && t.target.uid != r.uid) return null;
  // only a time the rule really has can be answered from an alert
  if (!r.occursOn(at) || !r.times.contains(at.hour * 60 + at.minute)) return 'open';
  if (t.action == 'done') {
    await s.act(r, t.target.occurrence, OccStatus.done);
    return 'done';
  }
  if (t.action == 'snooze') {
    await s.act(r, t.target.occurrence, OccStatus.snoozed);
    return 'snooze';
  }
  return 'open';
}

String backupFileName(DateTime n) =>
    'LUMI-backup-${n.year}${two(n.month)}${two(n.day)}-${two(n.hour)}${two(n.minute)}.json';

Future<String> exportJson() async => encodeBackup(await exportData(Services.store.db, Services.store.prefs));

/// Replaces the data with [text]. What was here is put aside first, on every
/// platform; if that is not possible nothing is imported.
Future<void> importJson(String text) async {
  final data = readBackup(text);
  final s = Services.store;
  final undo = Services.undo ?? FileUndoStore(Services.backupDir);
  try {
    await undo.write(await exportJson());
  } catch (_) {
    throw BackupError('沒辦法先把目前的資料另存一份（空間可能不夠），所以沒有匯入');
  }
  BackupPartly? partly;
  try {
    await importData(s.db, s.prefs, data);
  } on BackupPartly catch (e) {
    partly = e;
  } catch (_) {
    await undo.discard().catchError((Object _) {});
    rethrow;
  }
  try {
    await s.load();
    // alerts already on screen belong to the old data
    await Services.notif.cancelAll();
    await s.syncNotifications();
  } catch (e) {
    debugPrint('after import: $e');
    throw BackupPartly('資料已經匯入，但提醒沒有重新排定，請關掉 LUMI 再開一次');
  }
  if (partly != null) throw partly;
}
