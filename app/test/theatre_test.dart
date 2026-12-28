// Little scenes between friends, and their notes in the mailbox.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/economy/repo.dart';
import 'package:lumi/core/economy/surprises.dart';
import 'package:lumi/core/island.dart';
import 'package:lumi/core/theatre.dart';
import 'package:lumi/island/island_game.dart';

import 'roaming_test.dart' show gameWith;
import 'support.dart';

final catalog = BuildingCatalog.parse(File('assets/world/buildings_catalog.json').readAsStringSync());

IslandGame pair() {
  final g = gameWith();
  for (final a in g.actors) {
    a
      ..x = 14.5
      ..y = 14.5 + g.actors.indexOf(a) * 2
      ..nextWander = 1e9;
  }
  g.actor('fiona')!
    ..x = 20.5
    ..y = 20.5;
  g.actor('noah')!
    ..x = 21.5
    ..y = 20.5;
  return g;
}

void run(IslandGame g, double seconds) {
  for (var i = 0; i < seconds * 20; i++) {
    g.update(0.05);
  }
}

void main() {
  test('a scene: they face each other, three lines, then back to their day', () {
    final g = pair();
    final a = g.actor('fiona')!, b = g.actor('noah')!;
    expect(g.startSkit(a, b), isTrue);
    expect(g.startSkit(g.actor('doris')!, g.actor('vera')!), isFalse, reason: 'one stage');
    final said = <String>{};
    for (var i = 0; i < 180; i++) {
      g.update(0.05);
      said.addAll([if (a.bubble != null) a.bubble!, if (b.bubble != null) b.bubble!]);
      expect([a.bubble, b.bubble].whereType<String>().length, lessThanOrEqualTo(1));
    }
    expect(said, hasLength(3));
    expect(g.inSkit, isFalse);
    expect(a.mode, CreatureMode.idle);
    expect((a.x, a.y, b.x, b.y), (20.5, 20.5, 21.5, 20.5), reason: 'nobody is moved');
    expect(g.startSkit(a, b), isFalse, reason: 'these two have only just talked');
    // standing side by side, they stay quiet until the pause is over
    for (var i = 0; i < (IslandGame.kPairPause - 20) * 20; i++) {
      g.update(0.05);
      expect(g.inSkit, isFalse);
    }
  });

  test('too far apart, building, taking a picture or a reminder about to ring: no scene', () {
    final g = pair();
    final a = g.actor('fiona')!, b = g.actor('noah')!;
    b.x = 25.5;
    expect(g.startSkit(a, b), isFalse);
    b.x = 21.5;
    g.buildMode = true;
    expect(g.startSkit(a, b), isFalse);
    g.buildMode = false;
    g.photoMode = true;
    expect(g.startSkit(a, b), isFalse);
    g.photoMode = false;
    g.holdTheatre = () => true;
    expect(g.startSkit(a, b), isFalse);
  });

  test('touching the island, a reminder or lifting a friend ends it at once', () async {
    for (final end in <void Function(IslandGame)>[
      (g) => g.stopSkit(),
      (g) => g.holdTheatre = () => true,
      (g) => g.pickUp(g.actor('noah')!, Offset.zero),
      (g) => g.buildMode = true,
    ]) {
      final g = pair();
      final a = g.actor('fiona')!;
      expect(g.startSkit(a, g.actor('noah')!), isTrue);
      run(g, 1);
      end(g);
      g.update(0.05);
      expect(g.inSkit, isFalse);
      expect(a.mode, CreatureMode.idle);
      expect(a.bubble, isNull);
    }
  });

  test('every friend has a voice, and every note is two or three short sentences', () {
    expect(friendVoices.keys.toSet(), noteFriends.toSet());
    for (final f in noteFriends) {
      for (final p in DayPhase.values) {
        for (var v = 0; v < 2; v++) {
          final n = noteOf(noteCode(f, p, v));
          expect(n.friend, f);
          expect(RegExp('[。！？]').allMatches(n.text).length, inInclusiveRange(2, 3), reason: n.text);
          expect(n.text.length, lessThanOrEqualTo(60), reason: n.text);
        }
      }
    }
    expect(noteOf(99999).text, isNotEmpty);
  });

  test('notes are rare, never pile up, are kept when read and can be thrown away', () async {
    final env = await TestEnv.create();
    addTearDown(env.dispose);
    final db = await env.open(kDbVersion);
    final clock = Clock(DateTime(2026, 12, 22, 10));
    await IslandRepo(db, catalog, clock: clock.call).load();
    final eco = EconomyRepo(db, catalog, clock: clock.call);
    Future<List<Map<String, Object?>>> notes() => db.query('letters', where: 'kind = ?', whereArgs: ['note']);

    await eco.arrive();
    expect(await notes(), isEmpty, reason: 'not on the first look');
    clock.now = clock.now.add(const Duration(hours: 2));
    await eco.arrive();
    expect(await notes(), hasLength(1));
    for (var day = 0; day < 4; day++) {
      clock.now = clock.now.add(const Duration(days: 1));
      await eco.arrive();
    }
    expect(await notes(), hasLength(1), reason: 'the unread one is enough');
    final id = (await notes()).single['id'] as int;
    await eco.openLetter(id);
    expect((await notes()).single['opened_at'], isNotNull, reason: 'kept');
    clock.now = clock.now.add(const Duration(days: 1));
    await eco.arrive();
    expect(await notes(), hasLength(2));
    final other = await db.query('letters', where: 'kind != ?', whereArgs: [MailKind.note.name]);
    if (other.isNotEmpty) {
      await eco.deleteNote(other.first['id'] as int);
      expect(await db.query('letters', where: 'id = ?', whereArgs: [other.first['id']]), isNotEmpty, reason: 'only notes can be thrown away');
    }
    await eco.deleteNote(id);
    expect(await notes(), hasLength(1));
  });
}
