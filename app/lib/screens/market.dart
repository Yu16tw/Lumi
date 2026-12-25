/// 雲海小市集: the airship's shelf. A window of six for the week on top of
/// everything else; starlight or workshop goods, one of each.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../core/cozy/items.dart';
import '../core/cozy/market.dart';
import '../core/cues.dart';
import '../core/economy/repo.dart' show NotEnough;
import '../core/economy/rules.dart';
import '../core/island.dart' show IslandError;
import '../core/services.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import '../widgets/res_ui.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'workshop.dart' show RecipeIcon;

enum _Shelf {
  window('這週櫥窗', null),
  trinket('擺飾', CozyKind.trinket),
  paper('信紙', CozyKind.paper),
  sheet('樂譜', CozyKind.sheet),
  headwear('頭飾', CozyKind.headwear);

  final String label;
  final CozyKind? kind;
  const _Shelf(this.label, this.kind);
}

const _looks = <CozyKind, (IconData, Color)>{
  CozyKind.trinket: (Icons.toys_rounded, Color(0xFFF4CDBB)),
  CozyKind.paper: (Icons.description_rounded, Color(0xFFF4D7E5)),
  CozyKind.sheet: (Icons.music_note_rounded, Color(0xFFD9C9F2)),
  CozyKind.headwear: (Icons.face_retouching_natural_rounded, Color(0xFFD9EBDD)),
};

class MarketScreen extends StatefulWidget {
  /// After something was taken home, so that the island can read again.
  final VoidCallback? onChanged;

  /// Which sounds this build has; the audio service's answer when null.
  final bool Function(String sound)? hasSound;
  const MarketScreen({super.key, this.onChanged, this.hasSound});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  late final List<CozyItem> _items = marketShelf(hasSound: widget.hasSound ?? (s) => Services.audio?.has(s) ?? false);
  MarketState? _state;
  _Shelf _shelf = _Shelf.window;
  bool _busy = false;

  Database get _db => Services.store.db;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final s = await loadMarket(_db);
    if (mounted) setState(() => _state = s);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Lumi.ink,
      content: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
      duration: const Duration(seconds: 3),
    ));

  Future<void> _buy(CozyItem item, {required bool withGoods}) async {
    final state = _state!;
    final recipe = recipeById[item.recipeId]!;
    if (withGoods ? !state.canPayGoods(item) : !state.canPayStars(item)) {
      cue(Cue.select);
      _say(withGoods
          ? '${recipe.nameZh}到工坊慢慢做就有了，訂單要的會先幫你留著。'
          : '再攢 ${item.starlight - state.starlight} 星光就可以帶回家。收建築、交訂單都會慢慢變多，它會一直在架上。');
      return;
    }
    if (_busy) return;
    _busy = true;
    try {
      final price = withGoods ? '${recipe.nameZh} ×${item.goodsCount}' : '${item.starlight} 星光';
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(item.nameZh),
          content: Text('用 $price 帶回家嗎？'),
          actions: [
            TextButton(onPressed: uiTap(() => Navigator.pop(c, false), UiSound.back), child: const Text('再看看')),
            FilledButton(key: const Key('market-yes'), onPressed: uiTap(() => Navigator.pop(c, true), null), child: const Text('帶回家')),
          ],
        ),
      );
      if (ok != true) return;
      if (await buyMarketItem(_db, item, withGoods: withGoods, now: Services.store.clock())) {
        cue(Cue.deliver);
        widget.onChanged?.call();
        if (mounted) _say('${item.nameZh}收藏好了。');
      }
      await _load();
    } on NotEnough catch (e) {
      // the bag changed while the question was open
      if (mounted) _say('$e，慢慢收集就好');
      await _load();
    } on IslandError catch (e) {
      if (mounted) _say(e.message);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final tabs = [
      for (final s in _Shelf.values)
        if (s.kind == null || _items.any((i) => i.kind == s.kind)) s,
    ];
    final shown = _shelf.kind == null
        ? marketWindow(Services.store.clock(), _items)
        : [for (final i in _items) if (i.kind == _shelf.kind) i];
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.blue,
        child: SafeArea(
          child: ListView(
            key: const Key('market-list'),
            padding: const EdgeInsets.all(Wood.margin),
            children: [
              Row(children: [
                RoundBack(onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: Wood.gap),
                const Expanded(child: Text('雲海小市集', style: Wood.pageTitle)),
              ]),
              const SizedBox(height: Wood.gap),
              if (state == null)
                const Center(child: HintBubble(text: '飛船正在靠岸…'))
              else ...[
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('船今天停在岸邊。架上的東西一直都在，價格也不變。', style: Wood.pageSub),
                    const SizedBox(height: 8),
                    Row(children: [
                      const ResIcon(Res.starlight, size: 22),
                      const SizedBox(width: 6),
                      Flexible(child: Text('星光 ${state.starlight}', key: const Key('market-starlight'), style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink))),
                    ]),
                  ]),
                ),
                const SizedBox(height: Wood.gap),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in tabs)
                    ChoiceChip(
                      key: Key('market-tab-${s.name}'),
                      label: Text(s.label),
                      selected: s == _shelf,
                      onSelected: (_) {
                        UiSfx.play(UiSound.tab);
                        setState(() => _shelf = s);
                      },
                    ),
                ]),
                for (final item in shown)
                  Padding(
                    padding: const EdgeInsets.only(top: Wood.gap),
                    child: _ItemCard(item, state, (withGoods) => unawaited(_buy(item, withGoods: withGoods))),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  final CozyItem item;
  final MarketState state;
  final void Function(bool withGoods) onBuy;
  const _ItemCard(this.item, this.state, this.onBuy);

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _looks[item.kind]!;
    final recipe = recipeById[item.recipeId]!;
    final owned = state.owned.contains(item.id);
    return SoftCard(
      key: Key('market-${item.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: studyTile(color),
            child: Icon(icon, color: Wood.walnut, size: 28),
          ),
          const SizedBox(width: Wood.gap),
          Expanded(child: Text(item.nameZh, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Lumi.ink))),
        ]),
        const SizedBox(height: 10),
        if (owned)
          const Text('收藏了', style: TextStyle(fontWeight: FontWeight.w800, color: Wood.doneInk))
        else
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilledButton(
              key: Key('stars-${item.id}'),
              onPressed: () => onBuy(false),
              child: Text('${item.starlight} 星光'),
            ),
            OutlinedButton(
              key: Key('goods-${item.id}'),
              onPressed: () => onBuy(true),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                RecipeIcon(item.recipeId, size: 28),
                const SizedBox(width: 6),
                Flexible(child: Text('${recipe.nameZh} ×${item.goodsCount}')),
              ]),
            ),
          ]),
      ]),
    );
  }
}
