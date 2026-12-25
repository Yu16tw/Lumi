import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/flavor.dart';
import '../core/economy/keepers.dart';
import '../core/economy/live.dart';
import '../core/economy/repo.dart';
import '../core/economy/rules.dart';
import '../core/island.dart';
import '../data.dart';
import '../widgets/notice_ui.dart';
import '../widgets/fx.dart';
import '../widgets/keeper_picker.dart';
import '../widgets/res_ui.dart';
import '../widgets/study.dart';

/// Frame 0 of a building at thumbnail size; a soft silhouette if it is missing.
class BuildingThumb extends StatelessWidget {
  final BuildingDef def;
  final double size;
  const BuildingThumb(this.def, this.size, {super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          def.framePath(0),
          cacheWidth: (size * 2).round(),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Center(
            child: Container(
              width: size * 0.6,
              height: size * 0.7,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Lumi.lavender]),
                borderRadius: BorderRadius.vertical(top: Radius.circular(size * 0.3), bottom: const Radius.circular(8)),
              ),
            ),
          ),
        ),
      );
}

/// Second row of the island bar: the four resources, always visible.
class ResourceBar extends StatelessWidget {
  final Bundle stock;
  const ResourceBar(this.stock, {super.key});

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final r in Res.values)
          Expanded(
            child: Container(
              key: Key(r == Res.starlight ? 'starlight' : 'res-${r.name}'),
              margin: EdgeInsets.only(right: r == Res.shard ? 0 : 6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                color: Wood.paper.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Color.lerp(resColors[r], Colors.white, 0.45)!, width: 1.5),
              ),
              child: Tooltip(
                message: resNames[r]!,
                child: FittedBox(fit: BoxFit.scaleDown, child: RollingNumber(stock[r], builder: (v) => ResAmount(r, v))),
              ),
            ),
          ),
      ]);
}

/// Academy level with the way to the next one.
class LevelCard extends StatelessWidget {
  final IslandLife life;
  final int zones;
  final VoidCallback? onTap;
  const LevelCard({super.key, required this.life, required this.zones, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        key: const Key('academy-level'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 7),
          decoration: studyPaper(color: Wood.paper.withValues(alpha: 0.9), inner: false),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('學院 Lv.${life.level}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Lumi.ink)),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                flex: 2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$zones/${kLand.length} 區', style: const TextStyle(fontSize: 11, color: Lumi.inkSoft, fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
            const SizedBox(height: 4),
            SoftBar(life.levelProgress, height: 6),
          ]),
        ),
      );
}

/// Round shortcut on the right edge of the island, with an optional counter.
class IslandButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final int badge;
  final bool locked;
  final Color color;
  final VoidCallback onTap;
  const IslandButton(
      {super.key, required this.icon, required this.label, required this.onTap, this.badge = 0, this.locked = false, this.color = Lumi.deepLavender});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 58,
              height: 58,
              decoration: studyPaper(
                  color: Wood.paper.withValues(alpha: locked ? 0.7 : 0.94), edge: locked ? Wood.line : Color.lerp(color, Wood.walnut, 0.4)!, cut: 10),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(locked ? Icons.lock_rounded : icon, size: 22, color: locked ? const Color(0xFFA8937A) : color),
                Text(label,
                    maxLines: 1, style: const TextStyle(fontSize: 10.5, height: 1.2, fontWeight: FontWeight.w800, color: Lumi.inkSoft)),
              ]),
            ),
            if (badge > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                      color: const Color(0xFFC0746A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Wood.line, width: 1.5)),
                  child: Text(badge > 99 ? '99+' : '$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                ),
              ),
          ]),
        ),
      );
}

/// Drawer of one placed building. At first sight only who is on duty, what it
/// makes, their mood and one big button; everything else is under 「看更多」.
class BuildingDrawer extends StatefulWidget {
  final IslandLife life;
  final Placement placement;
  final BuildingDef def;
  final VoidCallback onClose, onMove, onStore, onHarvest, onUpgrade;
  final Future<void> Function(String friend, bool working) onAssign;

