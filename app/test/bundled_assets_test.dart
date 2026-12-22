// What the catalogue promises must really be in the app: every building with
// all its frames, and its folder listed in pubspec.yaml.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/island.dart';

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
}
