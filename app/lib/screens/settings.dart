import 'dart:io' show File, FileSystemException;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/perf.dart';
import '../core/audio_service.dart';
import '../core/backup.dart';
import '../core/backup_code.dart';
import '../core/backup_crypto.dart';
import '../widgets/backup_dialogs.dart';
import '../core/host.dart' show kWebApp;
import '../core/db.dart';
import '../core/economy/festival_repo.dart' show learnSnowRecipes;
import '../core/festival.dart';
import '../core/models.dart';
import '../core/prefs.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/ui_sfx.dart';
import '../core/version.dart';
import '../core/dev_sandbox.dart';
import '../core/look.dart';
import '../core/weather.dart';
import '../data.dart';
import '../widgets/book_button.dart';
import '../widgets/comfort.dart';
import '../widgets/med_notice.dart';
import '../widgets/notice_ui.dart';
import '../widgets/status_mark.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'festival_preview.dart';
import 'legal.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  AppStore get store => Services.store;
  late final _nick = TextEditingController(text: store.prefs.nickname);
  bool? _notifOn;
  bool _exact = false;
  int _schema = 0;
  String _busy = '';

  /// Seven taps on the version number open the tester panel.
  int _versionTaps = 0;

  /// The data as it was before the last import.
  String? _undo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nick.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    bool? on;
    try {
      on = await Services.notif.notificationsEnabled();
      await Services.notif.refreshPermissions();
    } catch (_) {}
    final v = await store.schemaVersion;
    String? undo;
    try {
      undo = await Services.undo?.read();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _notifOn = on;
        _exact = Services.notif.exact;
        _schema = v;
        _undo = undo;
      });
    }
  }

  void _toast(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s), behavior: SnackBarBehavior.floating));

  Future<void> _run(String label, Future<void> Function() f) async {
    setState(() => _busy = label);
    try {
      await f();
    } on BackupPartly catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('$label沒有成功：$e');
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.blue,
        child: SafeArea(
          child: ListenableBuilder(
            listenable: store,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
              children: [
                Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                  const Text('設定與收藏', style: Wood.pageTitle),
                ]),
                const SizedBox(height: 10),
                NoteCard(
                  key: const Key('settings-handbook'),
                  tint: Lumi.lavender,
                  sound: null,
                  onTap: () => BookButton.open(context),
                  child: const Row(children: [
                    Icon(Icons.menu_book_rounded, color: Lumi.inkSoft),
                    SizedBox(width: 12),
                    Expanded(child: Text('學院手冊：玩法、夥伴、工坊與建築', style: TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink))),
                    Icon(Icons.chevron_right_rounded, color: Lumi.inkSoft),
                  ]),
                ),
                const SectionTitle('我的星光收藏'),
                _collection(),
                const SectionTitle('個人設定'),
                _card([
                  TextField(
                    controller: _nick,
                    maxLength: 12,
                    decoration: const InputDecoration(labelText: '角色要怎麼稱呼你？', counterText: ''),
                    onSubmitted: (v) => store.prefs.setNickname(v).then((_) => store.touch()),
                    onTapOutside: (_) {
                      FocusScope.of(context).unfocus();
                      store.prefs.setNickname(_nick.text).then((_) => store.touch());
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text('預設陪伴角色', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final c in creatures)
                      SoftChoice(
                        label: c.zh,
                        leading: CompanionFace(creature: c.id, size: 24),
                        selected: store.prefs.defaultCompanion == c.id,
                        onTap: () => store.prefs.setDefaultCompanion(c.id).then((_) => store.touch()),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  const Text('新委託的預設通知', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in notifyStyles.entries)
                      SoftChoice(
                        label: e.value,
                        selected: store.prefs.defaultNotifyStyle == e.key,
                        onTap: () => store.prefs.setDefaultNotifyStyle(e.key).then((_) => store.touch()),
                      ),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in notifySounds.entries)
                      SoftChoice(
                        label: e.value,
                        selected: store.prefs.defaultSound == e.key,
                        onTap: () => store.prefs.setDefaultSound(e.key).then((_) => store.touch()),
                      ),
                    for (final m in snoozeChoices)
                      SoftChoice(
                        label: '延後 $m 分',
                        selected: store.prefs.defaultSnooze == m,
                        onTap: () => store.prefs.setDefaultSnooze(m).then((_) => store.touch()),
                      ),
                  ]),
                ]),
                const SectionTitle('通知'),
                if (!Services.notif.canRing)
                  _card([
                    const Text(
                      '網頁版不能在關閉時響鈴。打開 LUMI 就看得到今天的委託；需要準時響的提醒（尤其是藥物），請搭配手機內建的鬧鐘或提醒事項。',
                      key: Key('web-no-ring'),
                      style: TextStyle(fontSize: 13, color: Lumi.inkSoft, height: 1.5),
                    ),
                  ])
                else
                  _card([
                  _permRow(
                    '通知權限',
                    _notifOn == true ? '已開啟' : '尚未開啟，委託到時間時將無法跳出通知',
                    _notifOn == true,
                    () => _run('開啟通知', () async {
                      await Services.notif.requestNotifications();
                      await _refresh();
                    }),
                  ),
                  const Divider(),
                  _permRow(
                    '準時提醒（精確鬧鐘）',
                    _exact ? '已允許，會在設定的那一分鐘提醒' : '未允許，Android 可能會晚幾分鐘才提醒',
                    _exact,
                    () => _run('開啟精確鬧鐘', () async {
                      await Services.notif.requestExact();
                      await store.syncNotifications();
                      await _refresh();
                    }),
                  ),
                  const Divider(),
                  Row(children: [
                    Expanded(
                      child: Text('目前排定 ${store.scheduledCount} 個系統提醒・時區 ${Services.timeZone}',
                          style: const TextStyle(color: Lumi.inkSoft, fontSize: 13)),
                    ),
                    TextButton(
                      onPressed: () => _run('重新同步', () async {
                        final n = await store.syncNotifications();
                        _toast('已重新排定 $n 個提醒');
                      }),
                      child: const Text('重新同步'),
                    ),
                  ]),
                  const Text(
                    '有結束日期、每隔幾天、每月 29～31 日的提醒，一次只能排好前面一段（最多 45 天）；'
                    '偶爾打開 LUMI 就會自動補上。\n'
                    '重新開機或更新 App 後，提醒會自動恢復。若在系統設定裡「強制停止」LUMI，'
                    'Android 會暫停所有提醒，直到你再次打開 App。部分手機的省電模式也可能延遲通知，'
                    '可以在系統設定中把 LUMI 設為「不限制」。',
                    style: TextStyle(fontSize: 12, color: Lumi.inkSoft, height: 1.5),
                  ),
                ]),
                if (!kWebApp) ..._widgetSection(),
                ..._soundSection(),
                ..._islandSection(),
                ..._festivalSection(),
                ..._comfortSection(),
                ..._qualitySection(),
                const SectionTitle('資料與備份'),
                _card([
                  Text(
                    snapshotsPossible
                        ? '所有提醒、紀錄與收藏都存在手機裡（SQLite），更新 App 不會清除。'
                            'App 每天會自動留一份備份；你也可以匯出成檔案，換手機時再匯入。'
                            '另外已啟用 Android 雲端備份，用同一個 Google 帳號設定新手機時也會一起還原。'
                        : '網頁版的資料存在這個瀏覽器裡，清除網站資料或移除主畫面圖示就會不見。'
                            '請每週匯出一次備份存到「檔案」；換手機或改裝 App 時可以匯入。',
                    style: const TextStyle(fontSize: 13, color: Lumi.inkSoft, height: 1.5),
                  ),
                  if (kWebApp) ...[
                    const SizedBox(height: 8),
                    const Text(
                      '網頁版沒有桌面小工具。想一點就打開 LUMI，可以在 Safari 按「分享」再選「加入主畫面」。',
                      key: Key('web-widget-note'),
                      style: TextStyle(fontSize: 13, color: Lumi.inkSoft, height: 1.5),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.upload_file_rounded),
                        label: const Text('匯出備份'),
                        onPressed: _busy.isNotEmpty
                            ? null
                            : _export,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('匯入備份'),
                        onPressed: _busy.isNotEmpty ? null : _import,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('backup-copy'),
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('備份碼'),
                        onPressed: _busy.isNotEmpty ? null : _copyCode,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('backup-paste'),
                        icon: const Icon(Icons.content_paste_rounded),
                        label: const Text('貼上碼'),
                        onPressed: _busy.isNotEmpty ? null : _pasteCode,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  const Text('換裝置（Android 和 iPhone 網頁版都可以）：舊裝置按「備份碼」複製，到新裝置按「貼上碼」。',
                      style: TextStyle(fontSize: 12, color: Lumi.inkSoft, height: 1.5)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    if (_undo != null)
                      TextButton.icon(
                        key: const Key('backup-undo'),
                        icon: const Icon(Icons.undo_rounded, size: 18),
                        label: const Text('復原上一次匯入'),
                        onPressed: _busy.isNotEmpty ? null : () => _offer(_undo!),
                      ),
                    if (snapshotsPossible)
                      TextButton.icon(
                        key: const Key('backup-restore-auto'),
                        icon: const Icon(Icons.history_rounded, size: 18),
                        label: const Text('從自動備份還原'),
                        onPressed: _busy.isNotEmpty ? null : _fromSnapshot,
                      ),
                  ]),
                  if (snapshotsPossible)
                    Text('自動備份 ${listSnapshots(Services.backupDir).length} 份・最近一次 ${store.prefs.lastAutoBackup ?? '尚未'}',
                      style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
                  if (_busy.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('$_busy中…', style: const TextStyle(color: Lumi.deepLavender)),
                  ],
                ]),
                const SectionTitle('關於'),
                _card([
                  if (kDevSandboxEnabled)
                    GestureDetector(
                      key: const Key('version-line'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _versionTaps++),
                      child: Text('LUMI 雲上的魔法學院  v$kAppVersion（$kBuildNumber）'),
                    )
                  else
                    Text('LUMI 雲上的魔法學院  v$kAppVersion（$kBuildNumber）'),
                  Text('資料庫版本 v$_schema（此版本支援 v$kDbVersion）',
                      style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
                  Text('提醒 ${store.reminders.length} 封・分類 ${store.categories.length} 個',
                      style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
                  const Text('藥物提醒$kMedNotice。', style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
                  ValueListenableBuilder(
                    valueListenable: Perf.on,
                    builder: (_, on, _) => _switch('流暢度量測', '畫面左下角顯示 FPS 與掉幀，回報卡頓時用。點一下重算，長按複製。', on,
                        (v) async => Perf.on.value = v,
                        key: const Key('perf-switch')),
                  ),
                  _legalRow('隱私權政策', Icons.shield_outlined, const LegalScreen.privacy(), const Key('open-privacy')),
                  _legalRow('音訊與開源署名', Icons.music_note_rounded, const LegalScreen.credits(), const Key('open-credits')),
                ]),
                // stays open while a switch is on, so it can always be turned off
                if (kDevSandboxEnabled && (_versionTaps >= 7 || DevSandbox.cloudsOpen || DevSandbox.freeBuild)) ...[
                  const SectionTitle('開發者測試面板'),
                  _card([
                    _switch('雲海全開預覽', '只是看得到全部區域，沒解鎖的地方仍不能蓋。關掉就回到真實進度。', DevSandbox.unlockAllClouds.value,
                        (v) async => DevSandbox.unlockAllClouds.value = v,
                        key: const Key('dev-clouds')),
                    _switch('建築無限擺放', '不扣星光、不限數量。擺下的建築會存在島上。', DevSandbox.unlimitedBuild.value,
                        (v) async => DevSandbox.unlimitedBuild.value = v,
                        key: const Key('dev-build')),
                    const Text('無限擺放儲存到島上前，建議先匯出備份', style: TextStyle(fontSize: 12.5, color: Color(0xFFD9708F))),
                  ]),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _legalRow(String title, IconData icon, Widget page, Key key) => Material(
        type: MaterialType.transparency,
        child: ListTile(
          key: key,
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(icon, color: Lumi.inkSoft),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
          trailing: const Icon(Icons.chevron_right_rounded, color: Lumi.inkSoft),
          onTap: () => Navigator.of(context).push(fadeRoute(page)),
        ),
      );

  // ---- 1.4.0: sound, island, picture quality
  Widget _switch(String title, String sub, bool v, Future<void> Function(bool) set, {Key? key}) => Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
        key: key,
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        value: v,
        onChanged: (x) => set(x).then((_) => store.touch()),
      ));

  Widget _slider(String title, int value, Future<void> Function(int) set, {Key? key, bool enabled = true, Cue? sample}) => Row(children: [
        SizedBox(width: 72, child: Text(title, style: const TextStyle(fontSize: 13.5))),
        Expanded(
          child: Slider(
            key: key,
            value: value.toDouble().clamp(0, 100),
            max: 100,
            divisions: 20,
            label: '$value%',
            onChanged: enabled ? (v) => set(v.round()).then((_) => store.touch()) : null,
            onChangeEnd: sample == null ? null : (_) => cue(sample),
          ),
        ),
        SizedBox(width: 40, child: Text('$value%', textAlign: TextAlign.end, style: const TextStyle(fontSize: 12, color: Lumi.inkSoft))),
      ]);

  Widget _choices(Map<String, String> all, String now, Future<void> Function(String) set) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in all.entries)
          SoftChoice(label: e.value, selected: now == e.key, onTap: () => set(e.key).then((_) => store.touch())),
      ]);

  List<Widget> _widgetSection() => [
        const SectionTitle('桌面小工具'),
        _card([
          _switch('顯示提醒標題', '打開後，看得到手機桌面的人也看得到下一件提醒的標題（包含藥名）。關著時只顯示件數。', store.prefs.widgetTitles,
              store.prefs.setWidgetTitles,
              key: const Key('widget-titles')),
        ]),
      ];

  List<Widget> _soundSection() {
    final p = store.prefs;
    final audio = Services.audio;
    Future<void> set(AudioTrack t, int v) => audio?.setVolume(t, v) ?? p.setAudioVolume(t.name, v);
    return [
      const SectionTitle('聲音'),
      _card([
        _switch('全部靜音', '只影響 App 裡的聲音，提醒通知照常響', p.audioMuted, (v) => audio?.setMuted(v) ?? p.setAudioMuted(v), key: const Key('audio-mute')),
        _switch('環境音', '風聲、雨聲與身邊的聲音；關掉後音量會記住', p.ambienceOn, (v) => audio?.setAmbienceOn(v) ?? p.setAmbienceOn(v), key: const Key('ambience-on')),
        for (final t in AudioTrack.values)
          _slider(audioTrackNames[t]!, p.audioVolume(t.name), (v) => set(t, v), key: Key('audio-${t.name}'), enabled: !p.audioMuted, sample: t == AudioTrack.sfx ? Cue.tap : null),
      ]),
    ];
  }

  List<Widget> _islandSection() {
    final p = store.prefs;
    return [
      const SectionTitle('雲海空島'),
      _card([
        _switch('空島小消息', '漂浮信箱飛回來時安靜地通知，晚上 9 點到早上 9 點不打擾。關掉不影響吃藥、喝水等提醒。', p.islandNotices, p.setIslandNotices,
            key: const Key('island-notices')),
        const SizedBox(height: 6),
        const Text('驚喜節奏', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        const SizedBox(height: 6),
        _choices(const {'standard': '標準　30 分・1 時・2 時', 'relaxed': '悠閒　1 時・2 時・4 時'}, p.islandRhythm, p.setIslandRhythm),
        const SizedBox(height: 4),
        const Text('悠閒只是放慢，不會少拿到任何內容。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        const SizedBox(height: 12),
        const Text('空島時間', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        const SizedBox(height: 6),
        _choices(const {'auto': '跟隨現實', 'dawn': '固定晨曦', 'day': '白天', 'dusk': '黃昏', 'night': '星空'}, p.islandTime, p.setIslandTime),
        const SizedBox(height: 12),
        _switch('顯示空島天氣', '晴光、細雨和晨霧；只是風景，不影響任何收穫和提醒', p.weatherShown, p.setWeatherShown, key: const Key('weather-show')),
        const Text('天氣預覽', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        const SizedBox(height: 6),
        _choices({for (final e in weatherChoiceNames.entries) e.key.name: e.value}, p.weatherMode, p.setWeatherMode),
        const SizedBox(height: 4),
        const Text('固定一種天氣方便看看和拍照，下次走進空島時生效。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('replay-tour'),
          icon: const Icon(Icons.replay_rounded, size: 18),
          label: const Text('重播空島引導'),
          onPressed: () => p.setTourStep(0).then((_) {
            store.touch();
            _toast('下次走進雲海空島，會從第一步再陪你逛一次');
          }),
        ),
      ]),
    ];
  }

  Future<void> _setSnowy(bool on) async {
    await store.prefs.setIslandLook(on ? IslandLook.snowyChristmas : IslandLook.none);
    if (!on) return;
    try {
      await store.db.transaction((t) => learnSnowRecipes(t, store.clock().millisecondsSinceEpoch));
    } catch (e) {
      // the next visit to the island learns them (EconomyRepo.arrive)
      debugPrint('snow recipes: $e');
    }
  }

  List<Widget> _festivalSection() => [
        const SectionTitle('季節與節慶'),
        _card([
          const Text('四個小節慶每年輪流回來，沒遇到也沒關係。下面可以先看看佈置：只換外觀，不會改動任何東西。',
              style: TextStyle(fontSize: 13, color: Lumi.inkSoft, height: 1.5)),
          _switch('節慶與季節氣氛', '關掉後不掛佈置、不送節慶訂單；已經學到和拿到的都還在。', store.prefs.festivalOn, store.prefs.setFestivalOn,
              key: const Key('festival-switch')),
          _switch(kSnowyName, '空島披上奶油白的雪、掛起暖燈、飄起雪花。任何時候都能開關；第一次打開會學到雪絨熱可可和雪燈。', store.prefs.islandLook == IslandLook.snowyChristmas,
              _setSnowy, key: const Key('snowy-look')),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in Festival.values)
              SoftChoice(
                key: Key('festival-preview-${f.name}'),
                label: '預覽${f.nameZh}',
                selected: false,
                sound: UiSound.tap,
                onTap: () => Navigator.of(context).push(fadeRoute(FestivalPreviewScreen(festival: f))),
              ),
          ]),
        ]),
      ];

  List<Widget> _comfortSection() {
    final p = store.prefs;
    return [
      const SectionTitle('舒適與無障礙'),
      _card([
        _switch('減少動態', '飄浮的光點、循環動畫和鏡頭滑動會停下來，按了才動的動作照常', p.reducedMotion, p.setReducedMotion, key: const Key('reduced-motion')),
        _switch('夜間護眼', '晚上 7 點到早上 6 點，整個畫面柔和一點、少一些藍光', p.nightSoft, p.setNightSoft, key: const Key('night-soft')),
        _switch('高對比柔和模式', '文字和圖示更深、更清楚，仍然是柔和的色調', p.highContrast, p.setHighContrast, key: const Key('high-contrast')),
        _switch('震動回饋', '擺放建築、收下星光、摸摸朋友、完成提醒時輕輕震一下', p.haptics, p.setHaptics, key: const Key('haptics')),
        if (kWebApp && defaultTargetPlatform == TargetPlatform.iOS)
          const Text('這台裝置的瀏覽器不支援震動。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        const SizedBox(height: 4),
        _switch('色弱友善標記', '提醒狀態一直用形狀加文字區分；打開後標記更大、輪廓更深', p.boldMarks, p.setBoldMarks, key: const Key('bold-marks')),
        const Wrap(spacing: 6, runSpacing: 6, children: [
          StatusChip(OccStatus.pending),
          StatusChip(OccStatus.done),
          StatusChip(OccStatus.snoozed),
          StatusChip(OccStatus.skipped),
          StatusChip(OccStatus.unconfirmed),
          MedMark(),
        ]),
        const SizedBox(height: 14),
        const Text('字體大小', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        const SizedBox(height: 6),
        _textSizes(),
        const SizedBox(height: 4),
        const Text('會再乘上手機的「字型大小」設定。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
      ]),
    ];
  }

  /// Each choice shows a letter at the very size it gives.
  Widget _textSizes() {
    final phone = MediaQueryData.fromView(View.of(context)).textScaler;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final size in Prefs.textSizes)
        Semantics(
          button: true,
          selected: store.prefs.textSize == size,
          label: '字體 $size%',
          excludeSemantics: true,
          child: GestureDetector(
            key: Key('text-size-$size'),
            onTap: () => store.prefs.setTextSize(size).then((_) => store.touch()),
            child: Container(
              constraints: const BoxConstraints(minWidth: 80, minHeight: 72),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: studyPaper(
                  color: store.prefs.textSize == size ? Lumi.lavender : Wood.paper,
                  edge: store.prefs.textSize == size ? Wood.walnutDeep : Wood.line,
                  inner: false),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('字', textScaler: Comfort.scaled(phone, size), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Lumi.ink)),
                Text('$size%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Lumi.inkSoft)),
              ]),
            ),
          ),
        ),
    ]);
  }

  List<Widget> _qualitySection() {
    final p = store.prefs;
    return [
      const SectionTitle('畫質與效能'),
      _card([
        _choices(const {'flagship': '旗艦極致', 'saver': '省電平衡'}, p.qualityMode, p.setQualityMode),
        const SizedBox(height: 4),
        const Text('省電平衡會用較小的圖和較慢的動畫，下次進入空島時生效。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        _switch('遠景降幀', '縮小看整座島時，建築動畫放慢一半', p.farLowFps, p.setFarLowFps),
        _slider('粒子密度', p.particles, p.setParticles, key: const Key('particles')),
      ]),
    ];
  }

  /// The file export: privacy reminder first, password if the user wants one.
  Future<void> _export() async {
    final password = await showDialog<String>(context: context, builder: (_) => const BackupExportDialog());
    if (password == null || !mounted) return;
    await _run('匯出備份', () async {
      var content = await exportJson();
      if (password.isNotEmpty) content = await encryptBackup(content, password);
      final ok = await BackupFiles.save(backupFileName(DateTime.now()), content);
      if (ok) _toast(kWebApp ? '備份檔已存出，可以在「檔案」App 裡找到' : '備份已儲存');
    });
  }

  Future<void> _import() async {
    final text = await BackupFiles.open();
    if (text == null || !mounted) return;
    await _offer(text);
  }

  /// Shows what is inside and what is here now; only 匯入 changes anything.
  Future<void> _offer(String input) async {
    var text = input;
    if (isEncryptedBackup(text)) {
      final plain = await showDialog<String>(context: context, builder: (_) => BackupUnlockDialog(text: input));
      if (plain == null || !mounted) return;
      text = plain;
    }
    final BackupSummary theirs, mine;
    try {
      theirs = BackupSummary.of(readBackup(text));
      mine = BackupSummary.of(readBackup(await exportJson()));
    } on BackupError catch (e) {
      _toast(e.message);
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(context: context, builder: (_) => BackupPreviewDialog(theirs: theirs, mine: mine));
    if (ok != true) return;
    await _run('匯入備份', () async {
      try {
        await importJson(text);
        _toast('匯入完成，提醒已重新排定');
      } finally {
        _nick.text = store.prefs.nickname;
      }
    });
    await _refresh();
  }

  /// The phone's daily copies, newest first.
  Future<void> _fromSnapshot() async {
    final files = [for (final f in listSnapshots(Services.backupDir)) if (!f.path.contains('before-import-')) f];
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('從自動備份還原'),
        children: [
          if (files.isEmpty) const Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: Text('還沒有自動備份。')),
          for (final f in files)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, f.path),
              child: Text(f.uri.pathSegments.last.replaceAll('auto-', '').replaceAll('.json', '')),
            ),
          SimpleDialogOption(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    try {
      await _offer(await File(picked).readAsString());
    } on FileSystemException {
      _toast('這份備份讀不出來');
    }
  }

  Future<void> _copyCode() => _run('產生備份碼', () async {
        final code = encodeCode(await exportJson());
        if (mounted) await showDialog<void>(context: context, builder: (_) => BackupCodeDialog(code: code));
      });

  Future<void> _pasteCode() async {
    final text = await showDialog<String>(context: context, builder: (_) => const BackupPasteDialog());
    if (text != null && mounted) await _offer(text);
  }

  Widget _permRow(String title, String sub, bool ok, VoidCallback onFix) => Row(children: [
        Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: ok ? const Color(0xFF7FB58C) : const Color(0xFFD9A05B)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(sub, style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
          ]),
        ),
        if (!ok) TextButton(onPressed: onFix, child: const Text('開啟')),
      ]);

  Widget _collection() {
    return _card([
      Row(children: [
        const Icon(Icons.auto_awesome_rounded, color: Color(0xFFE0B54A)),
        const SizedBox(width: 6),
        Expanded(child: Text('星光 ${store.stardust}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
        const SizedBox(width: 8),
        Text('徽章 ${store.unlocked.length} / ${achievementList.length}',
            style: const TextStyle(color: Lumi.inkSoft)),
      ]),
      const SizedBox(height: 10),
      SizedBox(
        height: 58 + textRoom(context, 12) + textRoom(context, 11),
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final c in creatures)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(children: [
                CompanionFace(creature: c.id, size: 54, expression: (store.bonds[c.id] ?? 0) > 0 ? 'love' : 'default'),
                Text(c.zh, style: const TextStyle(fontSize: 12)),
                Text('友好 ${store.bonds[c.id] ?? 0}', style: const TextStyle(fontSize: 11, color: Lumi.inkSoft)),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in achievementList)
          Tooltip(
            message: a.desc,
            child: Opacity(
              opacity: store.unlocked.containsKey(a.key) ? 1 : 0.4,
              child: Chip2(a.name, color: store.unlocked.containsKey(a.key) ? Lumi.vanilla : Lumi.lavender),
            ),
          ),
      ]),
      const SizedBox(height: 6),
      const Text('星光只會增加，不會因為忘記而減少。慢慢收集就好。',
          style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
    ]);
  }

  Widget _card(List<Widget> children) => SoftCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );
}