  /// One-minute game that belongs to this kind of building, if any.
  final VoidCallback? onPlay;

  /// Build mode: moving and storing are offered without unfolding.
  final bool building;
  const BuildingDrawer({
    super.key,
    required this.life,
    required this.placement,
    required this.def,
    required this.onClose,
    required this.onMove,
    required this.onStore,
    required this.onHarvest,
    required this.onUpgrade,
    required this.onAssign,
    this.onPlay,
    this.building = false,
  });

  @override
  State<BuildingDrawer> createState() => _BuildingDrawerState();
}

class _BuildingDrawerState extends State<BuildingDrawer> {
  Map<String, Keeper>? _keepers;
  bool _more = false, _hello = false, _postcard = false;

  IslandLife get life => widget.life;
  Placement get placement => widget.placement;
  BuildingDef get def => widget.def;

  static String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
  static const _head = TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Lumi.ink);
  static const _soft = TextStyle(fontSize: 12, color: Lumi.inkSoft, height: 1.35);

  @override
  void initState() {
    super.initState();
    life.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(BuildingDrawer old) {
    super.didUpdateWidget(old);
    if (old.life != life) {
      old.life.removeListener(_load);
      life.addListener(_load);
    }
    if (old.placement.id != placement.id) {
      _more = _hello = _postcard = false;
      _load();
    }
  }

  @override
  void dispose() {
    life.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final k = await loadKeepers(life.repo.db);
    if (mounted) setState(() => _keepers = k);
  }

  Keeper? get _keeper => _keepers?.values.where((k) => k.placementId == placement.id).firstOrNull;

  Future<void> _choose() async {
    final keepers = await loadKeepers(life.repo.db);
    if (!mounted) return;
    final id = placement.id, here = keepers.values.where((k) => k.placementId == id).firstOrNull;
    final picked = await showKeeperPicker(context,
        def: def, placementId: id, keepers: keepers, buildingName: (d) => life.repo.catalog[d]?.nameZh ?? '別的地方');
    if (picked == null) return;
    var postcard = false;
    try {
      if (picked != kKeeperRest) {
        postcard = await life.act((r) => assignKeeper(r, picked, id));
        voiceCue(picked, 'happy');
      } else if (here != null) {
        await life.act((r) => restKeeper(r, here.friend));
      }
    } on IslandError catch (e) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (!mounted) return;
    setState(() {
      _hello = false;
      _postcard = postcard;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = life.building(placement.id) ??
        Producer(placementId: placement.id, def: def, x: placement.x, y: placement.y, level: placement.level, since: life.now);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        BuildingThumb(def, 52),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(def.nameZh,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Lumi.ink)),
            Row(children: [
              Text('Lv.${p.level}',
                  key: const Key('building-level'),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Lumi.deepLavender)),
              const SizedBox(width: 6),
              for (var i = 0; i < kMaxLevel; i++)
                Icon(Icons.star_rounded, size: 15, color: i < p.level ? const Color(0xFFF2C14E) : const Color(0xFFD9C49C)),
              const SizedBox(width: 6),
              Flexible(child: Text(def.categoryZh, maxLines: 1, overflow: TextOverflow.ellipsis, style: _soft)),
            ]),
          ]),
        ),
        IconButton(tooltip: '關閉', onPressed: widget.onClose, icon: const Icon(Icons.close_rounded, color: Lumi.inkSoft)),
      ]),
      const SizedBox(height: 8),
      Flexible(
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _duty(),
            const SizedBox(height: 8),
            _yield(p),
            const SizedBox(height: 8),
            _main(p),
            if (widget.building) ...[const SizedBox(height: 8), _place()],
            _toggle(p),
            if (_more) ..._details(p),
          ]),
        ),
      ),
    ]);
  }

  /// Who is on duty and how they feel.
  Widget _duty() {
    final k = _keeper;
    final name = k == null ? null : friendSpecs[k.friend]?.nameZh;
    final String line;
    if (k == null || name == null) {
      line = '現在沒有夥伴顧店';
    } else if (_hello) {
      line = '$name朝你揮揮手，笑了一下。';
    } else {
      line = '$name在顧店・${keeperMood(k.friend, def, life.hour).nameZh}';
    }
    return Row(children: [
      if (name != null) FriendFace(k!.friend, size: 40) else const Icon(Icons.cloud_rounded, size: 40, color: Lumi.lavender),
      const SizedBox(width: 8),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(line, key: const Key('keeper-line'), style: _head),
          if (_postcard) const Text('寄來了一張明信片，收在信箱裡。', key: Key('keeper-postcard'), style: _soft),
        ]),
      ),
    ]);
  }

  /// The one big button: the first of these that applies.
  Widget _main(Producer p) {
    final got = p.produces ? life.harvestFor(p).bundle : Bundle.empty;
    final k = _keeper;
    if (!got.isEmpty) {
      final what = [
        for (final e in got.amounts.entries)
          if (e.value > 0) '${e.value} ${resNames[e.key]}'
      ].join('、');
      return _big('收下 $what', const Key('harvest-one'), widget.onHarvest, color: const Color(0xFF52754D));
    }
    if (k == null) return _big('請一位夥伴來顧店', const Key('keeper-invite'), _choose);
    if (widget.onPlay != null) return _big('去玩一下', const Key('building-play'), widget.onPlay!);
    return _big('跟${friendSpecs[k.friend]?.nameZh ?? '夥伴'}打招呼', const Key('keeper-hello'), () {
      voiceCue(k.friend, 'happy');
      setState(() => _hello = true);
    });
  }

  Widget _big(String label, Key key, VoidCallback onTap, {Color color = Lumi.deepLavender}) => FilledButton(
        key: key,
        style: FilledButton.styleFrom(backgroundColor: color, minimumSize: const Size.fromHeight(48)),
        onPressed: onTap,
        child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
      );

  Widget _toggle(Producer p) {
    final cost = upgradeCost(def, p.level, crew: life.crew, hour: life.hour);
    final canUpgrade = cost != null && life.snap.stock[Res.shard] >= cost;
    return TextButton(
      key: const Key('drawer-more'),
      style: TextButton.styleFrom(foregroundColor: Lumi.inkSoft, minimumSize: const Size.fromHeight(44)),
      onPressed: () => setState(() => _more = !_more),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(_more ? '收起' : '看更多', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20),
        if (canUpgrade) const Icon(Icons.star_rounded, key: Key('more-star'), size: 16, color: Color(0xFFF2C14E)),
      ]),
    );
  }

  List<Widget> _details(Producer p) {
    final k = _keeper;
    final post = postOfCategory[def.category];
    final skilled = post == null ? null : friendOfPost[post];
    // sent to work from an earlier version, without a building of its own
    final legacy = k == null && skilled != null && life.crew.has(skilled.id) && !(_keepers?.containsKey(skilled.id) ?? true);
    // the game stays reachable when something else holds the big button
    final gameHere = widget.onPlay != null && (k == null || (p.produces && !life.harvestFor(p).bundle.isEmpty));
    return [
      if (buildingFlavor[def.id] case final line?) ...[Text(line, key: const Key('building-flavor'), style: _soft), const SizedBox(height: 8)],
      if (gameHere) ...[_game(), const SizedBox(height: 8)],
      _upgrade(p),
      const SizedBox(height: 8),
      _aura(p),
      if (legacy) ...[const SizedBox(height: 8), StationTile(life: life, post: post!, onChanged: widget.onAssign)],
      if (k != null) ...[
        const SizedBox(height: 8),
        _flat('換一位顧店', Icons.swap_horiz_rounded, _choose, const Key('keeper-change')),
      ],
      if (!widget.building) ...[const SizedBox(height: 8), _place()],
    ];
  }

  Widget _place() => Row(children: [
        Expanded(child: _flat('移動', Icons.open_with_rounded, widget.onMove, const Key('move-placement'))),
        const SizedBox(width: 8),
        Expanded(child: _flat('收回收藏', Icons.inventory_2_rounded, widget.onStore, const Key('store-placement'))),
      ]);

  Widget _box({required Widget child, Color color = Lumi.cream, Key? key}) => Container(
        key: key,
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
        child: child,
      );

  Widget _flat(String label, IconData icon, VoidCallback onTap, Key key) => OutlinedButton.icon(
        key: key,
        style: OutlinedButton.styleFrom(
          foregroundColor: Lumi.ink,
          side: const BorderSide(color: Lumi.lavender, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 40),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 18, color: Lumi.deepLavender),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
      );

  Widget _yield(Producer p) {
    if (!p.produces) {
      return _box(
        child: Text(
          p.role == Role.aura ? '造景不會自己產出，它讓附近的建築產得更多。' : '每一座都會讓驚喜小禮多一點點機會出現。',
          style: _soft,
        ),
      );
    }
    final r = life.rateFor(p), h = life.harvestFor(p), t = life.progressOf(p);
    final ready = !h.bundle.isEmpty;
    return _box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('產量', style: _head),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('每 ${waitText(r.cycleMs)}', style: _soft),
              _gain(r.res!, r.perCycle),
              if (r.starlightPerCycle > 0) _gain(Res.starlight, r.starlightPerCycle),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: SoftBar(ready ? 1 : t, color: ready ? const Color(0xFF6F8F6A) : Lumi.deepLavender)),
          const SizedBox(width: 10),
          Text(ready ? '備好了' : '再 ${waitText(((1 - t) * r.cycleMs).round())}', style: _soft),
        ]),
      ]),
    );
  }

  Widget _game() {
    final star = def.category == 'observatory';
    return _box(
      color: star ? const Color(0xFFF1E3C6) : const Color(0xFFE6F4EA),
      child: Row(children: [
        Icon(star ? Icons.auto_awesome_rounded : Icons.local_florist_rounded, color: star ? const Color(0xFF8A6242) : const Color(0xFF6CB394)),
        const SizedBox(width: 8),
        Expanded(child: Text(star ? '玩一分鐘「接流星・連星座」' : '玩一分鐘「晨露澆水趣」', style: _head)),
        TextButton(key: const Key('building-play'), onPressed: widget.onPlay, child: const Text('去玩', style: TextStyle(fontWeight: FontWeight.w900))),
      ]),
    );
  }

  Widget _gain(Res r, double v) => Row(mainAxisSize: MainAxisSize.min, children: [
        ResIcon(r, size: 16),
        const SizedBox(width: 2),
        Text(_num(v), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Lumi.ink)),
      ]);

  Widget _upgrade(Producer p) {
    final cost = upgradeCost(def, p.level, crew: life.crew, hour: life.hour);
    if (cost == null) {
      return _box(
        color: const Color(0xFFFFF3D6),
        key: const Key('level-max'),
        child: const Text('已經是最高等級 Lv.5，完整星芒與漂浮光環都亮起來了。', style: _soft),
      );
    }
    final have = life.snap.stock[Res.shard];
    final l = p.level;
    String pct(double v) => '${(v * 100).round()}%';
    final what = switch (p.role) {
      Role.aura => '共鳴 +${pct(auraByLevel[l - 1])} → +${pct(auraByLevel[l])}',
      Role.fun => '星芒：${levelSparkle[l]}',
      _ => '產量 ${pct(levelYield[l - 1])} → ${pct(levelYield[l])}，時間 ${pct(levelTime[l - 1])} → ${pct(levelTime[l])}',
    };
    return _box(
      color: Wood.paperDeep,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('升到 Lv.${l + 1}', style: _head),
            Text(what, style: _soft),
          ]),
        ),
        const SizedBox(width: 8),
        FilledButton(
          key: const Key('upgrade'),
          style: FilledButton.styleFrom(
              backgroundColor: have >= cost ? Lumi.deepLavender : Wood.line,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 40)),
          onPressed: widget.onUpgrade,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('升級', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(width: 6),
            const ResIcon(Res.shard, size: 16),
            const SizedBox(width: 2),
            Text('$have/$cost', key: const Key('upgrade-cost'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ),
      ]),
    );
  }

  Widget _aura(Producer p) {
    final range = kAuraRange + (life.crew.has('vera') ? 1 : 0);
    final String big, text;
    if (p.role == Role.aura) {
      final n = life.served(p).length;
      big = '+${(auraByLevel[p.level - 1] * 100).round()}%';
      text = n == 0 ? '周圍 $range 格還沒有會產出的建築，搬近一點就能幫上忙。' : '正在讓周圍 $range 格的 $n 座建築產得更多。';
    } else if (p.produces) {
      final src = life.auraSources(p);
      big = '+${(life.auraFor(p) * 100).round()}%';
      text = src.isEmpty
          ? '周圍 $range 格擺上步道、燈飾或水景，產量最多可以多 ${(kAuraCap * 100).round()}%。'
          : '周圍 $range 格有 ${src.length} 座造景：${src.take(3).map((q) => q.def.nameZh).join('、')}${src.length > 3 ? '…' : ''}（上限 ${(kAuraCap * 100).round()}%）';
    } else {
      return const SizedBox.shrink();
    }
    return _box(
      color: const Color(0xFFE9F5EE),
      child: Row(children: [
        const Icon(Icons.flare_rounded, size: 20, color: Color(0xFF6CB394)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('景觀共鳴光環', style: _head),
            Text(text, style: _soft),
          ]),
        ),
        const SizedBox(width: 6),
        Text(big,
            key: const Key('aura-percent'),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF3F9A78))),
      ]),
    );
  }
}

