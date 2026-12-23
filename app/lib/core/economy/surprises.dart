/// High-frequency surprises: finds every 30 minutes, gifts and little events
/// every hour, the floating mailbox every two hours. Pure logic; the repository
/// stores the results.
library;

import 'dart:math' as math;

import 'rules.dart';

/// 標準 (30 m / 1 h / 2 h) or 悠閒 (1 h / 2 h / 4 h). The relaxed rhythm only
/// slows things down: it draws from exactly the same content.
enum Rhythm { standard, relaxed }

const rhythmNames = <Rhythm, String>{Rhythm.standard: '標準（30 分／1 小時／2 小時）', Rhythm.relaxed: '悠閒（1 小時／2 小時／4 小時）'};

enum Beat { find, gift, mail }

int beatMs(Beat b, Rhythm r) =>
    switch (b) {
      Beat.find => 30,
      Beat.gift => 60,
      Beat.mail => 120,
    } *
    60000 *
    (r == Rhythm.relaxed ? 2 : 1);

/// At most this many finds lie around at once.
const kMaxFinds = 16;

/// Presents that wait to be unwrapped, and special orders kept open at once.
const kMaxGifts = 24;
const kMaxUrgent = 3;

/// Unopened letters wait here; the mailbox takes a rest when it is full.
const kMaxLetters = 8;

class BeatResult {
  /// How many beats have happened since the last visit (capped).
  final int count;

  /// Value to store as the new "last beat" time.
  final int next;
  const BeatResult(this.count, this.next);
}

/// Beats between [last] and [now], limited by the offline cap. A clock that was
/// turned back gives nothing and takes nothing.
BeatResult beatsSince(int last, int now, int every, int capMs) {
  if (now < last) return BeatResult(0, now);
  final waited = now - last;
  final n = math.min(waited, capMs) ~/ every;
  if (n == 0) return BeatResult(0, last);
  return BeatResult(n, waited > capMs ? now : last + n * every);
}

class Find {
  final Res res;
  final int amount;
  final bool rare;
  const Find(this.res, this.amount, {this.rare = false});
}

/// One 30-minute beat: one to three glowing finds.
List<Find> rollFinds(math.Random rng, {Crew crew = Crew.nobody, int hour = 12}) {
  final n = 1 + rng.nextInt(3);
  final rare = 0.04 * (1 + crew.bonus('chichiro', hour));
  return [
    for (var i = 0; i < n; i++)
      if (rng.nextDouble() < rare)
        const Find(Res.shard, 1, rare: true)
      else
        switch (rng.nextInt(3)) {
          0 => Find(Res.starlight, 3 + rng.nextInt(4)),
          1 => Find(Res.dew, 1 + rng.nextInt(2)),
          _ => Find(Res.cloud, 1 + rng.nextInt(2)),
        },
  ];
}

enum GiftKind { gift, event, jackpot }

class Gift {
  final GiftKind kind;
  final String friend;
  final Bundle bundle;

  /// Index into the little-event texts; null for plain gifts.
  final int? event;
  const Gift(this.kind, this.friend, this.bundle, {this.event});
}

const kEventTexts = 24;

/// One hourly beat: a present or a funny little scene with a friend.
/// [funBuildings] = placed creature-theme and whimsical buildings; each makes
/// a second present a little more likely (up to +20 %).
List<Gift> rollGifts(math.Random rng, {Crew crew = Crew.nobody, int hour = 12, int funBuildings = 0}) {
  final friends = friendSpecs.keys.toList();
  final fun = (math.min(0.20, funBuildings * 0.02) + 0.10) * (1 + crew.bonus('milulu', hour));
  final jackpot = 0.03 * (1 + crew.bonus('fiona', hour));
  final rare = 0.12 * (1 + crew.bonus('chichiro', hour));
  Gift one() {
    final who = friends[rng.nextInt(friends.length)];
    if (rng.nextDouble() < jackpot) {
      return Gift(GiftKind.jackpot, who, Bundle({Res.starlight: 60 + rng.nextInt(41), Res.shard: 3, Res.dew: 5, Res.cloud: 5}));
    }
    final b = Bundle({
      Res.starlight: 5 + rng.nextInt(8),
      if (rng.nextBool()) Res.dew: 1 + rng.nextInt(3) else Res.cloud: 1 + rng.nextInt(3),
      if (rng.nextDouble() < rare) Res.shard: 1,
    });
    return rng.nextDouble() < 0.45 ? Gift(GiftKind.event, who, b, event: rng.nextInt(kEventTexts)) : Gift(GiftKind.gift, who, b);
  }

  return [one(), if (rng.nextDouble() < fun) one()];
}

/// [note]: a friend's few lines; see core/theatre.dart.
enum MailKind { story, parcel, urgent, note, bond }

class Mail {
  final MailKind kind;

  /// Story letters go through all [kLetterCount] in order before repeating.
  final int? letter;
  final Bundle bundle;
  final OrderDraft? order;
  const Mail(this.kind, {this.letter, this.bundle = Bundle.empty, this.order});
}

const kLetterCount = 50;

/// One two-hour beat: a story letter, a parcel or a well-paid special order.
Mail rollMail(math.Random rng, {required int nextLetter, required int academyLevel, Crew crew = Crew.nobody, int hour = 12}) {
  final roll = rng.nextDouble();
  if (roll < 0.50) {
    return Mail(MailKind.story, letter: nextLetter % kLetterCount, bundle: Bundle({Res.starlight: 10 + rng.nextInt(11)}));
  }
  if (roll < 0.78) {
    return Mail(
      MailKind.parcel,
      bundle: Bundle({
        Res.starlight: 15 + rng.nextInt(16),
        Res.dew: 2 + rng.nextInt(3),
        Res.cloud: 2 + rng.nextInt(3),
        if (rng.nextDouble() < 0.35) Res.shard: 1,
      }),
    );
  }
  return Mail(
    MailKind.urgent,
    order: draftOrder(rng, academyLevel, kind: OrderKind.urgent, crew: crew, hour: hour),
  );
}

/// Same beat -> same surprise, however often the app is opened or killed. (Not
/// Object.hash: that one changes with every start of the app.)
math.Random beatRandom(int seed, Beat b, int beatTime) {
  var h = 17;
  for (final v in [seed, b.index, beatTime ~/ 60000]) {
    h = (h * 31 + (v & 0xffffff) * 7919 + ((v >> 24) & 0xffffff) * 104729) & 0x3fffffff;
  }
  return math.Random(h);
}

/// Next moment something new can arrive; used for the optional quiet notice.
({int at, Beat beat})? nextArrival(Map<Beat, int> last, int now, Rhythm rhythm, {int capMs = 6 * 3600000}) {
  ({int at, Beat beat})? best;
  for (final e in last.entries) {
    final every = beatMs(e.key, rhythm);
    final since = math.min(e.value, now);
    final at = since + ((now - since) ~/ every + 1) * every;
    if (at - since > capMs) continue;
    if (best == null || at < best.at) best = (at: at, beat: e.key);
  }
  return best;
}
