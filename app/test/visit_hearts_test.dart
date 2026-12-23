// Stickers, reply codes, the visit book and the shelf of kept islands.

import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/core/backup.dart';
import 'package:lumi/core/backup_code.dart';
import 'package:lumi/core/db.dart';
import 'package:lumi/core/tour_code.dart';
import 'package:lumi/core/visits.dart';

import 'support.dart';

void main() {
  late TestEnv env;
  late Clock clock;
  late VisitsRepo visits;
  setUp(() async {
    env = await TestEnv.create();
    clock = Clock(DateTime(2026, 12, 23, 9));
    visits = VisitsRepo(await env.open(kDbVersion), clock: clock.call);
  });
  tearDown(() async {
    await visits.db.close();
    await env.dispose();
  });

  Future<List<Object>> rewards() async =>
      [for (final t in ['progress', 'resources', 'creature_bonds', 'economy_state']) await visits.db.query(t)];

  test('a reply code is short, survives wrapping and refuses damage', () {
    const note = HeartNote('0102030405060708', 'a1a2a3a4a5a6a7a8', 'leaf', 'noah');
    final code = encodeHeart(note);
    expect(code.length, lessThan(50));
    final r = readHeart(' ${code.substring(0, 20)}\n${code.substring(20)} ');
    expect((r.islandUid, r.heartId, r.sticker, r.friendId), (note.islandUid, note.heartId, note.sticker, note.friendId));
    final at = kHeartHead.length + 3;
    for (final bad in ['', 'LUMITOUR1.abc', code.substring(0, code.length - 4), '${code.substring(0, at)}${code[at] == 'A' ? 'B' : 'A'}${code.substring(at + 1)}']) {
      expect(() => readHeart(bad), throwsA(isA<TourError>()), reason: bad);
    }
    expect(() => readBackup(code), throwsA(isA<BackupError>().having((e) => e.message, 'message', contains('紀念簿'))));
  });

  test('one sticker per island per day', () async {
    final first = await visits.leave('11' * 8, 'star', 'nimo');
    final again = await visits.leave('11' * 8, 'cloud', 'vera');
    expect((again.note.heartId, again.note.sticker), (first.note.heartId, 'star'));
    await visits.leave('22' * 8, 'cloud', 'nimo');
    clock.now = DateTime(2026, 12, 24, 0, 1);
    expect(await visits.leftToday('11' * 8), isNull);
    expect((await visits.leave('11' * 8, 'cloud', 'nimo')).note.heartId, isNot(first.note.heartId));
  });

  test('only hearts for my island, each once, and nothing is earned', () async {
    final me = await visits.profile();
    expect((await visits.profile()).uid, me.uid, reason: 'the number stays');
    final before = await rewards();
    final code = encodeHeart(HeartNote(me.uid, 'ab' * 8, 'heart', 'noah'));
    await visits.receive(code);
    await expectLater(visits.receive(code), throwsA(isA<TourError>()));
    await expectLater(visits.receive(encodeHeart(HeartNote('ff' * 8, 'cd' * 8, 'heart', 'noah'))), throwsA(isA<TourError>()));
    expect((await visits.received()).length, 1);
    expect((await rewards()).toString(), before.toString());
    final next = await visits.renewUid();
    expect(next.uid, isNot(me.uid));
    await expectLater(visits.receive(encodeHeart(HeartNote(me.uid, 'ee' * 8, 'heart', 'noah'))), throwsA(isA<TourError>()));
  });

  test('twelve islands are kept; a thirteenth goes only in place of one that was chosen', () async {
    SavedIsland island(int i) => SavedIsland('$i'.padLeft(16, '0'), '島$i', 'code$i');
    for (var i = 0; i < kMaxSavedIslands; i++) {
      expect(await visits.keep(island(i)), isTrue);
    }
    expect(await visits.keep(island(99)), isFalse);
    expect(await visits.keep(island(99), replacing: 'nothing'), isFalse);
    expect((await visits.saved()).length, kMaxSavedIslands);
    expect(await visits.keep(island(99), replacing: island(3).uid), isTrue);
    final uids = (await visits.saved()).map((i) => i.uid).toSet();
    expect((uids.length, uids.contains(island(3).uid), uids.contains(island(99).uid)), (kMaxSavedIslands, false, true));
    await visits.touch(island(50)); // not kept: stays that way
    expect((await visits.saved()).length, kMaxSavedIslands);
  });
}
