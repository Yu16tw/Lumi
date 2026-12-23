// 建築與合成物的短文：一個不漏，也不多出沒有的 ID。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/economy/rules.dart';
import 'package:lumi/core/festival.dart';
import 'package:lumi/core/flavor.dart';
import 'package:lumi/core/island.dart';

void main() {
  test('every building and recipe has its own short line', () {
    final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
    expect(buildingFlavor.keys.toSet(), {for (final d in catalog.defs) d.id});
    expect(recipeFlavor.keys.toSet(), {for (final r in [...recipes, ...festivalRecipes]) r.id});
    final all = [...buildingFlavor.values, ...recipeFlavor.values];
    expect(all.toSet(), hasLength(all.length), reason: 'no line is used twice');
  });
}
