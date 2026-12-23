/// 第一次循環: harvest, craft, hand in, place. Only a game that was just created
/// takes part; an island from before stays at [FirstStep.none] for good.
/// Kept in `economy_state`, so no table changes.
library;

/// Order matters: the values are stored as their index.
enum FirstStep { none, harvest, craft, making, deliver, place, done }

extension FirstStepX on FirstStep {
  bool get running => this != FirstStep.none && this != FirstStep.done;

  /// Before the cloud candy has been handed in.
  bool get beforeHandIn => index >= FirstStep.harvest.index && index <= FirstStep.deliver.index;
}

const kFirstLoopKey = 'first_loop';
const kFirstRecipe = 'cloud_candy';
const kFirstCustomer = 'lumia';

/// The very first cloud candy is done in ten seconds.
const kFirstCraftMs = 10000;
const kFirstOrderStarlight = 35, kFirstOrderXp = 10;
