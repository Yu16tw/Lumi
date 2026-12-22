import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/economy/live.dart';
import '../core/economy/repo.dart';
import '../core/economy/rules.dart';
import '../core/island.dart' show IslandError;
import '../data.dart';
import '../widgets/fx.dart';
import '../widgets/notice_ui.dart';
import '../widgets/minigame_frame.dart' show PetalAmount;
import '../widgets/res_ui.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'island_panels.dart' show ResourceBar;

const recipeIcons = <String, (IconData, Color)>{
  'cloud_candy': (Icons.icecream_rounded, Color(0xFFF2A7C3)),
  'dew_bouquet': (Icons.local_florist_rounded, Color(0xFF8CCF9F)),
  'moon_tea': (Icons.emoji_food_beverage_rounded, Color(0xFFE8B95C)),
  'wish_cake': (Icons.cake_rounded, Color(0xFFF0A08C)),
  'mist_perfume': (Icons.spa_rounded, Color(0xFF9FC4EA)),
  'aurora_jelly': (Icons.bubble_chart_rounded, Color(0xFF84D3C4)),
  'starmap_cookie': (Icons.cookie_rounded, Color(0xFFD9A56C)),
  'dream_pillow': (Icons.bedtime_rounded, Color(0xFFB59AE6)),
  'rainbow_nectar': (Icons.local_drink_rounded, Color(0xFFF2A25C)),
  'glass_lantern': (Icons.light_rounded, Color(0xFFF2C14E)),
};

class RecipeIcon extends StatelessWidget {
  final String recipe;
  final double size;
  final bool faded;
  const RecipeIcon(this.recipe, {super.key, this.size = 44, this.faded = false});
  @override
  Widget build(BuildContext context) {
    final (icon, col) = recipeIcons[recipe] ?? (Icons.auto_awesome_rounded, Lumi.lavender);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Color.lerp(col, Colors.white, faded ? 0.88 : 0.72),
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Icon(icon, size: size * 0.56, color: faded ? const Color(0xFFBDB2CC) : Color.lerp(col, Lumi.ink, 0.12)),
    );
  }
}

/// 魔法工坊 and 學院訂單板. Nothing here can be lost: finished pieces wait, and
/// an order that is not delivered simply makes room for the next one.
class WorkshopScreen extends StatefulWidget {
  final IslandLife life;
  final int tab;
  const WorkshopScreen({super.key, required this.life, this.tab = 0});

  @override
  State<WorkshopScreen> createState() => _WorkshopScreenState();
}

class _WorkshopScreenState extends State<WorkshopScreen> {
  late int _tab = widget.tab;
  Timer? _tick;
  IslandLife get life => widget.life;

