import 'dart:async';

import 'package:flutter/material.dart';

import '../core/blueprints.dart';
import '../core/cues.dart';
import '../core/demo_layouts.dart';
import '../core/economy/live.dart';
import '../core/island.dart';
import '../data.dart';
import '../widgets/demo_section.dart';
import '../widgets/minimap.dart' show Minimap, paintGroundMap;
import '../widgets/notice_ui.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;

const _categoryColors = <String, Color>{
  'cloud_homes': Color(0xFFF2A7C3),
  'rest': Color(0xFFF6C39A),
  'garden': Color(0xFF8CCF9F),
  'water': Color(0xFF7FC4E8),
  'lighting': Color(0xFFF2C14E),
  'paths': Color(0xFFD9C7A8),
  'academy': Color(0xFF8A6242),
  'observatory': Color(0xFF7388D0),
  'creature_theme': Color(0xFFEE93B4),
  'whimsical': Color(0xFFB79BE6),
};

/// Small bird's-eye drawing of a layout.
class BlueprintPicture extends StatelessWidget {
  final List<BlueprintItem> items;
  final BuildingCatalog catalog;
  final Set<String> unlocked;
  final IslandGround? ground;
  const BlueprintPicture({super.key, required this.items, required this.catalog, required this.unlocked, this.ground});
  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(124, 70), painter: _PlanPainter(items, catalog, unlocked, ground));
}

class _PlanPainter extends CustomPainter {
  final List<BlueprintItem> items;
  final BuildingCatalog catalog;
  final Set<String> unlocked;
  final IslandGround? ground;
  const _PlanPainter(this.items, this.catalog, this.unlocked, this.ground);

  @override
  void paint(Canvas canvas, Size size) {
    Path tile(num x, num y, num w, num h) => Path()
      ..addPolygon([
        for (final (a, b) in [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]) Minimap.toMap(a.toDouble(), b.toDouble(), size),
      ], true);
    for (var zy = 0; zy < kZonesPerSide; zy++) {
      for (var zx = 0; zx < kZonesPerSide; zx++) {
        if (!isLand(zx, zy)) continue;
        canvas.drawPath(tile(zx * kZoneCells, zy * kZoneCells, kZoneCells, kZoneCells),
            Paint()..color = unlocked.contains(zoneId(zx, zy)) ? const Color(0xFFD5EBCD) : const Color(0xFFEDE3CF));
      }
    }
    if (ground != null) paintGroundMap(canvas, ground!, size);
    for (final i in items) {
      final d = catalog[i.defId];
      if (d == null) continue;
      canvas.drawPath(tile(i.x, i.y, d.w, d.h), Paint()..color = _categoryColors[d.category] ?? const Color(0xFFB79BE6));
    }
  }

  @override
  bool shouldRepaint(covariant _PlanPainter old) => old.items != items || old.unlocked != unlocked || old.ground != ground;
}

/// 空島藍圖: three layouts of the whole island. Pops with true when the island
/// has been rearranged.
class BlueprintScreen extends StatefulWidget {
  final IslandLife life;
  final Set<String> unlocked;
  const BlueprintScreen({super.key, required this.life, required this.unlocked});

  @override
  State<BlueprintScreen> createState() => _BlueprintScreenState();
}

