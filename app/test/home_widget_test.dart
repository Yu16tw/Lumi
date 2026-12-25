// Data of the Android home screen widget, and that its Android side is complete:
// every id, layout, string and receiver that the Kotlin code names must exist.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/home_widget.dart';
import 'package:lumi/core/models.dart';
import 'package:lumi/core/store.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestEnv env;
  late Clock clock;
  late AppStore store;

  setUp(() async {
    env = await TestEnv.create();
    clock = Clock(DateTime(2026, 12, 30, 9));
    store = makeStore(await env.open(kDbVersion), await testPrefs({'nickname': '小米', 'default_companion': 'luna'}), FakeBackend(), clock);
    await store.load();
  });
  tearDown(() async {
    await store.db.close();
    await env.dispose();
  });

  Future<Reminder> add(String title, List<int> times, {String cat = 'water', MedInfo? med, Repeat repeat = Repeat.daily}) async {
    final id = await store.saveReminder(store.draft(categoryKey: cat).copyWith(title: title, times: times, med: med, repeat: repeat, startDate: dateOnly(clock.now)));
    return store.reminderById(id)!;
  }

  test('counts today and the coming days, over New Year', () async {
    final w = await add('喝水', [600, 720, 900]);
    await add('只有今天', [1200], repeat: Repeat.once);
    var p = await HomeWidget.payloadOf(store);
    var days = (p['days']! as Map).cast<String, Map<String, String>>();
    expect(days.keys, ['2026-12-30', '2026-12-31', '2027-01-01', '2027-01-02', '2027-01-03', '2027-01-04', '2027-01-05']);
    expect(days['2026-12-30']!['title'], '今天還有 4 份委託');
    expect(days['2027-01-01']!['title'], '今天還有 3 份委託');
    expect(days['2026-12-30']!['line'], startsWith('小米，'));

    await store.act(w, atMinute(dateOnly(clock.now), 600), OccStatus.done);
    p = await HomeWidget.payloadOf(store);
    days = (p['days']! as Map).cast();
    expect(days['2026-12-30']!['title'], '今天還有 3 份委託');
  });

  test('all done, and a day without notices, are both good news', () async {
    var days = ((await HomeWidget.payloadOf(store))['days']! as Map).cast<String, Map<String, String>>();
    expect(days['2026-12-30']!['title'], '今天沒有委託，好好休息');
    final r = await add('伸展', [600], repeat: Repeat.once);
    await store.act(r, atMinute(dateOnly(clock.now), 600), OccStatus.done);
    days = ((await HomeWidget.payloadOf(store))['days']! as Map).cast();
    expect(days['2026-12-30']!['title'], '今天的委託都完成了');
    expect(days['2026-12-31']!['title'], '今天沒有委託，好好休息');
  });

  test('titles show only after they were switched on, and go again when off', () async {
    await add('秘密的事', [600]);
    Future<String> today() async => (((await HomeWidget.payloadOf(store))['days']! as Map)['2026-12-30'] as Map)['line'] as String;
    expect(await today(), isNot(contains('秘密')));
    await store.prefs.setWidgetTitles(true);
    expect(await today(), '10:00 秘密的事');
    expect(store.prefs.exportAll().keys, isNot(contains('widget_titles')), reason: 'stays on this phone');
    await store.prefs.setWidgetTitles(false);
    expect(await today(), isNot(contains('秘密')));
  });

  test('private: no title and no medicine name leaves the app', () async {
    await add('秘密的事', [600]);
    await add('吃藥', [700], cat: 'med', med: const MedInfo(name: '某某錠', dosage: '1', unit: '顆'));
    final json = jsonEncode(await HomeWidget.payloadOf(store));
    for (final t in ['秘密', '某某錠', '吃藥']) {
      expect(json, isNot(contains(t)));
    }
    for (final t in [...HomeWidget.lines, json]) {
      for (final bad in ['忘記', '漏', '逾期', '連續', '落後', '快點', '該']) {
        expect(t, isNot(contains(bad)));
      }
    }
  });

  test('is sent once per change, and its absence never disturbs the app', () async {
    final sent = <String>[];
    const ch = MethodChannel('lumi/widget');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    await HomeWidget.sync(store); // no Android side: silently nothing
    m.setMockMethodCallHandler(ch, (c) async {
      if (c.method == 'update') sent.add((c.arguments as Map)['json'] as String);
      return c.method == 'opened' ? 'notes' : 1;
    });
    addTearDown(() => m.setMockMethodCallHandler(ch, null));
    await HomeWidget.sync(store);
    await HomeWidget.sync(store);
    expect(sent, hasLength(1));
    await add('喝水', [600]);
    await HomeWidget.sync(store);
    expect(sent, hasLength(2));

    final opened = <String>[];
    HomeWidget.onOpen(opened.add);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await m.handlePlatformMessage('lumi/widget', const StandardMethodCodec().encodeMethodCall(const MethodCall('open', 'notice')), (_) {});
    expect(opened, ['notes', 'notice']);
  });

  test('the 完成 button goes through the app, once; medicine is asked first', () async {
    final w = await add('喝水', [600, 900]);
    String nextOf(Map<String, Object> p) => (p['days']! as Map).cast<String, Map<String, String>>()['2026-12-30']!['next'] ?? '';
    final first = nextOf(await HomeWidget.payloadOf(store));
    expect(first, 'done:${w.id}|2026-12-30T10:00');
    Future<int> stardust() async => ((await store.db.query('progress', where: "key = 'stardust'")).firstOrNull?['value'] as int?) ?? 0;

    // 復原收回剛給的星光，再按一次不會多拿
    final (result, _, receipt) = await HomeWidget.complete(store, first);
    expect(result, WidgetDone.done);
    expect(await store.undoAct(receipt!), isTrue);
    expect(await stardust(), 0);
    expect(await store.db.query('reminder_logs'), isEmpty);

    expect((await HomeWidget.complete(store, first)).$1, WidgetDone.done);
    final earned = await stardust();
    expect((await HomeWidget.complete(store, first)).$1, WidgetDone.already);
    expect(await stardust(), earned, reason: 'never twice');
    expect((await store.db.query('reminder_logs')).single['status'], 'done');
    expect(nextOf(await HomeWidget.payloadOf(store)), 'done:${w.id}|2026-12-30T15:00');

    for (final bad in ['done:999|2026-12-30T10:00', 'done:x', 'done:${w.id}|2026-12-29T10:00']) {
      expect((await HomeWidget.complete(store, bad)).$1, WidgetDone.nothing, reason: bad);
    }

    final m = await add('吃藥', [700], cat: 'med', med: const MedInfo(name: '某某錠', dosage: '1', unit: '顆'));
    expect((await HomeWidget.complete(store, 'done:${m.id}|2026-12-30T11:40')).$1, WidgetDone.ask);
    expect(await store.db.query('med_intakes'), isEmpty);
  });

  test('another friend on another day, the same all day', () {
    final week = [for (var i = 0; i < 10; i++) HomeWidget.friendOf(DateTime(2026, 12, 20 + i)).id];
    expect(week.toSet().length, greaterThan(4));
    expect(HomeWidget.friendOf(DateTime(2026, 12, 22, 1)).id, HomeWidget.friendOf(DateTime(2026, 12, 22, 23)).id);
  });

  group('android side', () {
    const main = 'android/app/src/main';
    String read(String p) => File('$main/$p').readAsStringSync();
    final kt = read('kotlin/com/lumi/academy/lumi/LumiWidget.kt');
    final layout = read('res/layout/lumi_widget.xml');
    final strings = read('res/values/strings.xml');
    final manifest = read('AndroidManifest.xml');
    final info = read('res/xml/lumi_widget_info.xml');

    test('every resource that is named exists', () {
      for (final m in RegExp(r'R\.id\.(\w+)').allMatches(kt)) {
        expect(layout, contains('@+id/${m[1]}"'), reason: m[0]);
      }
      final all = [kt.replaceAllMapped(RegExp(r'R\.(string|layout|drawable|mipmap)\.(\w+)'), (m) => '@${m[1]}/${m[2]}"'), layout, info, manifest].join('\n');
      for (final m in RegExp(r'@(string|layout|drawable|xml)/(\w+)"').allMatches(all)) {
        final kind = m[1]!, name = m[2]!;
        if (kind == 'string') {
          expect(strings, contains('name="$name"'), reason: name);
        } else {
          final found = Directory('$main/res').listSync().whereType<Directory>().where((d) => d.path.split('/').last.startsWith(kind)).expand((d) => d.listSync()).any((f) => f.path.split('/').last.split('.').first == name);
          expect(found, isTrue, reason: '@$kind/$name');
        }
      }
    });

    test('only views that a home screen can show', () {
      final views = RegExp(r'<(\w+)').allMatches(layout).map((m) => m[1]).toSet()..remove('xml');
      expect({'LinearLayout', 'FrameLayout', 'RelativeLayout', 'TextView', 'ImageView', 'Button'}, containsAll(views));
    });

    test('receiver, provider and permissions', () {
      expect(manifest, contains('android:name=".LumiWidget"'));
      expect(manifest, contains('android.appwidget.action.APPWIDGET_UPDATE'));
      expect(manifest, contains(r'${applicationId}.photos'));
      expect(manifest, contains('android:exported="false"\n            android:grantUriPermissions="true"'));
      expect(manifest, isNot(contains('STORAGE')), reason: 'saving a postcard needs no storage permission');
      expect(manifest, isNot(contains('android.permission.INTERNET')), reason: 'nothing leaves the phone');
      // the reminder machinery is still registered
      for (final r in ['ScheduledNotificationReceiver', 'ScheduledNotificationBootReceiver', 'ActionBroadcastReceiver']) {
        expect(manifest, contains(r));
      }
      expect(RegExp('FLAG_IMMUTABLE').allMatches(kt).length, 2, reason: 'the one open() and the midnight alarm');
    });

    test('channel names agree on both sides', () {
      final activity = read('kotlin/com/lumi/academy/lumi/MainActivity.kt');
      for (final n in ['lumi/widget', 'lumi/photo', 'lumi/backup']) {
        expect(activity, contains('"$n"'));
      }
      expect(kt, contains(RegExp('"days"')));
      expect(kt, contains('"yyyy-MM-dd"'));
    });
  });
}
