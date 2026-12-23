import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/blueprints.dart';

import 'support.dart';

/// One unreadable drawing or zone list must not keep the whole update from
/// happening, and nothing of it is thrown away.
void main() {
  test('v8 with damaged JSON still becomes v9', () async {
    final env = await TestEnv.create();
    var db = await env.open(8);
    await db.update('island_state', {'unlocked_zones_json': '{broken'});
    await db.insert('island_placements', {'building_def_id': 'cream_cloud_house', 'grid_x': 30, 'grid_y': 2, 'placed_at': 1});
    await db.insert('island_blueprints', {'slot': 1, 'name': '壞掉', 'layout_json': '[[', 'saved_at': 1});
    await db.insert('island_blueprints', {'slot': 2, 'name': '好的', 'layout_json': jsonEncode([['cream_cloud_house', 3, 4, 0, 1]]), 'saved_at': 1});
    await db.close();

    db = await env.open(9);
    final rows = await db.query('island_blueprints', orderBy: 'slot');
    expect(rows.first['layout_json'], '[[', reason: 'kept as it was');
    expect((jsonDecode(rows.last['layout_json'] as String) as List).single.sublist(1, 3), [15, 16]);
    final zones = (jsonDecode((await db.query('island_state')).single['unlocked_zones_json'] as String) as List).cast<String>();
    expect(zones, contains('zone_3_1'), reason: 'the square under the building (x 30, y 2) stays open');
    expect(() => Blueprint.fromRow(rows.first), throwsA(anything), reason: 'readers skip it');
    await db.close();
    await env.dispose();
  });
}