/// One waiting present: which friend, what happened, what is inside.
class GiftCard extends StatelessWidget {
  final GiftItem gift;
  final String text;
  final VoidCallback onOpen;
  const GiftCard({super.key, required this.gift, required this.text, required this.onOpen});

  @override
  Widget build(BuildContext context) => NoteCard(
        tint: friendColors[gift.friend] ?? Lumi.lavender,
        child: Row(children: [
          FriendFace(gift.friend, size: 48),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(text, style: const TextStyle(fontSize: 13, height: 1.4, color: Lumi.ink, fontWeight: FontWeight.w600)),
              const SizedBox(height: 5),
              BundleRow(gift.bundle),
            ]),
          ),
          const SizedBox(width: 6),
          FilledButton(
            key: Key('gift-${gift.id}'),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB0705F),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 38)),
            onPressed: onOpen,
            child: const Text('收下', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}

class MoreEntry {
  final String id, title, sub;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  /// Waiting things, shown as a small number.
  final int badge;
  const MoreEntry(this.id, this.title, this.sub, this.icon, this.color, this.onTap, {this.badge = 0});
}

/// Everything on the island that is not needed every minute. Pops with the
/// action of the chosen entry.
class MoreSheet extends StatelessWidget {
  /// Heading -> what is found under it.
  final Map<String, List<MoreEntry>> sections;
  final Widget? header;
  const MoreSheet({super.key, required this.sections, this.header});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 42, height: 5, decoration: BoxDecoration(color: const Color(0xFFD9C49C), borderRadius: BorderRadius.circular(3))),
              const SizedBox(height: 14),
              if (header != null) ...[header!, const SizedBox(height: 10)],
              for (final MapEntry(key: title, value: entries) in sections.entries) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: Lumi.inkSoft)),
                  ),
                ),
                for (final e in entries)
                  Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Wood.paperDeep,
                    borderRadius: BorderRadius.circular(6),
                    child: InkWell(
                      key: Key(e.id),
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => Navigator.pop(context, e.onTap),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Row(children: [
                          CircleAvatar(radius: 21, backgroundColor: e.color.withValues(alpha: 0.18), child: Icon(e.icon, color: e.color)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(e.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: Lumi.ink)),
                              Text(e.sub, style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
                            ]),
                          ),
                          if (e.badge > 0) Badge(label: Text(e.badge > 99 ? '99+' : '${e.badge}')),
                          const Icon(Icons.chevron_right_rounded, color: Lumi.inkSoft),
                        ]),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
      );
}
