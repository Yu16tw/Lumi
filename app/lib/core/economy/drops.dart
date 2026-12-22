/// Every five to eight minutes each friend lets something glowing fall beside
/// it. Pure rules, no database: which thing, how much, and when the next one.
library;

import 'dart:math' as math;

import 'rules.dart';

const kDropMinMs = 5 * 60000, kDropMaxMs = 8 * 60000;

/// A friend rests after three that nobody has picked up; thirty on the island.
const kDropsPerFriend = 3, kDropsTotal = 30;

/// Yulian and Noah always let starlight fall. The others mostly bring what
/// their own place is known for, now and then something else.
const dropFavourite = <String, Res>{
  'yulian': Res.starlight,
  'noah': Res.starlight,
  // greenhouse and water
  'puffy': Res.dew,
  'lumia': Res.dew,
  'chichiro': Res.dew,
  // cloud houses and resting places
  'nimo': Res.cloud,
  'doris': Res.cloud,
  // stars, secret corners, academy
  'milulu': Res.shard,
  'vera': Res.shard,
  'fiona': Res.shard,
};

const _favourite = 62, _surprise = 14;

/// Never quite regular, so it never feels like a machine.
int nextDropDelayMs(math.Random rng) => kDropMinMs + rng.nextInt(kDropMaxMs - kDropMinMs + 1);

({Res res, int amount}) rollDrop(String friend, math.Random rng) {
  final fav = dropFavourite[friend] ?? Res.cloud;
  if (fav == Res.starlight) return (res: Res.starlight, amount: 3 + rng.nextInt(6));
  final k = rng.nextInt(100);
  if (k >= 100 - _surprise) return (res: Res.starlight, amount: 2 + rng.nextInt(3));
  final others = [Res.dew, Res.cloud, Res.shard]..remove(fav);
  final res = k < _favourite ? fav : others[rng.nextInt(2)];
  return (res: res, amount: res == Res.shard ? 1 : 1 + rng.nextInt(3));
}

/// What one friend has to do now.
class DropPlan {
  /// How many fall, and when the next one is due.
  final int fall, nextAt;
  const DropPlan(this.fall, this.nextAt);
}

/// [due]: when the next one is due, 0 = never planned. [lying]: this friend's
/// drops still on the ground. After a long absence everything is caught up at
/// once, but never beyond the three, and nothing piles up in the background.
DropPlan planDrops({required int due, required int now, required int lying, required int room, required math.Random rng}) {
  if (due <= 0 || due - now > kDropMaxMs) return DropPlan(0, now + nextDropDelayMs(rng)); // first time, or the clock was set back
  if (now < due) return DropPlan(0, due);
  var fall = 0, at = due;
  while (at <= now && lying + fall < kDropsPerFriend && fall < room) {
    fall++;
    at += nextDropDelayMs(rng);
  }
  return DropPlan(fall, at <= now ? now + nextDropDelayMs(rng) : at);
}
