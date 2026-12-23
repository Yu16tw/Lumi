import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'land.dart';

/// What the island is made of: one kind of ground and a height (0 or 1) per cell,
/// and a layer of paths above it. Buildings stand on top of both.
///
/// Pure data and rules; no Flutter. The game, the editor and the repository use
/// the same class, so all three agree on what is possible.
enum Terrain {
  grass('grass', '翠綠草地', '預設的草地'),
  cloud('cloud', '軟綿雲層', '邊緣露白，輕輕浮動'),
  water('water', '雲泉淺水', '建築不能放在水上，可以鋪木紋棧道或玻璃銀河橋'),
  flowers('flowers', '繁花原野', '草地裡開滿小花'),
  snow('snow', '微光雪原', '走過會留下淡淡的腳印'),
  plaza('plaza', '暖金廣場', '適合工坊與市集'),
  moss('moss', '苔蘚幽林', '配蘑菇屋和秘境剛剛好');

  final String id, nameZh, hint;
  const Terrain(this.id, this.nameZh, this.hint);
  static Terrain of(String? id) => values.firstWhere((t) => t.id == id, orElse: () => grass);
}

enum PathStyle {
  stone('stone', '暖白石板路', 0),
  cobble('cobble', '鵝卵石花徑', 60),
  boardwalk('boardwalk', '木紋棧道', 80, bridge: true),
  cloudBrick('cloud_brick', '雲朵軟磚路', 100),
  stardust('stardust', '星塵光帶', 200, glows: true),
  moss('moss', '青苔森徑', 90),
  snowPine('snow_pine', '積雪松針道', 120),
  maple('maple', '紅葉石階', 120),
  sakura('sakura', '櫻瓣粉磚路', 140),
  glass('glass', '玻璃銀河橋', 260, bridge: true, glows: true);

  final String id, nameZh;

  /// Starlight, paid once; after that it can be laid without end.
  final int price;
  final bool bridge, glows;
  const PathStyle(this.id, this.nameZh, this.price, {this.bridge = false, this.glows = false});
  static PathStyle? of(String? id) => values.where((p) => p.id == id).firstOrNull;
}

/// How a path cell looks, from the neighbours of the same style.
enum PathShape { single, end, straight, corner, tee, cross }

/// The four sides of a cell: +x, +y (the two that face the player), -x, -y.
const kSides = [(1, 0), (0, 1), (-1, 0), (0, -1)];
int oppositeSide(int s) => (s + 2) % 4;

PathShape shapeOfMask(int mask) {
  final n = [for (var i = 0; i < 4; i++) mask >> i & 1].fold(0, (a, b) => a + b);
  return switch (n) {
    0 => PathShape.single,
    1 => PathShape.end,
    2 => (mask == 0x5 || mask == 0xA) ? PathShape.straight : PathShape.corner,
    3 => PathShape.tee,
    _ => PathShape.cross,
  };
}

/// One change of the editor, enough to take it back.
class GroundCell {
  final Terrain terrain;
  final int elevation;
  final PathStyle? path;
  const GroundCell(this.terrain, this.elevation, this.path);
  static const plain = GroundCell(Terrain.grass, 0, null);
  GroundCell copyWith({Terrain? terrain, int? elevation}) => GroundCell(terrain ?? this.terrain, elevation ?? this.elevation, path);
  GroundCell withPath(PathStyle? p) => GroundCell(terrain, elevation, p);

  @override
  bool operator ==(Object other) => other is GroundCell && other.terrain == terrain && other.elevation == elevation && other.path == path;
  @override
  int get hashCode => Object.hash(terrain, elevation, path);
}

/// What the ground editor does to one cell. Fields that are null stay as they are.
class GroundBrush {
  final Terrain? terrain;
  final int? height;
  final PathStyle? path;
  final bool erasePath;
  const GroundBrush({this.terrain, this.height, this.path, this.erasePath = false});

  GroundCell on(GroundCell c) => GroundCell(terrain ?? c.terrain, height ?? c.elevation, erasePath ? null : path ?? c.path);
}

enum GroundProblem { none, outside, building, waterHigh, waterPath, waterBuilding }

const groundProblemText = <GroundProblem, String>{
  GroundProblem.none: '',
  GroundProblem.outside: '這裡還被雲海覆蓋，先解鎖區域吧',
  GroundProblem.building: '這格有建築，先把它移開再改變高度',
  GroundProblem.waterHigh: '臺地上不能放水池',
  GroundProblem.waterPath: '這種步道不能過水，換成木紋棧道或玻璃銀河橋吧',
  GroundProblem.waterBuilding: '建築不能泡在水裡，先把它移開',
};

class IslandGround {
  IslandGround([Map<int, GroundCell>? cells]) : _cells = {...?cells};
  final Map<int, GroundCell> _cells;

  /// Counts every change: drawings that were made from it know when they are old.
  int revision = 0;
  final Map<int, int> _zoneRevision = {};

  /// The same count for one zone; changes right next to it count too, because
  /// borders and shadows reach across.
  int zoneRevision(int zx, int zy) => _zoneRevision[zy * kGrid + zx] ?? 0;