class _BlueprintScreenState extends State<BlueprintScreen> {
  late final repo = BlueprintRepo(widget.life.repo);
  late final demos = DemoRepo(repo);
  Map<int, Blueprint>? _plans;
  Map<String, int> _owned = const {};
  Set<String> _frames = const {};
  bool _changed = false, _busy = false;
  BuildingCatalog get catalog => widget.life.repo.catalog;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final p = await repo.all();
    final fresh = await demos.award();
    final frames = await demos.earned(), owned = await demos.ownedIn(repo.db);
    if (!mounted) return;
    setState(() {
      _plans = p;
      _owned = owned;
      _frames = frames;
    });
    if (fresh.isNotEmpty) _say('收到收藏相框：${fresh.map((f) => f.name).join('、')}');
  }

  Future<void> _preview(DemoLayout demo) async {
    final zones = widget.unlocked.toList()..sort();
    final zone = await showDialog<String>(
        context: context, builder: (_) => DemoPreviewDialog(demo: demo, catalog: catalog, zones: zones, plan: (z) => demos.plan(demo, z)));
    if (zone == null) return;
    await _do(() async {
      await demos.build(demo, zone);
      _changed = true;
      cue(Cue.place);
      await widget.life.refresh();
      if (mounted) _say('「${demo.name}」擺好了');
    });
  }

  void _say(String text, {bool warn = false}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: warn ? Wood.rose : Lumi.deepLavender,
      content: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
      duration: const Duration(seconds: 3),
    ));

  Future<void> _do(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
      await _load();
    } on IslandError catch (e) {
      cue(Cue.invalid);
      if (mounted) _say(e.message, warn: true);
    } catch (e) {
      cue(Cue.invalid);
      debugPrint('blueprint: $e');
      if (mounted) _say('這次沒有換成功，島上維持原樣，什麼都沒有少。', warn: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askName(int slot, String now) => showDialog<String>(context: context, builder: (_) => _NameDialog(slot: slot, now: now));

  Future<bool> _sure(String title, String text, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: Lumi.cream,
          scrollable: true,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
          content: Text(text, style: const TextStyle(color: Lumi.inkSoft, height: 1.5)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('再想想')),
            FilledButton(key: const Key('blueprint-yes'), onPressed: () => Navigator.pop(c, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  Future<void> _save(int slot) async {
    final old = _plans?[slot];
    final name = await _askName(slot, old?.name ?? blueprintIdeas[slot - 1]);
    if (name == null) return;
    await _do(() async {
      final n = await repo.save(slot, name);
      cue(Cue.craftDone);
      if (mounted) _say('「${BlueprintRepo.cleanName(name, slot)}」存好了，記下 $n 棟建築的位置');
    });
  }

  Future<void> _apply(Blueprint b) async {
    final ok = await _sure('換成「${b.name}」？', '所有建築會照這張藍圖重新擺放，用不到的先收回收藏。等級和數量都不會變，現在的擺設也會自動留一份，隨時可以換回來。', '換過去');
    if (!ok) return;
    await _do(() async {
      final r = await repo.apply(b.slot);
      _changed = true;
      cue(Cue.place);
      await widget.life.refresh();
      final extra = [
        if (r.stored > 0) '${r.stored} 棟收回收藏',
        if (r.missing > 0) '${r.missing} 棟這次擺不進去',
        if (!r.harvested.isEmpty) '順手收成 ${r.harvested}',
      ];
      if (mounted) _say('換成「${b.name}」了，擺好 ${r.placed} 棟${extra.isEmpty ? '' : '（${extra.join('、')}）'}');
    });
  }

  @override
  Widget build(BuildContext context) {
    final plans = _plans;
    final undo = plans?[kUndoSlot];
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        body: SkyBackdrop(
          tint: Lumi.blue,
          child: SafeArea(
            child: ListView(key: const Key('blueprints'), padding: const EdgeInsets.fromLTRB(14, 8, 14, 28), children: [
              Row(children: [
                RoundBack(onTap: () => Navigator.of(context).pop(_changed)),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('空島藍圖', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Lumi.ink)),
                    Text('存下三種擺設，換季、過節一鍵切換', style: TextStyle(fontSize: 12, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              if (plans == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else ...[
                for (var s = 1; s <= kBlueprintSlots; s++) _card(s, plans[s]),
                if (undo != null) _undo(undo),
                const SizedBox(height: 8),
                const Text('示範小區', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Lumi.ink)),
                const SizedBox(height: 8),
                for (final d in demoLayouts)
                  DemoCard(
                      demo: d,
                      catalog: catalog,
                      owned: _owned,
                      done: _frames.contains('frame_demo_${d.id}'),
                      onPreview: _busy || widget.unlocked.isEmpty ? null : () => _preview(d)),
                const SizedBox(height: 4),
                Text('收藏相框 ${allFrames.where((f) => _frames.contains(f.key)).length}/${allFrames.length}',
                    key: const Key('frame-count'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Lumi.ink)),
                Text('湊齊一個系列的每一種建築，或完成一個示範小區，就能在明信片上用它的相框。',
                    style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final f in allFrames)
                    Chip(
                      backgroundColor: _frames.contains(f.key) ? f.series.color.withValues(alpha: 0.35) : Lumi.cream,
                      avatar: Icon(_frames.contains(f.key) ? Icons.filter_frames_rounded : Icons.lock_outline_rounded, size: 16, color: Lumi.inkSoft),
                      label: Text(f.name, style: const TextStyle(fontSize: 11.5, color: Lumi.ink)),
                    ),
                ]),
                const SizedBox(height: 6),
                const HintBubble(text: '切換只會搬動建築。擁有的數量和等級都不變，已經成熟的產物會先收成。'),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _button(String label, Key key, VoidCallback? onTap, {bool main = false}) => SizedBox(
        height: 38,
        child: main
            ? FilledButton(key: key, style: FilledButton.styleFrom(backgroundColor: Lumi.deepLavender, padding: const EdgeInsets.symmetric(horizontal: 16)), onPressed: _busy ? null : onTap, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)))
            : OutlinedButton(key: key, style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)), onPressed: _busy ? null : onTap, child: Text(label, style: const TextStyle(fontSize: 13))),
      );

  String _date(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.year}/${d.month}/${d.day}';
  }

  Widget _card(int slot, Blueprint? b) => NoteCard(
        key: Key('blueprint-$slot'),
        tint: const [Lumi.pink, Lumi.lavender, Lumi.mint][slot - 1],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            BlueprintPicture(items: b?.items ?? const [], ground: b?.ground, catalog: catalog, unlocked: widget.unlocked),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b?.name ?? '空白的第 $slot 張',
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Lumi.ink)),
                Text(b == null ? '把現在的擺設存進來吧' : '${b.items.length} 棟・${_date(b.savedAt)}', style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 6, children: [
            if (b != null) ...[
              _button('清掉', Key('blueprint-clear-$slot'), () async {
                if (await _sure('清掉「${b.name}」？', '只是把這張圖紙清空，島上的建築不會動。', '清掉')) await _do(() => repo.clear(slot));
              }),
              _button('改名', Key('blueprint-rename-$slot'), () async {
                final n = await _askName(slot, b.name);
                if (n != null) await _do(() => repo.rename(slot, n));
              }),
              _button('更新成現在的', Key('blueprint-save-$slot'), () => _save(slot)),
              _button('換成這張', Key('blueprint-apply-$slot'), () => _apply(b), main: true),
            ] else
              _button('存下現在的擺設', Key('blueprint-save-$slot'), () => _save(slot), main: true),
          ]),
        ]),
      );

  Widget _undo(Blueprint b) => SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        child: Row(children: [
          const Icon(Icons.undo_rounded, color: Lumi.deepLavender),
          const SizedBox(width: 10),
          Expanded(
            child: Text('切換前的擺設（${b.items.length} 棟）', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Lumi.ink)),
          ),
          const SizedBox(width: 8),
          _button('換回來', const Key('blueprint-undo'), () => _apply(b)),
        ]),
      );
}

class _NameDialog extends StatefulWidget {
  final int slot;
  final String now;
  const _NameDialog({required this.slot, required this.now});
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.now);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: Lumi.cream,
        scrollable: true,
        title: const Text('幫這張藍圖取名字', style: TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(key: const Key('blueprint-name'), controller: _c, autofocus: true, maxLength: kBlueprintNameLength),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final i in blueprintIdeas) ActionChip(label: Text(i, style: const TextStyle(fontSize: 12.5)), onPressed: () => setState(() => _c.text = i)),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(key: const Key('blueprint-name-ok'), onPressed: () => Navigator.pop(context, _c.text), child: const Text('存下來')),
        ],
      );
}
