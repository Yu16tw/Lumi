import 'dart:convert';
import 'dart:io';

import 'package:lumi/core/db.dart';
import 'package:lumi/core/prefs.dart';
import 'package:lumi/core/scheduler.dart';
import 'package:lumi/core/store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Stands in for Android's AlarmManager-backed notification schedule.
class FakeBackend implements NotifBackend {
  final scheduled = <int, NotifSpec>{};
  int cancels = 0;

  @override
  Future<List<PendingNotif>> pending() async => [for (final s in scheduled.values) PendingNotif(s.id, s.payload)];

  /// The time now, when set: repeating alarms then start where the real
  /// plugin would start them, not on the date they were given.
  Clock? clock;

  @override
  Future<void> schedule(NotifSpec s) async => scheduled[s.id] = clock == null || s.match == 'none'
      ? s
      : NotifSpec(
          id: s.id,
          at: ReminderScheduler.systemFirst(s.match, s.at, clock!.now),
          match: s.match,
          title: s.title,
          body: s.body,
          channel: s.channel,
          largeIcon: s.largeIcon,
          payload: s.payload,
          actions: s.actions);

  @override
  Future<void> cancelAll() async => scheduled.clear();

  @override
  Future<void> cancel(int id) async {
    cancels++;
    scheduled.remove(id);
  }

  List<NotifSpec> forReminder(int id) => scheduled.values.where((s) => s.id ~/ kSlots == id).toList();
}

class TestEnv {
  final Directory dir;
  TestEnv(this.dir);

  static Future<TestEnv> create() async {
    sqfliteFfiInit();
    return TestEnv(await Directory.systemTemp.createTemp('lumi_test_'));
  }

  DatabaseFactory get factory => databaseFactoryFfi;
  String get dbPath => '${dir.path}/lumi.db';
  String get backupDir => '${dir.path}/db_backups';

  Future<Database> open(int version, {List<Migration>? migrations}) async {
    final r = await openLumiDb(
        factory: factory, path: dbPath, backupDir: backupDir, target: version, migrations: migrations);
    if (!r.ok) throw StateError('open failed: ${r.error}');
    return r.db!;
  }

  Future<void> dispose() => dir.delete(recursive: true);
}

Future<Prefs> testPrefs([Map<String, Object> init = const {}]) async {
  SharedPreferences.setMockInitialValues(init);
  final p = Prefs(await SharedPreferences.getInstance());
  await p.migrate();
  return p;
}

/// A store over [db] with a fixed clock that tests can move.
class Clock {
  DateTime now;
  Clock(this.now);
  DateTime call() => now;
}

AppStore makeStore(Database db, Prefs prefs, FakeBackend backend, Clock clock) =>
    AppStore(db: db, prefs: prefs, scheduler: ReminderScheduler(backend..clock = clock), clock: clock.call);

/// Cells 12-35 in both directions. Most tests were written when every island began
/// there; [openAround24] gives them that piece of land instead of the south coast.
const testZones = ['zone_1_1', 'zone_1_2', 'zone_2_1', 'zone_2_2'];
Future<void> openAround24(Database db) async {
  await db.update('island_state', {'unlocked_zones_json': jsonEncode(testZones), 'camera_x': 24.0, 'camera_y': 24.0, 'camera_zoom': 1.0});
  await db.execute('UPDATE creature_states SET grid_x = grid_x - 12, grid_y = grid_y - 40');
}
