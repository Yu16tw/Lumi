import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/bonds.dart';
import '../core/cues.dart';
import '../core/decor.dart';
import '../core/economy/rules.dart' show friendSpecs, recipeById;
import '../core/island.dart';
import '../core/noel.dart';
import '../core/services.dart';
import '../data.dart' show Lumi;
import '../island/decor_layer.dart';
import '../screens/island.dart' show kCatalogAsset;
import 'res_ui.dart';
import 'study.dart';
import 'ui.dart';

/// Everything newly reached, on one card.
Future<void> showBondRewards(BuildContext context, List<BondReward> rewards, BondBook book) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('bond-reveal'),
        backgroundColor: Lumi.cream,
        shape: const StudyBorder(cut: 8, side: BorderSide(color: Wood.line)),
        scrollable: true,
        title: Text(rewards.length > 1 ? '這段時間的回憶' : '牠想給你看一樣東西',
            textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19, color: Lumi.ink)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final r in rewards)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(children: [
                FriendFace(r.creature, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${friendSpecs[r.creature]?.nameZh ?? '朋友'}：${switch (r.kind) {
                      BondKind.keepsake => '送你「${book.keepsakeName(r.creature)}」',
                      BondKind.frame => '把自己的相框交給你',
                      BondKind.talk => '開始說一些悄悄話',
                      BondKind.letter => '寫了一封長信，會寄到漂浮信箱',
                    }}',
                    style: const TextStyle(fontSize: 14, height: 1.5, color: Lumi.ink),
                  ),
                ),
              ]),
            ),
          const Text('小擺飾可以到牠的故事頁擺到島上。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        ]),
        actionsAlignment: MainAxisAlignment.center,
        actions: [FilledButton(key: const Key('bond-reveal-close'), onPressed: () => Navigator.pop(context), child: const Text('收下'))],
      ),
    );

/// The cupboard of keepsakes and souvenirs. A covered one is listed as set out;
/// it shows again once its cell is free.
Future<void> showDecorShelf(BuildContext context,
        {required List<DecorItem> Function() items, required String Function(DecorItem) nameOf, required Future<void> Function(DecorItem) toggle}) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Lumi.cream,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: StatefulBuilder(
            builder: (context, redraw) => ListView(
              key: const Key('decor-shelf'),
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              children: [
                const Text('小擺飾櫃', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Lumi.ink)),
                const SizedBox(height: 8),
                if (items().isEmpty) const Text(kBondLockedLine, style: TextStyle(color: Lumi.inkSoft)),
                for (final d in items())
                  Row(children: [
                    DecorThumb(d, size: 48),
                    const SizedBox(width: 10),
                    Expanded(child: Text(noelName(d.id) ?? nameOf(d), style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink))),
                    TextButton(
                      key: Key('shelf-${d.id}'),
                      onPressed: () async {
                        await toggle(d);
                        if (context.mounted) redraw(() {});
                      },
                      child: Text(d.placed ? '收起來' : '擺到島上'),
                    ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );

/// What to give a friend in the 雪絨聖誕 exchange; the recipe id, or null.
/// [goods] leaves out what open orders ask for.
Future<String?> showGiftSheet(BuildContext context, String friend, Map<String, int> goods) => showModalBottomSheet<String>(
      context: context,
      backgroundColor: Lumi.cream,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: ListView(
            key: const Key('gift-sheet'),
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            children: [
              Text('和$friend交換禮物', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Lumi.ink)),
              const SizedBox(height: 4),
              Text(goods.isEmpty ? '現在沒有多的成品。到工坊做一份，隨時都能來換。' : '選一件工坊成品，牠會回送一件小擺飾。訂單要的已經先留著。',
                  style: const TextStyle(fontSize: 13, height: 1.5, color: Lumi.inkSoft)),
              const SizedBox(height: 6),
              for (final MapEntry(key: id, value: n) in goods.entries)
                Row(children: [
                  Expanded(child: Text('${recipeById[id]?.nameZh ?? id} × $n', style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink))),
                  TextButton(key: Key('gift-$id'), onPressed: () => Navigator.pop(context, id), child: const Text('送這個')),
                ]),
            ],
          ),
        ),
      ),
    );

enum DecorAction { flip, move, putAway }

