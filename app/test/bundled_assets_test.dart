// What the catalogue promises must really be in the app: every building with
// all its frames, and its folder listed in pubspec.yaml.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/data.dart';
import 'package:lumi/island/island_game.dart' show Lighting, portraitStep;
import 'package:lumi/widgets/sprite.dart' show portraitMotion;

void main() {
  final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());
  final pubspec = File('pubspec.yaml').readAsStringSync();

  test('one hundred buildings, each with every frame, day and night', () {
    expect(catalog.defs, hasLength(kBuildingCount));
    for (final d in catalog.defs) {
      expect(d.frames, inInclusiveRange(12, 16), reason: d.id);
      for (var i = 0; i < d.frames; i++) {
        expect(File(d.framePath(i)).existsSync(), isTrue, reason: d.framePath(i));
        if (d.hasEmissive) expect(File(d.emitPath(i)).existsSync(), isTrue, reason: d.emitPath(i));
      }
      expect(File('assets/world/buildings/${d.id}/meta.json').existsSync(), isTrue, reason: d.id);
    }
  });

  test('every building folder is packed into the app, and nothing listed is missing', () {
    for (final d in catalog.defs) {
      expect(pubspec, contains('- assets/world/buildings/${d.id}/'), reason: d.id);
    }
    for (final m in RegExp(r'^\s+- (assets/\S+)', multiLine: true).allMatches(pubspec)) {
      final p = m[1]!;
      expect(p.endsWith('/') ? Directory(p).existsSync() : File(p).existsSync(), isTrue, reason: p);
    }
  });

  test('ten friends: every picture the app can ask for is there, and nothing of the first six', () {
    expect(creatures, hasLength(10));
    for (final c in creatures) {
      final asked = {
        c.avatar, c.card, for (final v in views.keys) c.view(v), for (final p in poses.keys) c.pose(p), for (final e in c.expressions) c.expr(e),
        for (final a in clips) ...c.frames(a),
      };
      for (final f in asked) {
        expect(File(f).existsSync(), isTrue, reason: f);
      }
      if (c.moving) {
        // some walk, some float: island.json says which
        final mode = (jsonDecode(File('${c.dir}/island/island.json').readAsStringSync()) as Map)['mode'] as String;
        for (final d in ['fl', 'fr', 'bl', 'br']) {
          expect(File('${c.dir}/island/${mode}_${d}_00.webp').existsSync(), isTrue, reason: '${c.id} ${mode}s $d');
        }
      }
      expect(pubspec, contains('- ${c.dir}/'));
      expect(File('android/app/src/main/res/drawable-nodpi/lumi_${c.id}.png').existsSync(), isTrue, reason: 'face on the notification');
    }
    for (final old in heirOf.keys) {
      expect(Directory('assets/creatures/$old').existsSync(), isFalse, reason: old);
      expect(pubspec, isNot(contains('creatures/$old/')));
      expect(File('android/app/src/main/res/drawable-nodpi/lumi_$old.png').existsSync(), isTrue, reason: 'alarms set by 1.2.0 still name it');
    }
  });

  test('names of friends no longer used appear nowhere in the app', () {
    final gone = RegExp('諾亞星|噗芙|星拉|露娜|蘑希|芙芙|米絲蒂');
    for (final root in ['lib', 'assets/data', 'assets/world/buildings_catalog.json', 'assets/world/home.json', 'web', 'android/app/src/main/res/values', 'pubspec.yaml']) {
      final files = FileSystemEntity.isDirectorySync(root) ? Directory(root).listSync(recursive: true).whereType<File>() : [File(root)];
      for (final f in files.where((f) => RegExp(r'\.(dart|json|html|js|xml|yaml|frag)$').hasMatch(f.path))) {
        expect(gone.stringMatch(f.readAsStringSync()), isNull, reason: f.path);
      }
    }
  });

  test('a friend with one picture hops and breathes, it never glides', () {
    var top = 0.0, low = 99.0;
    for (var t = 0.0; t < 2; t += 0.02) {
      final m = portraitStep(t, walking: true);
      top = m.up > top ? m.up : top;
      low = m.up < low ? m.up : low;
      expect(portraitStep(t, walking: false).up, 0);
      expect(portraitStep(t, walking: true, still: true).up, 0, reason: 'asleep');
      expect(m.stretch, inInclusiveRange(0.9, 1.1));
      expect(portraitMotion(t, lively: true).up, inInclusiveRange(0, 0.14));
    }
    expect(top, greaterThan(6));
    expect(low, lessThan(0.5));
  });

  test('friends are easier to see at night than the scenery, and look the same by day', () {
    for (final l in Lighting.table.values) {
      final f = l.forFriends;
      expect(f.r, greaterThanOrEqualTo(l.r));
      expect(f.g, greaterThanOrEqualTo(l.g));
      expect(f.b, greaterThanOrEqualTo(l.b));
      if (l.night == 0) expect((f.r, f.g, f.b, f.sat), (l.r, l.g, l.b, l.sat));
      if (l.night == 1) expect(f.r, inInclusiveRange(0.6, 0.8), reason: 'visible, still clearly night');
    }
  });
}
