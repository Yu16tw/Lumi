/// The rules of 雲海釣星星. Pure Dart: let the line down, a star lights up after
/// a little while and then waits for as long as it takes. There is no clock to
/// beat, no touch that is too early or too late, and nothing to lose.
library;

import 'dart:math' as math;

/// Stars in a full basket.
const kBasketSize = 10;

/// A star lights up this many seconds after the line goes down.
const kStarWaitMin = 2.0, kStarWaitMax = 6.0;

/// Totals of stars ever caught at which the cloud sea hands over an ornament.
const kStarGifts = [20, 60, 120, 200];

/// Starlight instead, once every ornament of the market is at home.
const kStarGiftLight = 30;

enum FishingPhase { waiting, lit, full }

class FishingRound {
  FishingRound(this.rng) {
    _cast();
  }

  final math.Random rng;
  FishingPhase phase = FishingPhase.waiting;
  int caught = 0;
  double _wait = 0;

  /// Seconds the current star has been lit.
  double litFor = 0;

  bool get full => phase == FishingPhase.full;

  void _cast() {
    phase = FishingPhase.waiting;
    litFor = 0;
    _wait = kStarWaitMin + rng.nextDouble() * (kStarWaitMax - kStarWaitMin);
  }

  void update(double dt) {
    switch (phase) {
      case FishingPhase.waiting:
        _wait -= dt;
        if (_wait <= 0) phase = FishingPhase.lit;
      case FishingPhase.lit:
        litFor += dt;
      case FishingPhase.full:
        break;
    }
  }

  /// Takes the lit star and lets the line down again. False (and nothing
  /// happens) while no star is lit.
  bool pull() {
    if (phase != FishingPhase.lit) return false;
    if (++caught >= kBasketSize) {
      phase = FishingPhase.full;
    } else {
      _cast();
    }
    return true;
  }
}

/// The gift marks passed when the total grows from [before] to [after].
int starGiftsPassed(int before, int after) => kStarGifts.where((m) => before < m && m <= after).length;