  static int index(int x, int y) => y * kGrid + x;
  static bool inside(int x, int y) => x >= 0 && y >= 0 && x < kGrid && y < kGrid;

  Map<int, GroundCell> get cells => _cells;
  GroundCell at(int x, int y) => inside(x, y) ? _cells[index(x, y)] ?? GroundCell.plain : GroundCell.plain;
  Terrain terrainAt(int x, int y) => at(x, y).terrain;
  int heightAt(int x, int y) => at(x, y).elevation;
  PathStyle? pathAt(int x, int y) => at(x, y).path;
  bool isWater(int x, int y) => terrainAt(x, y) == Terrain.water;

  /// Water without a bridge: feet get wet.
  bool isOpenWater(int x, int y) {
    final c = at(x, y);
    return c.terrain == Terrain.water && !(c.path?.bridge ?? false);
  }

  void set(int x, int y, GroundCell c) {
    if (!inside(x, y)) return;
    if (c == GroundCell.plain) {
      _cells.remove(index(x, y));
    } else {
      _cells[index(x, y)] = c;
    }
    revision++;
    final seen = <int>{};
    for (final (dx, dy) in const [(-2, -2), (2, -2), (-2, 2), (2, 2)]) {
      final zx = (x + dx).clamp(0, kGrid - 1) ~/ kZoneCells, zy = (y + dy).clamp(0, kGrid - 1) ~/ kZoneCells;
      if (seen.add(zy * kGrid + zx)) _zoneRevision[zy * kGrid + zx] = revision;
    }
  }

  /// Which sides continue with the same style, one height or over stairs.
  int pathMask(int x, int y) {
    final p = pathAt(x, y);
    if (p == null) return 0;
    var m = 0;
    for (var s = 0; s < 4; s++) {
      if (pathAt(x + kSides[s].$1, y + kSides[s].$2) == p) m |= 1 << s;
    }
    return m;
  }

  PathShape pathShape(int x, int y) => shapeOfMask(pathMask(x, y));

  IslandGround copy() => IslandGround(_cells)..revision = revision;

  // ---------------------------------------------------------------- storage

  /// `[cell, terrain, elevation, path?]` per changed cell, for blueprints.
  String encode() => jsonEncode([
        for (final e in _cells.entries) [e.key, e.value.terrain.id, e.value.elevation, e.value.path?.id],
      ]);

  static IslandGround? decode(String? s) {
    if (s == null) return null;
    final g = IslandGround();
    for (final j in jsonDecode(s) as List) {
      if (j case [final int c, final String t, final int e, final Object? p]) {
        if (c >= 0 && c < kGrid * kGrid) g._cells[c] = GroundCell(Terrain.of(t), e == 1 ? 1 : 0, PathStyle.of(p as String?));
      }
    }
    return g;
  }

  static Future<IslandGround> load(DatabaseExecutor db) async {
    final g = IslandGround();
    for (final r in await db.query('island_terrain')) {
      g._cells[r['cell'] as int] = GroundCell(Terrain.of(r['terrain_type'] as String?), (r['elevation'] as int? ?? 0) == 1 ? 1 : 0, null);
    }
    for (final r in await db.query('island_paths')) {
      final c = r['cell'] as int, p = PathStyle.of(r['path_type'] as String?);
      if (p != null) g._cells[c] = (g._cells[c] ?? GroundCell.plain).withPath(p);
    }
    return g;
  }

  /// Writes the given cells (all of them by default) as they are now, as one
  /// batch: filling a whole zone is several hundred statements.
  Future<void> save(DatabaseExecutor t, int now, {Iterable<int>? only}) async {
    final cells = (only ?? _cells.keys).toList();
    // paths that stay the same keep the day they were laid
    final was = <int, String>{};
    final batch = t.batch();
    if (only == null) {
      batch.delete('island_terrain');
      batch.delete('island_paths');
    } else {
      // older SQLite takes at most 999 values in one statement
      for (var i = 0; i < cells.length; i += 500) {
        final some = cells.sublist(i, i + 500 < cells.length ? i + 500 : cells.length);
        for (final r in await t.query('island_paths', where: 'cell IN (${List.filled(some.length, '?').join(',')})', whereArgs: some)) {
          was[r['cell'] as int] = r['path_type'] as String;
        }
      }
    }
    for (final c in cells) {
      final v = _cells[c] ?? GroundCell.plain;
      if (only != null) batch.delete('island_terrain', where: 'cell = ?', whereArgs: [c]);
      if (v.terrain != Terrain.grass || v.elevation != 0) {
        batch.insert('island_terrain', {'cell': c, 'terrain_type': v.terrain.id, 'elevation': v.elevation});
      }
      if (was[c] != null) {
        if (was[c] == v.path?.id) continue;
        batch.delete('island_paths', where: 'cell = ?', whereArgs: [c]);
      }
      if (v.path != null) batch.insert('island_paths', {'cell': c, 'path_type': v.path!.id, 'placed_at': now});
    }
    await batch.commit(noResult: true);
  }
}