/// What can be done with an ornament that was tapped on the island.
Future<DecorAction?> showDecorSheet(BuildContext context, DecorItem d, String name) => showModalBottomSheet<DecorAction>(
      context: context,
      backgroundColor: Lumi.cream,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              DecorThumb(d, size: 48),
              const SizedBox(width: 12),
              Expanded(child: Text(noelName(d.id) ?? name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Lumi.ink))),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 8, children: [
              for (final (a, label, icon) in const [
                (DecorAction.flip, '轉個方向', Icons.flip_rounded),
                (DecorAction.move, '搬到別處', Icons.open_with_rounded),
                (DecorAction.putAway, '收起來', Icons.inventory_2_outlined),
              ])
                OutlinedButton.icon(key: Key('decor-${a.name}'), icon: Icon(icon, size: 18), label: Text(label), onPressed: () => Navigator.pop(context, a)),
            ]),
          ]),
        ),
      ),
    );

/// The four milestones of one friend, on its story page.
class BondRewardsPanel extends StatefulWidget {
  final String id;
  final EdgeInsets margin;
  const BondRewardsPanel({super.key, required this.id, this.margin = EdgeInsets.zero});

  @override
  State<BondRewardsPanel> createState() => _BondRewardsPanelState();
}

class _BondRewardsPanelState extends State<BondRewardsPanel> {
  BondBook? _book;
  Set<int> _reached = const {};
  DecorItem? _keepsake;
  bool _full = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final db = Services.store.db;
      final book = await BondBook.load();
      final repo = BondRepo(db, clock: Services.store.clock);
      await repo.award();
      final rows = await db.query('bond_rewards', where: 'creature_id = ?', whereArgs: [widget.id]);
      final items = await DecorRepo(db).load();
      if (!mounted) return;
      setState(() {
        _book = book;
        _reached = {for (final r in rows) r['milestone'] as int};
        _keepsake = items.where((d) => d.id == keepsakeId(widget.id)).firstOrNull;
      });
    } catch (e) {
      debugPrint('bonds: $e');
    }
  }

  /// Sets the keepsake down next to where its friend is standing.
  Future<void> _setOut(DecorItem d) async {
    final db = Services.store.db;
    final catalog = BuildingCatalog.parse(await rootBundle.loadString(kCatalogAsset, cache: false));
    final snap = await IslandRepo(db, catalog, clock: Services.store.clock).load();
    final grid = IslandGrid(catalog: catalog, unlocked: snap.unlocked, placements: snap.placements, ground: snap.ground);
    final c = snap.creatures[widget.id];
    final from = c == null ? math.Point(kGrid ~/ 2, kGrid ~/ 2) : math.Point(c.x, c.y);
    final others = (await DecorRepo(db).load()).where((o) => o.id != d.id);
    final spot = decorSpot(grid, from, others);
    if (spot == null) {
      if (mounted) setState(() => _full = true);
      return;
    }
    cue(Cue.toggle);
    await DecorRepo(db).place(d, spot.x, spot.y);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    if (book == null) return const SizedBox.shrink();
    return Padding(
      padding: widget.margin,
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('牠想給你的東西', style: TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
          const SizedBox(height: 8),
          for (final k in BondKind.values) _milestone(k, book),
        ]),
      ),
    );
  }

  Widget _milestone(BondKind k, BondBook book) {
    final open = _reached.contains(k.affinity), d = _keepsake;
    return Padding(
      key: Key('bond-${k.name}-${open ? 'open' : 'locked'}'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(open ? Icons.card_giftcard_rounded : Icons.lock_rounded, size: 18, color: open ? Wood.rose : Wood.offInk),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k == BondKind.keepsake && open ? book.keepsakeName(widget.id) : k.nameZh,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Lumi.ink)),
            if (!open)
              const Text(kBondLockedLine, style: TextStyle(fontSize: 12, color: Lumi.inkSoft))
            else
              ...switch (k) {
                BondKind.keepsake => [
                    if (d != null)
                      Row(children: [
                        DecorThumb(d, size: 44),
                        const SizedBox(width: 8),
                        TextButton(
                          key: const Key('keepsake-toggle'),
                          onPressed: () => d.placed ? DecorRepo(Services.store.db).putAway(d).then((_) => _load()) : _setOut(d),
                          child: Text(d.placed ? '收起來' : '擺到島上'),
                        ),
                      ]),
                    if (_full) const Text('島上暫時沒有空格子，先收著。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
                  ],
                BondKind.frame => [const Text('拍照時可以選用。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft))],
                BondKind.talk => [
                    for (final line in book.secrets(widget.id))
                      Text('「$line」', style: const TextStyle(fontSize: 12.5, height: 1.6, color: Lumi.ink)),
                  ],
                BondKind.letter => [const Text('寄到漂浮信箱，可以一直重讀。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft))],
              },
          ]),
        ),
      ]),
    );
  }
}
