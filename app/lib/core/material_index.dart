/// Which buildings give which material. Pure Dart: worked out from the catalog
/// and the category roles of economy/rules.dart, nothing is stored.
library;

import 'economy/rules.dart';
import 'island.dart';

/// The three materials buildings give. Starlight is money, not a material: the
/// buildings that give [Res.shard] also leave some starlight behind.
const kBuildingMaterials = [Res.dew, Res.cloud, Res.shard];

/// The material [d] produces, or null for scenery and landscape pieces.
Res? materialOf(BuildingDef d) => switch (categoryRole[d.category]) {
  Role.dew => Res.dew,
  Role.cloud => Res.cloud,
  Role.shard => Res.shard,
  Role.aura || Role.fun || null => null,
};

/// What [defs] leaves for one material, in the same order; all of it for null.
List<BuildingDef> byMaterial(Iterable<BuildingDef> defs, Res? material) =>
    material == null ? defs.toList() : defs.where((d) => materialOf(d) == material).toList();

/// Material -> its buildings in the order of [defs], with the numbers of each.
class MaterialIndex {
  MaterialIndex(Iterable<BuildingDef> defs) : buildings = {for (final m in kBuildingMaterials) m: byMaterial(defs, m)};

  /// Has all three materials as keys, also when a list is empty.
  final Map<Res, List<BuildingDef>> buildings;

  int count(Res material) => buildings[material]?.length ?? 0;

  Map<Res, int> get counts => {for (final m in kBuildingMaterials) m: count(m)};

  /// Buildings that give any material.
  int get total => kBuildingMaterials.fold(0, (n, m) => n + count(m));

  /// How many of [material] there are in each size.
  Map<SizeClass, int> sizes(Res material) => {
    for (final s in SizeClass.values) s: (buildings[material] ?? const []).where((d) => sizeOf(d) == s).length,
  };
}
