import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/audio_service.dart' show MotifMoment;
import '../core/cues.dart';
import '../core/economy/first_loop.dart';
import '../core/economy/live.dart';
import '../core/economy/repo.dart';
import '../core/economy/rules.dart';
import '../core/festival.dart';
import '../core/island.dart' show IslandError;
import '../core/prefs.dart';
import '../data.dart';
import '../widgets/fx.dart';
import '../widgets/notice_ui.dart';
import '../widgets/minigame_frame.dart' show PetalAmount;
import '../widgets/res_ui.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'island_panels.dart' show ResourceBar;
import '../widgets/study.dart';

/// Picture of a workshop item (rendered with the same light as the buildings).
class RecipeIcon extends StatelessWidget {
  final String recipe;
  final double size;
  final bool faded;
  const RecipeIcon(this.recipe, {super.key, this.size = 52, this.faded = false});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: faded ? const Color(0xFFF1EDF6) : const Color(0xFFFFF7EA),
          borderRadius: BorderRadius.circular(size * 0.30),
          border: Border.all(color: Wood.line, width: 2),
        ),
        child: Opacity(
          opacity: faded ? 0.38 : 1,
          child: Image.asset(recipeById[recipe]!.picture, fit: BoxFit.contain, semanticLabel: recipeById[recipe]!.nameZh, filterQuality: FilterQuality.medium,
              // the festival goods have no picture of their own yet
              errorBuilder: (_, _, _) => Icon(Icons.redeem_rounded, size: size * 0.6, color: Wood.walnut)),
        ),
      );
}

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

  bool get _firstCraft => _guide() != null && life.snap.first.index <= FirstStep.making.index;

  /// What the new player is asked to do next, on the page where it is done.
  String? _guide() {
    if (life.prefs.tourStep >= Prefs.tourDone) return null;
    return switch (life.snap.first) {
      FirstStep.craft || FirstStep.harvest => _tab == 0 ? '按雲朵糖旁邊的「合成」，第一顆只要 10 秒' : '先到「合成工坊」做一顆雲朵糖',
      FirstStep.making => _tab == 0 ? '好了就按上面的「收成品」' : '回「合成工坊」收成品',
      FirstStep.deliver => _tab == 1 ? '按露米婭訂單上的「交付」' : '切到「學院訂單板」，交給露米婭',
      FirstStep.place => '交單完成！回空島把雲屋擺上去吧',
      _ => null,
    };
  }

  Future<void> _deliver(Order o) async {
    final stars = await _trade((x) => x.deliver(o.id), Cue.deliver);
    if (stars == null || !mounted) return;
    if (o.kind == OrderKind.festival) cue(Cue.festival);
    voiceCue(o.customer, 'happy');
    motifCue(o.customer, MotifMoment.commission);
    celebrate(context, title: '交單完成', starlight: stars, amount: (v) => ResAmount(Res.starlight, v, size: 18));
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
              if (_guide() case final g?)
                Padding(
                  key: const Key('loop-hint'),
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: HintBubble(text: g),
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
      ..._bookmark(),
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
                  backgroundColor: const Color(0xFF6F8F6A),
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
      // a new player's first candy: the recipes come right under the slots
      if (!_firstCraft) ...[
        const SizedBox(height: 10),
        StationTile(life: life, post: Post.workshop, onChanged: _assign),
        const SizedBox(height: 14),
        const SectionTitle('直接兌換星光'),
        const SizedBox(height: 6),
        _exchange(),
      ],
      const SizedBox(height: 14),
      const SectionTitle('配方'),
      const SizedBox(height: 6),
      for (final r in recipes) _recipe(r),
      // only what has been learned: nothing is shown as missed
      if (festivalRecipes.any((r) => life.snap.learned.contains(r.id))) ...[
        const SizedBox(height: 8),
        const SectionTitle('節慶配方'),
        const SizedBox(height: 6),
        for (final r in festivalRecipes)
          if (life.snap.learned.contains(r.id)) _recipe(r),
      ],
      if ((life.snap.goods[kPetal] ?? 0) > 0) _petals(life.snap.goods[kPetal]!),
    ]);
  }

  Widget _emptySlot() => Container(
        height: 84,
        decoration: BoxDecoration(
            color: Wood.paper.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFD9C49C), width: 1.5)),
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
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: done ? const Color(0xFF9ED9BF) : Colors.white, width: 1.5)),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        RecipeIcon(j.recipe, size: 34),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(done ? '做好了' : j.readyAt - life.now < 60000 ? '再 ${((j.readyAt - life.now) / 1000).ceil()} 秒' : '再 ${waitText(j.readyAt - life.now)}',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: done ? const Color(0xFF3F9A78) : Lumi.inkSoft)),
        ),
        SoftBar(t, height: 5, color: done ? const Color(0xFF6F8F6A) : const Color(0xFFB27650)),
      ]),
    );
  }

  Future<void> _sell(Map<String, int> pieces) async {
    final stars = await _trade((x) => x.exchange(pieces), Cue.harvest);
    if (stars == null || stars == 0 || !mounted) return;
    cue(Cue.deliver);
    _say('換到星光 +$stars');
  }

  Future<void> _sellAll() async {
    final all = life.bag, spare = life.spare;
    if (spare.isEmpty) return _say('手上的都是訂單正在等的，直接交付可以拿更多喔');
    final kept = all.length != spare.length || all.entries.any((e) => spare[e.key] != e.value);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Lumi.cream,
        scrollable: true,
        title: const Text('一鍵兌換星光', style: TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final e in spare.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                RecipeIcon(e.key, size: 36),
                const SizedBox(width: 8),
                Expanded(child: Text('${recipeById[e.key]!.nameZh} ×${e.value}', style: const TextStyle(fontWeight: FontWeight.w700, color: Lumi.ink))),
                ResAmount(Res.starlight, recipeById[e.key]!.price * e.value, size: 13),
              ]),
            ),
          if (kept) const Text('訂單需要的已經幫你留著了。', style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('先不要')),
          FilledButton(key: const Key('sell-all-yes'), onPressed: () => Navigator.pop(c, true), child: Text('換 ${directValue(spare)} 星光')),
        ],
      ),
    );
    if (ok == true) await _sell(spare);
  }

  /// Finished things and what they bring right away.
  Widget _exchange() {
    final bag = life.bag;
    if (bag.isEmpty) return const HintBubble(text: '做好的東西會放在這裡，可以馬上換星光；交給學院訂單會拿到更多。');
    final n = directValue(life.spare);
    return SoftCard(
      key: const Key('exchange'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final e in bag.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              RecipeIcon(e.key, size: 46),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${recipeById[e.key]!.nameZh} ×${e.value}', key: Key('bag-${e.key}'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Lumi.ink)),
                  Text('每個 ${recipeById[e.key]!.price} 星光', style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
                ]),
              ),
              const SizedBox(width: 6),
              OutlinedButton(
                key: Key('sell-${e.key}'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 12), foregroundColor: const Color(0xFFB07A1E)),
                onPressed: () => _sell({e.key: 1}),
                child: const Text('換 1 個', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ]),
          ),
        FilledButton.icon(
          key: const Key('sell-all'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE0A33E), minimumSize: const Size(0, 46)),
          onPressed: _sellAll,
          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
          label: FittedBox(fit: BoxFit.scaleDown, child: Text(n > 0 ? '一鍵兌換　+$n 星光' : '都是訂單要的，先交付吧', style: const TextStyle(fontWeight: FontWeight.w900))),
        ),
      ]),
    );
  }

  /// Moon petals from the greenhouse game.
  Widget _petals(int have) => Container(
        key: const Key('petal-trade'),
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(color: const Color(0xFFF1E3C6), borderRadius: BorderRadius.circular(6)),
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
      decoration: studyPaper(color: Wood.paper.withValues(alpha: open ? 0.88 : 0.55), edge: Wood.line, lift: 0),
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
              Row(children: [
                ResAmount(Res.starlight, r.price, size: 12),
                const SizedBox(width: 4),
                Flexible(
                  child: Text('直兌・訂單 ${(r.price * kOrderFactorMin).round()} 起',
                      key: Key('price-${r.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFB07A1E))),
                ),
              ]),
              const SizedBox(height: 2),
              Text('${r.id == kFirstRecipe && (life.snap.first == FirstStep.craft || life.snap.first == FirstStep.harvest) ? '第一次只要 10 秒' : waitText(r.craftMs(crew: life.crew, hour: life.hour))}・可合成 $n 份',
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
                backgroundColor: n > 0 && life.snap.jobs.length < life.slots ? const Color(0xFFB27650) : const Color(0xFFDCCFC6),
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

  /// The season's bookmark, while a festival is on.
  List<Widget> _bookmark() {
    final f = life.prefs.festivalOn ? festivalAt(life.repo.clock()) : null;
    if (f == null) return const [];
    final done = life.snap.festivalDone[f] ?? 0;
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftCard(
          key: const Key('festival-bookmark'),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          child: Row(children: [
            const Icon(Icons.bookmark_rounded, color: Wood.walnut),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.nameZh, style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
                Text(
                    done >= kSouvenirOrders ? '紀念品「${f.souvenirZh}」已收藏。${f.returnText}。' : '紀念品「${f.souvenirZh}」$done／$kSouvenirOrders 張訂單。${f.returnText}。',
                    style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
              ]),
            ),
          ]),
        ),
      ),
    ];
  }

  // ------------------------------------------------------------ order board
  Widget _board() {
    final orders = life.snap.orders;
    return ListView(key: const Key('order-list'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 28), children: [
      ..._bookmark(),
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
    final urgent = o.kind == OrderKind.urgent, festive = o.kind == OrderKind.festival;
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
          if (festive)
            Container(
              key: Key('festival-order-${o.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFF4D7E5), borderRadius: BorderRadius.circular(12)),
              child: const Text('節慶訂單', style: TextStyle(color: Lumi.ink, fontSize: 11.5, fontWeight: FontWeight.w900)),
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
          color: ok ? const Color(0xFFE9F7F0) : Wood.paper.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(6)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        RecipeIcon(id, size: 28),
        const SizedBox(width: 5),
        Text('${recipeById[id]!.nameZh} $have/$need',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ok ? const Color(0xFF3F9A78) : Lumi.ink)),
      ]),
    );
  }
}
