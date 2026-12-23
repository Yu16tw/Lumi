// 雪絨聖誕 A-5: the lines keep to zero-guilt wording, and the gift exchange
// is all or nothing.

import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/decor.dart';
import 'package:lumi/core/economy/repo.dart' show NotEnough;
import 'package:lumi/core/noel.dart';
import 'package:lumi/island/decor_layer.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

/// The raw pixels of one ornament as [paintDecor] draws it.
Future<List<int>> _pixels(String itemId) async {
  final rec = ui.PictureRecorder();
  paintDecor(ui.Canvas(rec), DecorItem(DecorSource.souvenir, itemId, 'winter'), const ui.Offset(26, 44));
  final img = await rec.endRecording().toImage(52, 52);
  return (await img.toByteData())!.buffer.asUint8List();
}

void main() {
  final everyText = [
    ...noelCocoaLines.values,
    ...noelSolo.values,
    for (final s in noelScenes) ...[s.title, for (final l in s.lines) l.text],
    for (final o in noelOrnaments) o.name,
    noelThanksLine,
  ];

  test('no line hurries anyone', () {
    for (final text in everyText) {
      expect(text, isNot(matches('限時|限定|倒數|最後|錯過|快')), reason: text);
    }
  });

  test('諾亞 is always written that way', () {
    for (final text in everyText) {
      expect(text, isNot(matches('諾雅|諾婭|Noah|noah')), reason: text);
    }
    expect(noelScenes.firstWhere((s) => s.id == 'hat_snow').lines.first.text, startsWith('諾亞'));
  });

  test('five cocoa lines, four two-friend scenes, three solo lines', () {
    expect(noelCocoaLines.keys, ['doris', 'lumia', 'fiona', 'noah', 'puffy']);
    expect(noelScenes, hasLength(4));
    for (final s in noelScenes) {
      expect(s.cast, hasLength(2), reason: s.id);
      for (final l in s.lines) {
        expect(l.text.runes.length, lessThanOrEqualTo(30), reason: l.text);
      }
    }
    expect(noelSolo.keys, ['nimo', 'vera', 'chichiro']);
  });

  test('each ornament has a picture of its own, not the winter lantern', () async {
    final seen = [await _pixels('souvenir_winter')];
    for (final o in noelOrnaments) {
      final p = await _pixels(o.id);
      for (final other in seen) {
        expect(p, isNot(equals(other)), reason: o.id);
      }
      seen.add(p);
    }
  });

  group('exchange', () {
    late TestEnv env;
    late Database db;
    late NoelRepo repo;
    setUp(() async {
      env = await TestEnv.create();
      db = await env.open(kDbVersion);
      repo = NoelRepo(db, clock: () => DateTime(2026, 12, 23, 9));
    });
    tearDown(() async {
      await db.close();
      await env.dispose();
    });

    Future<void> stock(int n, [String id = noelCocoaRecipe]) =>
        db.insert('goods', {'recipe_id': id, 'amount': n}, conflictAlgorithm: ConflictAlgorithm.replace);
    Future<int> have([String id = noelCocoaRecipe]) async =>
        (await db.query('goods', where: 'recipe_id = ?', whereArgs: [id])).first['amount'] as int;
    Future<int> affinity() async {
      final r = await db.query('creature_bonds', where: 'creature = ?', whereArgs: ['lumia']);
      return r.isEmpty ? 0 : r.first['affinity'] as int;
    }

    test('six different ornaments, then thanks and five affinity', () async {
      await stock(8);
      final got = [for (var i = 0; i < 6; i++) (await repo.exchange('lumia', noelCocoaRecipe))!.id];
      expect(got, [for (final o in noelOrnaments) o.id]);
      expect(await affinity(), 0);
      expect(await repo.exchange('lumia', noelCocoaRecipe), isNull);
      expect(await affinity(), 5);
      expect(await have(), 1);
      final items = await DecorRepo(db).load();
      expect(items, hasLength(6));
      expect(items.map((d) => d.owner).toSet(), {'winter'});
      expect(items.any((d) => d.placed), isFalse);
    });

    test('with nothing to give, nothing changes', () async {
      await expectLater(repo.exchange('lumia', noelCocoaRecipe), throwsA(isA<NotEnough>()));
      await stock(0);
      await expectLater(repo.exchange('lumia', noelCocoaRecipe), throwsA(isA<NotEnough>()));
      expect(await have(), 0);
      expect(await db.query('festival_souvenirs'), isEmpty);
    });

    test('only workshop goods are taken', () async {
      await stock(3, 'moon_petal');
      await expectLater(repo.exchange('lumia', 'moon_petal'), throwsArgumentError);
      expect(await have('moon_petal'), 3);
    });

    test('a failure half way gives the goods back', () async {
      await stock(2);
      await db.execute("CREATE TRIGGER no_souvenir BEFORE INSERT ON festival_souvenirs BEGIN SELECT RAISE(ABORT, 'no'); END");
      await expectLater(repo.exchange('lumia', noelCocoaRecipe), throwsA(isA<DatabaseException>()));
      expect(await have(), 2);
      expect(await db.query('festival_souvenirs'), isEmpty);
    });
  });
}