/// The web version is open twice: nothing is read or written here.
class AnotherTabScreen extends StatelessWidget {
  final VoidCallback onRetry;
  const AnotherTabScreen({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SkyBackdrop(
          tint: Lumi.lavender,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const CompanionFace(creature: 'doris', expression: 'shy', size: 120),
                  const SizedBox(height: 16),
                  const Text('LUMI 已在另一個分頁開著', key: Key('another-tab'), textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  const Text('兩個分頁同時寫資料會弄壞它。請回到原本那個分頁，或把它關掉後再按下面的按鈕。',
                      textAlign: TextAlign.center, style: TextStyle(color: Lumi.inkSoft, height: 1.5)),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: onRetry, child: const Text('再試一次')),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Shown when the database could not be upgraded. Nothing was deleted: the
/// old data is intact (and was copied aside before the attempt).
class SafeModeScreen extends StatelessWidget {
  final Boot boot;
  final VoidCallback onRetry;
  const SafeModeScreen({super.key, required this.boot, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.lavender,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const CompanionFace(creature: 'doris', expression: 'shy', size: 120),
              const SizedBox(height: 16),
              const Text('資料升級暫停了', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Text(
                '更新後整理資料時遇到問題，為了保護你的資料，LUMI 沒有做任何刪除或覆寫。'
                '你的提醒和紀錄都還在。\n\n${boot.db.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Lumi.inkSoft, height: 1.5),
              ),
              if (boot.db.backupPath != null) ...[
                const SizedBox(height: 8),
                const Text('升級前的資料庫已另外保存一份。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
              ],
              const SizedBox(height: 20),
              FilledButton(onPressed: onRetry, child: const Text('再試一次')),
              if (boot.db.readOnly != null)
                TextButton(
                  onPressed: () async {
                    final ro = boot.db.readOnly!;
                    final json = encodeBackup(await exportData(ro, boot.prefs));
                    await BackupFiles.save(backupFileName(DateTime.now()), json);
                  },
                  child: const Text('先匯出一份備份'),
                ),
              if (boot.db.readOnly != null)
                const Text('備份裡有提醒和藥物資訊，請收好，不要公開分享。',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
              if (defaultTargetPlatform == TargetPlatform.android)
                const Text('若問題持續，請保留 App 不要解除安裝，並更新到最新版。',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
            ]),
          ),
        ),
      ),
    );
  }
}