  @override
  void initState() {
    super.initState();
    life.addListener(_changed);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _second());
    unawaited(life.arrive());
  }

  void _second() {
    if (!mounted) return;
    if (life.snap.boardDue > 0 && life.now >= life.snap.boardDue) unawaited(life.arrive());
    if (life.snap.jobs.isNotEmpty || _tab == 1) setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    life.removeListener(_changed);
    super.dispose();
  }

  void _say(String text, {bool warn = false}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: warn ? const Color(0xFFF59AB5) : Lumi.deepLavender,
      content: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
      duration: const Duration(seconds: 2),
    ));

  Future<T?> _trade<T>(Future<T> Function(EconomyRepo r) f, Cue ok) async {
    try {
      final v = await life.act(f);
      cue(ok);
      if (mounted) await showLevelUp(context, life);
      return v;
    } on NotEnough catch (e) {
      cue(Cue.invalid);
      if (mounted) _say('$e，慢慢收集就好', warn: true);
    } on IslandError catch (e) {
      cue(Cue.invalid);
      if (mounted) _say(e.message, warn: true);
    }
    return null;
  }

  Future<void> _craft(Recipe r) async {
    await _trade((x) => x.craft(r.id).then((_) => true), Cue.craft);
  }

  Future<void> _finish() async {
    final got = await _trade((x) => x.finishJobs(), Cue.craftDone);
    if (got == null || got.isEmpty || !mounted) return;
    _say('做好了：${[for (final e in got.entries) '${recipeById[e.key]!.nameZh} ×${e.value}'].join('、')}');
  }

  Future<void> _deliver(Order o) async {
    final stars = await _trade((x) => x.deliver(o.id), Cue.deliver);
    if (stars == null || !mounted) return;
    voiceCue(o.customer, 'happy');
    _say('${friendSpecs[o.customer]!.nameZh}收到了，好開心！星光 +$stars');
  }

  Future<void> _assign(String friend, bool working) async {
    final ok = await _trade((x) => x.setWorking(friend, working).then((_) => true), Cue.station);
    if (ok == true) voiceCue(friend, 'happy');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackdrop(
        tint: _tab == 0 ? Lumi.peach : Lumi.blue,
        child: Stack(children: [
          const AmbientMotes(count: 14, color: Colors.white),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 6),
                child: Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_tab == 0 ? '魔法工坊' : '學院訂單板',
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Lumi.ink)),
                      Text('學院 Lv.${life.level}・${_tab == 0 ? '把採收的材料變成小禮物' : '想交哪張就交哪張，沒交也沒關係'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ]),
              ),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: ResourceBar(life.snap.stock)),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: PillTabs(
                    labels: const ['合成工坊', '學院訂單板'],
                    index: _tab,
                    onChanged: (i) {
                      cue(Cue.toggle);
                      setState(() => _tab = i);
                    }),
              ),
              Expanded(child: _tab == 0 ? _workshop() : _board()),
            ]),
          ),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------ workshop
  Widget _workshop() {
    final jobs = life.snap.jobs;
    return ListView(key: const Key('workshop-list'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 28), children: [
      SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text('生產欄位 ${jobs.length}/${life.slots}',
                  key: const Key('slots'), style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
            ),
            FilledButton(
              key: const Key('finish-jobs'),
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF6CC3A0),
                  disabledBackgroundColor: const Color(0xFFDDE7E2),
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: life.finishedJobs > 0 ? _finish : null,
              child: Text(life.finishedJobs > 0 ? '收成品 ×${life.finishedJobs}' : '收成品',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < math.max(life.slots, jobs.length); i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                  child: i < jobs.length ? _slot(jobs[i]) : _emptySlot(),
                ),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      StationTile(life: life, post: Post.workshop, onChanged: _assign),
      const SizedBox(height: 14),
      const SectionTitle('配方'),
      const SizedBox(height: 6),
      for (final r in recipes) _recipe(r),
      if ((life.snap.goods[kPetal] ?? 0) > 0) _petals(life.snap.goods[kPetal]!),
    ]);
  }

  Widget _emptySlot() => Container(
        height: 84,
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE3DAEE), width: 1.5)),
        child: const Center(child: Text('空著', style: TextStyle(color: Lumi.inkSoft, fontSize: 12))),
      );

  Widget _slot(Job j) {
    final done = j.ready(life.now);
    final t = done ? 1.0 : (life.now - j.startedAt) / math.max(1, j.readyAt - j.startedAt);
    return Container(
      height: 84,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
          color: done ? const Color(0xFFE9F7F0) : Lumi.cream,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: done ? const Color(0xFF9ED9BF) : Colors.white, width: 1.5)),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        RecipeIcon(j.recipe, size: 34),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(done ? '做好了' : '再 ${waitText(j.readyAt - life.now)}',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: done ? const Color(0xFF3F9A78) : Lumi.inkSoft)),
        ),
        SoftBar(t, height: 5, color: done ? const Color(0xFF6CC3A0) : const Color(0xFFE8A070)),
      ]),
    );
  }

  /// Moon petals from the greenhouse game.
  Widget _petals(int have) => Container(
        key: const Key('petal-trade'),
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(color: const Color(0xFFE9EFFD), borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PetalAmount(have, need: kPetalTrade),
              const SizedBox(height: 4),
              const BundleRow(petalTrade, size: 12),
            ]),
          ),
          FilledButton(
            key: const Key('trade-petals'),
            style: FilledButton.styleFrom(
                backgroundColor: have >= kPetalTrade ? const Color(0xFF8FA8E8) : const Color(0xFFCDD5E8),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 40)),
            onPressed: () async {
              final got = await _trade((x) => x.tradePetals(), Cue.craftDone);
              if (got != null && mounted) _say('花瓣換成了碎片，亮晶晶的');
            },
            child: const Text('交換', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      );

  Widget _recipe(Recipe r) {
    final open = r.level <= life.level;
    final n = open ? life.craftable(r) : 0;
    final have = life.snap.goods[r.id] ?? 0;
    return Container(
      key: Key('recipe-${r.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: open ? 0.88 : 0.55), borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        RecipeIcon(r.id, faded: !open),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(r.nameZh,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: open ? Lumi.ink : Lumi.inkSoft)),
              ),
              const SizedBox(width: 6),
              if (open)
                Text('庫存 $have',
                    key: Key('goods-${r.id}'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Lumi.inkSoft)),
            ]),
            const SizedBox(height: 3),
            if (open) ...[
              Wrap(spacing: 9, runSpacing: 2, children: [
                for (final e in r.cost.amounts.entries) ResAmount(e.key, life.snap.stock[e.key], need: e.value, size: 12),
              ]),
              const SizedBox(height: 2),
              Text('${waitText(r.craftMs(crew: life.crew, hour: life.hour))}・可合成 $n 份',
                  key: Key('craftable-${r.id}'),
                  style: TextStyle(
                      fontSize: 11.5, fontWeight: FontWeight.w700, color: n > 0 ? const Color(0xFF3F9A78) : Lumi.inkSoft)),
            ] else
              Text('學院 Lv.${r.level} 會學到這個配方', style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
          ]),
        ),
        const SizedBox(width: 8),
        if (open)
          FilledButton(
            key: Key('craft-${r.id}'),
            style: FilledButton.styleFrom(
                backgroundColor: n > 0 && life.snap.jobs.length < life.slots ? const Color(0xFFE8A070) : const Color(0xFFDCCFC6),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 40)),
            onPressed: () => _craft(r),
            child: const Text('合成', style: TextStyle(fontWeight: FontWeight.w800)),
          )
        else
          const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.lock_rounded, color: Color(0xFFBDB2CC))),
      ]),
    );
  }

  // ------------------------------------------------------------ order board
  Widget _board() {
    final orders = life.snap.orders;
    return ListView(key: const Key('order-list'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 28), children: [
      Row(children: [
        const Icon(Icons.schedule_rounded, size: 16, color: Lumi.inkSoft),
        const SizedBox(width: 5),
        Expanded(
          child: Text(life.snap.boardDue > life.now ? '下一批訂單大約 ${waitText(life.snap.boardDue - life.now)}後到，換新不會扣任何東西' : '正在整理新的訂單…',
              style: const TextStyle(fontSize: 12, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
        ),
      ]),
      const SizedBox(height: 8),
      if (orders.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: HintBubble(text: '訂單都完成了！休息一下，等下一批飄過來吧。'),
        ),
      for (final o in orders) _order(o),
      const SizedBox(height: 4),
      StationTile(life: life, post: Post.orders, onChanged: _assign),
    ]);
  }

  Widget _order(Order o) {
    final urgent = o.kind == OrderKind.urgent;
    final can = o.canDeliver(life.snap.goods);
    final stars = (o.starlight * (1 + life.crew.bonus('doris', life.hour))).round();
    return NoteCard(
      key: Key('order-${o.id}'),
      tint: urgent ? const Color(0xFFF2B27C) : friendColors[o.customer] ?? Lumi.lavender,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          FriendFace(o.customer, size: 42),
          const SizedBox(width: 8),
          Expanded(
            child: Text('${friendSpecs[o.customer]!.nameZh}的訂單',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Lumi.ink)),
          ),
          if (urgent)
            Container(
              key: Key('urgent-${o.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFF08A5D), borderRadius: BorderRadius.circular(12)),
              child: const Text('特別急件', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900)),
            ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final e in o.wants.entries) _want(e.key, e.value),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          ResAmount(Res.starlight, stars, size: 15),
          const SizedBox(width: 10),
          Expanded(child: Text('經驗 +${o.xp}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Lumi.inkSoft))),
          FilledButton(
            key: Key('deliver-${o.id}'),
            style: FilledButton.styleFrom(
                backgroundColor: can ? Lumi.deepLavender : const Color(0xFFCFC3E0),
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 18)),
            onPressed: () => _deliver(o),
            child: const Text('交付', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      ]),
    );
  }

  Widget _want(String id, int need) {
    final have = life.snap.goods[id] ?? 0;
    final ok = have >= need;
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 4, 10, 4),
      decoration: BoxDecoration(
          color: ok ? const Color(0xFFE9F7F0) : Colors.white.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(16)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        RecipeIcon(id, size: 28),
        const SizedBox(width: 5),
        Text('${recipeById[id]!.nameZh} $have/$need',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ok ? const Color(0xFF3F9A78) : Lumi.ink)),
      ]),
    );
  }
}
