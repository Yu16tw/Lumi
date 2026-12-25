/// What a friend is up to and how it feels, worked out on the spot from the
/// hour and who is on duty. Nothing here is stored.
library;

import '../island/day_phase.dart';
import '../island/friend_brain.dart';
import 'economy/rules.dart';

/// Every friend is in exactly one of these.
enum FriendDuty {
  stationed('駐守'),
  walking('散步'),
  resting('休息');

  final String nameZh;
  const FriendDuty(this.nameZh);
}

/// Only calm or cheerful ones: a mood never changes what a friend produces and
/// never turns sad because nobody came by.
enum FriendMood {
  happy('很開心'),
  focused('正專心'),
  leisurely('很悠哉'),
  sleepy('有點想睡'),
  curious('好奇地看看');

  final String nameZh;
  const FriendMood(this.nameZh);
}

/// Whether [id] likes a nap at this [hour]. The weather is left out: this is
/// about the time of day only.
bool napsAt(String id, int hour) => friendRoutines[id]?[slotOf(phaseForHour(hour))]?.naps ?? false;

/// [onDuty]: minding a shop or at its post. That comes before a nap.
FriendDuty dutyOf(String id, {required int hour, required bool onDuty}) => onDuty
    ? FriendDuty.stationed
    : napsAt(id, hour)
        ? FriendDuty.resting
        : FriendDuty.walking;

/// [likesBuilding]: the shop it minds is its favourite place. [ownKind]: the
/// shop is of the kind it has a skill for.
FriendMood moodOf(String id, {required int hour, required bool onDuty, bool likesBuilding = false, bool ownKind = false}) {
  final lively = friendSpecs[id]?.bestHours.contains(hour) ?? false;
  if (!onDuty) {
    if (napsAt(id, hour)) return FriendMood.sleepy;
    return lively ? FriendMood.curious : FriendMood.leisurely;
  }
  if (!lively && (hour >= 22 || hour < 6)) return FriendMood.sleepy;
  if (likesBuilding) return FriendMood.happy;
  if (lively) return ownKind ? FriendMood.focused : FriendMood.happy;
  return hour < 12 ? FriendMood.curious : FriendMood.leisurely;
}
