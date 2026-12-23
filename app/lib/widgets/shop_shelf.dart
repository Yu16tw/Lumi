import 'package:flutter/material.dart';

import '../core/island.dart';
import '../core/services.dart';
import '../core/themes.dart';
import 'notice_ui.dart';
import 'study.dart';
import '../data.dart';

/// What the row under the search box is showing.
enum ShopView { all, favorites, recent }

/// Ids of the buildings on the island, the latest placed first, each once.
List<String> recentlyPlaced(Iterable<Placement> placements, {int limit = 12}) {
  final sorted = placements.toList()
    ..sort((a, b) => a.placedAt != b.placedAt ? b.placedAt.compareTo(a.placedAt) : b.id.compareTo(a.id));
  return {for (final p in sorted) p.defId}.take(limit).toList();
}

/// Every word of [query] has to appear in the name, the kind or the theme.
bool matchesBuilding(BuildingDef d, String query) {
  final text = '${d.nameZh} ${d.categoryZh} ${ThemeSeries.of(d.series).nameZh}'.toLowerCase();
  return query.toLowerCase().split(RegExp(r'\s+')).every(text.contains);
}

/// The row of building cards with a search box, starred favourites and the
/// buildings placed most recently.
class ShopShelf extends StatefulWidget {
  /// What the category and theme chips leave over.
  final List<BuildingDef> visible;

  /// Everything on this tab. Searching, favourites and recent look through all
  /// of it, so nothing is hidden by a chip that was picked earlier.
  final List<BuildingDef> all;

  final Iterable<Placement> placements;
  final Widget Function(BuildingDef def) card;

  /// Said when the tab has nothing at all.
  final String empty;

  /// Height of the card row; lower while the keyboard takes half the screen.
  final double height;

  /// Name of a material the lists were already narrowed to, so that an empty
  /// row says why.
  final String? material;

  const ShopShelf({
    super.key,
    required this.visible,
    required this.all,
    required this.placements,
    required this.card,
    this.empty = '收藏還是空的，去建築商店看看吧',
    this.height = 128,
    this.material,
  });

  @override
  State<ShopShelf> createState() => _ShopShelfState();
}

class _ShopShelfState extends State<ShopShelf> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  ShopView _view = ShopView.all;
  late Set<String> _favorites = Services.ready ? Services.store.prefs.favoriteBuildings : {};

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _change(VoidCallback change) {
    setState(change);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _toggleFavorite(String id) {
    setState(() => _favorites = {..._favorites}..toggle(id));
    if (Services.ready) Services.store.prefs.setFavoriteBuildings(_favorites);
  }

  List<BuildingDef> get _list {
    final query = _search.text.trim();
    var list = switch (_view) {
      ShopView.favorites => widget.all.where((d) => _favorites.contains(d.id)).toList(),
      ShopView.recent => [
          for (final id in recentlyPlaced(widget.placements))
            ...widget.all.where((d) => d.id == id),
        ],
      ShopView.all => query.isEmpty ? widget.visible : widget.all,
    };
    if (query.isNotEmpty) list = list.where((d) => matchesBuilding(d, query)).toList();
    return list;
  }

  String get _nothing {
    final m = widget.material;
    if (m != null) return '這裡沒有符合的$m建築，換個素材看看';
    if (_search.text.trim().isNotEmpty) return '找不到這個名字，換個詞試試看';
    return switch (_view) {
      ShopView.favorites => '點卡片右上角的星星，就會收到這裡',
      ShopView.recent => '擺到島上的建築會出現在這裡',
      ShopView.all => widget.empty,
    };
  }

  Widget _toggle(ShopView view, String label) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: SoftChoice(
          key: Key('shop-${view.name}'),
          label: label,
          color: Lumi.vanilla,
          selected: _view == view,
          onTap: () => _change(() => _view = _view == view ? ShopView.all : view),
        ),
      );

  Widget _searchBox() => TextField(
        key: const Key('shop-search'),
        controller: _search,
        onChanged: (_) => _change(() {}),
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        textInputAction: TextInputAction.search,
        maxLines: 1,
        style: const TextStyle(fontSize: 13, color: Lumi.ink),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: Wood.paper,
          hintText: '搜尋建築',
          hintStyle: const TextStyle(fontSize: 13, color: Lumi.inkSoft),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Lumi.inkSoft),
          prefixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          suffixIcon: _search.text.isEmpty
              ? null
              : GestureDetector(
                  key: const Key('shop-search-clear'),
                  onTap: () => _change(_search.clear),
                  child: const Icon(Icons.close_rounded, size: 16, color: Lumi.inkSoft),
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Wood.line)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Wood.oak, width: 1.5)),
        ),
      );

  Widget _card(BuildingDef d) {
    final on = _favorites.contains(d.id);
    return Stack(children: [
      widget.card(d),
      Positioned(
        top: 0,
        right: 0,
        child: Semantics(
          button: true,
          label: on ? '取消最愛 ${d.nameZh}' : '加入最愛 ${d.nameZh}',
          child: GestureDetector(
            key: Key('fav-${d.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggleFavorite(d.id),
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, size: 20, color: on ? Wood.brass : Wood.line),
            ),
          ),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: _searchBox()),
        _toggle(ShopView.favorites, '★ 最愛'),
        _toggle(ShopView.recent, '最近'),
      ]),
      const SizedBox(height: 8),
      SizedBox(
        height: widget.height,
        child: list.isEmpty
            ? Center(child: Text(_nothing, textAlign: TextAlign.center, style: const TextStyle(color: Lumi.inkSoft)))
            // lazily built: only the visible cards decode a small thumbnail
            : ListView.separated(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => _card(list[i]),
              ),
      ),
    ]);
  }
}

extension on Set<String> {
  void toggle(String id) => contains(id) ? remove(id) : add(id);
}
