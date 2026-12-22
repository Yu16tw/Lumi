import 'package:flutter/material.dart';

import '../core/ground.dart';
import '../core/themes.dart';
import '../data.dart';
import '../widgets/notice_ui.dart';
import '../widgets/study.dart';

/// The brushes of the ground editor: seven grounds, up and down one step.
class TerrainShelf extends StatelessWidget {
  final GroundBrush? brush;
  final ValueChanged<GroundBrush?> onPick;
  const TerrainShelf({super.key, required this.brush, required this.onPick});

  @override
  Widget build(BuildContext context) => ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _BrushCard(
            key: const Key('brush-raise'),
            label: '抬高一階',
            note: '自動長出台階',
            selected: brush?.height == 1,
            picture: const _StepIcon(up: true),
            onTap: () => onPick(brush?.height == 1 ? null : const GroundBrush(height: 1)),
          ),
          _BrushCard(
            key: const Key('brush-lower'),
            label: '降回平地',
            note: '把臺地鏟平',
            selected: brush?.height == 0,
            picture: const _StepIcon(up: false),
            onTap: () => onPick(brush?.height == 0 ? null : const GroundBrush(height: 0)),
          ),
          for (final t in Terrain.values)
            _BrushCard(
              key: Key('terrain-${t.id}'),
              label: t.nameZh,
              note: t.hint,
              selected: brush?.terrain == t,
              picture: Image.asset('assets/ground/${t.id}.webp', fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: Lumi.mint)),
              onTap: () => onPick(brush?.terrain == t ? null : GroundBrush(terrain: t)),
            ),
        ],
      );
}

/// Ten path styles; one is free from the start, the others are bought once.
class PathShelf extends StatelessWidget {
  final GroundBrush? brush;
  final Set<PathStyle> owned;
  final int starlight;
  final ValueChanged<GroundBrush?> onPick;
  final ValueChanged<PathStyle> onBuy;
  const PathShelf({super.key, required this.brush, required this.owned, required this.starlight, required this.onPick, required this.onBuy});

  @override
  Widget build(BuildContext context) => ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _BrushCard(
            key: const Key('path-erase'),
            label: '收起步道',
            note: '塗過就收走',
            selected: brush?.erasePath ?? false,
            picture: const Center(child: Icon(Icons.cleaning_services_rounded, color: Lumi.inkSoft, size: 26)),
            onTap: () => onPick((brush?.erasePath ?? false) ? null : const GroundBrush(erasePath: true)),
          ),
          for (final p in PathStyle.values)
            _BrushCard(
              key: Key('path-${p.id}'),
              label: p.nameZh,
              note: owned.contains(p)
                  ? (p.bridge ? '可以跨過水面' : p.glows ? '晚上會發光' : '可以一直鋪')
                  : '${p.price} 星光・買一次',
              warn: !owned.contains(p) && p.price > starlight,
              selected: brush?.path == p,
              dim: !owned.contains(p),
              picture: Image.asset('assets/ground/path_${p.id}.webp', fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: Lumi.cream)),
              onTap: () => owned.contains(p) ? onPick(brush?.path == p ? null : GroundBrush(path: p)) : onBuy(p),
            ),
        ],
      );
}

/// One cell or a stroke; take back the last stroke.
class BrushBar extends StatelessWidget {
  final bool smear, canUndo;
  final ValueChanged<bool> onSmear;
  final VoidCallback onUndo;
  const BrushBar({super.key, required this.smear, required this.canUndo, required this.onSmear, required this.onUndo});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SoftChoice(key: const Key('brush-single'), label: '單格', color: Lumi.mint, selected: !smear, onTap: () => onSmear(false)),
        SoftChoice(key: const Key('brush-smear'), label: '塗抹', color: Lumi.mint, selected: smear, onTap: () => onSmear(true)),
        TextButton.icon(
          key: const Key('brush-undo'),
          onPressed: canUndo ? onUndo : null,
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: const Text('撤銷一步'),
        ),
        Text(smear ? '一指塗抹，兩指移動畫面' : '點一下畫一格，拖曳移動畫面', style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
      ]);
}

/// Twelve theme series as a row that can be pushed along.
class SeriesFilter extends StatelessWidget {
  final ThemeSeries? selected;
  final Map<ThemeSeries, int> counts;
  final ValueChanged<ThemeSeries?> onPick;
  const SeriesFilter({super.key, required this.selected, required this.counts, required this.onPick});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 36,
        child: ListView(key: const Key('series-filter'), scrollDirection: Axis.horizontal, children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: SoftChoice(key: const Key('series-all'), label: '全部主題', color: Lumi.lavender, selected: selected == null, onTap: () => onPick(null)),
          ),
          for (final t in ThemeSeries.values)
            if ((counts[t] ?? 0) > 0)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SoftChoice(
                  key: Key('series-${t.id}'),
                  label: '${t.nameZh} ${counts[t]}',
                  color: Color.lerp(t.color, Colors.white, 0.55)!,
                  selected: selected == t,
                  onTap: () => onPick(selected == t ? null : t),
                ),
              ),
        ]),
      );
}

/// Small coloured tag of a series on a card.
class SeriesBadge extends StatelessWidget {
  final ThemeSeries series;
  const SeriesBadge(this.series, {super.key});
  @override
  Widget build(BuildContext context) => Semantics(
        label: series.nameZh,
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
          decoration: BoxDecoration(color: series.color, borderRadius: BorderRadius.circular(9), border: Border.all(color: Wood.line, width: 1.2)),
          child: Text(series.badge, textScaler: TextScaler.noScaling, style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, height: 1.2)),
        ),
      );
}

class _BrushCard extends StatelessWidget {
  final String label, note;
  final bool selected, dim, warn;
  final Widget picture;
  final VoidCallback onTap;
  const _BrushCard({super.key, required this.label, required this.note, required this.selected, required this.picture, required this.onTap, this.dim = false, this.warn = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 100,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: selected ? Lumi.lavender.withValues(alpha: 0.55) : Lumi.cream,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: selected ? Lumi.deepLavender : Lumi.lavender, width: selected ? 2.4 : 1.5),
              ),
              child: Column(children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(fit: StackFit.expand, children: [
                      picture,
                      if (dim) ColoredBox(color: Wood.paper.withValues(alpha: 0.45)),
                      if (dim) const Center(child: Icon(Icons.lock_rounded, color: Lumi.inkSoft, size: 20)),
                    ]),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Lumi.ink)),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(note, style: TextStyle(fontSize: 10.5, color: warn ? const Color(0xFFD9708F) : Lumi.inkSoft, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _StepIcon extends StatelessWidget {
  final bool up;
  const _StepIcon({required this.up});
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xFFDDEFC6),
        child: Center(child: Icon(up ? Icons.stairs_rounded : Icons.horizontal_rule_rounded, color: const Color(0xFF6E9A58), size: 30)),
      );
}
