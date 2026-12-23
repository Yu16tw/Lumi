import 'package:flutter/material.dart';

import '../core/economy/rules.dart';
import '../core/material_index.dart';
import '../data.dart';
import 'notice_ui.dart';

const _colors = <Res, Color>{Res.dew: Lumi.blue, Res.cloud: Lumi.cream, Res.shard: Lumi.pink};

/// One row of chips: all materials, then each material with the number of
/// buildings that give it. Scrolls sideways and grows with the text size, so
/// it has no fixed height.
///
/// It only reports the choice; narrow the lists with [byMaterial].
class MaterialFilter extends StatelessWidget {
  final Res? selected;
  final Map<Res, int> counts;
  final ValueChanged<Res?> onPick;
  const MaterialFilter({super.key, required this.selected, required this.counts, required this.onPick});

  Widget _chip(Res? material, String label) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: Semantics(
      button: true,
      selected: selected == material,
      child: SoftChoice(
        key: Key('material-${material?.name ?? 'all'}'),
        label: label,
        color: material == null ? Lumi.lavender : _colors[material]!,
        selected: selected == material,
        // tapping the picked one again takes the filter off
        onTap: () => onPick(selected == material ? null : material),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const Key('material-filter'),
    scrollDirection: Axis.horizontal,
    child: Row(children: [
      _chip(null, '全部素材'),
      for (final m in kBuildingMaterials)
        // the picked one stays even at zero, so it can always be taken off
        if ((counts[m] ?? 0) > 0 || selected == m) _chip(m, '${resNames[m]} ${counts[m] ?? 0}'),
    ]),
  );
}
