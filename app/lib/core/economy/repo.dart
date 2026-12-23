import 'dart:convert';
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../island/day_phase.dart';
import '../festival.dart';
import '../island.dart';
import '../look.dart' show kSnowyName;
import '../theatre.dart';
import 'drops.dart';
import 'festival_repo.dart';
import 'first_loop.dart';
import 'rules.dart';
import 'surprises.dart';

/// Something the player still needs, with how much is missing.
class NotEnough implements Exception {
  final String what;
  final int missing;
  NotEnough(this.what, this.missing);
  @override
  String toString() => '$what還差 $missing';
}

class Order {
  final int id;
  final OrderKind kind;
  final String customer;
  final Map<String, int> wants;
  final int starlight, xp, createdAt;
  const Order(this.id, this.kind, this.customer, this.wants, this.starlight, this.xp, this.createdAt);

  factory Order.fromRow(Map<String, Object?> r) => Order(
    r['id'] as int,
    OrderKind.values.byName(r['kind'] as String),
    r['customer'] as String,
    (jsonDecode(r['wants_json'] as String) as Map).map((k, v) => MapEntry(k as String, (v as num).toInt())),
    r['starlight'] as int,
    r['xp'] as int,
    r['created_at'] as int,
  );

  bool canDeliver(Map<String, int> goods) => wants.entries.every((e) => (goods[e.key] ?? 0) >= e.value);
}

class Job {
  final int id;
  final String recipe;
  final int startedAt, readyAt;
  const Job(this.id, this.recipe, this.startedAt, this.readyAt);
  factory Job.fromRow(Map<String, Object?> r) =>
      Job(r['id'] as int, r['recipe_id'] as String, r['started_at'] as int, r['ready_at'] as int);
  bool ready(int now) => now >= readyAt;
}

class FoundItem {
  final int id, amount, x, y;
  final Res res;
  final bool rare;

  /// Who let it fall; null for what drifts in by itself.
  final String? friend;
  const FoundItem(this.id, this.res, this.amount, this.x, this.y, this.rare, [this.friend]);
  factory FoundItem.fromRow(Map<String, Object?> r) => FoundItem(
    r['id'] as int,
    Res.values.byName(r['res'] as String),
    r['amount'] as int,
    r['grid_x'] as int,
    r['grid_y'] as int,
    r['rare'] == 1,
    r['creature_id'] as String?,
  );
}

class GiftItem {
  final int id;
  final GiftKind kind;
  final String friend;
  final Bundle bundle;
  final int? event;
  const GiftItem(this.id, this.kind, this.friend, this.bundle, this.event);
  factory GiftItem.fromRow(Map<String, Object?> r) => GiftItem(
    r['id'] as int,
    GiftKind.values.byName(r['kind'] as String),
    r['creature_id'] as String,
    Bundle.fromJson(jsonDecode(r['bundle_json'] as String) as Map<String, dynamic>),
    r['event'] as int?,
  );
}

class LetterItem {
  final int id;
  final MailKind kind;
  final int? letter, orderId, openedAt;
  final Bundle bundle;
  final int arrivedAt;
  const LetterItem(this.id, this.kind, this.letter, this.orderId, this.bundle, this.arrivedAt, this.openedAt);
  factory LetterItem.fromRow(Map<String, Object?> r) => LetterItem(
    r['id'] as int,
    MailKind.values.byName(r['kind'] as String),
    r['letter'] as int?,
    r['order_id'] as int?,
    Bundle.fromJson(jsonDecode(r['bundle_json'] as String) as Map<String, dynamic>),
    r['arrived_at'] as int,
    r['opened_at'] as int?,
  );
  bool get isNew => openedAt == null;
}

class EconomySnapshot {
  final Bundle stock;
  final Map<String, int> goods;
  final int xp;
  final Crew crew;
  final List<Producer> buildings;
  final List<Job> jobs;
  final List<Order> orders;
  final List<FoundItem> finds;
  final List<GiftItem> gifts;
  final List<LetterItem> letters;
  final int boardDue;
  final IslandGround? ground;

  /// Festival recipes learned so far, and orders handed in per festival.
  final Set<String> learned;
  final Map<Festival, int> festivalDone;

  /// Where a new game stands in its first round of play.
  final FirstStep first;
  const EconomySnapshot(
    this.stock,
    this.goods,
    this.xp,
    this.crew,
    this.buildings,
    this.jobs,
    this.orders,
    this.finds,
    this.gifts,
    this.letters,
    this.boardDue, {
    this.ground,
    this.learned = const {},
    this.festivalDone = const {},
    this.first = FirstStep.none,
  });
  int get level => levelForXp(xp);
  int get newLetters => letters.where((l) => l.isNew).length;
}

class ArrivalReport {
  final int finds, gifts, letters;
  final bool newBoard;
  const ArrivalReport({this.finds = 0, this.gifts = 0, this.letters = 0, this.newBoard = false});
  bool get isEmpty => finds + gifts + letters == 0 && !newBoard;
}

/// All economy writes. Every public method is one transaction: either the whole
/// trade happens or nothing does. Materials can never go below zero (checked
/// here and by the table itself), and nothing is ever taken for being late.
class EconomyRepo {
  EconomyRepo(this.db, this.catalog, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final Database db;
  final BuildingCatalog catalog;
  final DateTime Function() clock;

  int get _now => clock().millisecondsSinceEpoch;
  int get _hour => clock().hour;

  // ---- small state
  Future<int> _get(DatabaseExecutor t, String key, [int or = 0]) async =>
      Sqflite.firstIntValue(await t.rawQuery('SELECT value FROM economy_state WHERE key = ?', [key])) ?? or;

  Future<void> _set(DatabaseExecutor t, String key, int value) =>
      t.insert('economy_state', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> _add(DatabaseExecutor t, Bundle b) async {
    await IslandRepo.earn(t, b[Res.starlight]);
    for (final r in const [Res.dew, Res.cloud, Res.shard]) {
      if (b[r] <= 0) continue;
      await t.execute('INSERT OR IGNORE INTO resources(key, amount) VALUES(?, 0)', [r.name]);
      await t.execute('UPDATE resources SET amount = amount + ? WHERE key = ?', [b[r], r.name]);
    }
  }

  Future<int> _stockOf(DatabaseExecutor t, Res r) async =>
      Sqflite.firstIntValue(await t.rawQuery('SELECT amount FROM resources WHERE key = ?', [r.name])) ?? 0;

  Future<void> _take(DatabaseExecutor t, Bundle b) async {
    for (final r in const [Res.dew, Res.cloud, Res.shard]) {
      if (b[r] <= 0) continue;
      final have = await _stockOf(t, r);
      if (have < b[r]) throw NotEnough(resNames[r]!, b[r] - have);
      await t.execute('UPDATE resources SET amount = amount - ? WHERE key = ?', [b[r], r.name]);
    }
  }

  Future<Crew> _crew(DatabaseExecutor t) async => Crew({
    for (final r in await t.query('stations'))
      if (friendSpecs.containsKey(r['creature_id'])) r['creature_id'] as String,
  });

  Future<List<Producer>> _buildings(DatabaseExecutor t) async {
    final ground = await IslandGround.load(t);
    return [
      for (final p in (await t.query('island_placements', orderBy: 'id')).map(Placement.fromRow))
        if (catalog[p.defId] case final d?)
          Producer(placementId: p.id, def: d, x: p.x, y: p.y, level: p.level, since: p.collectedAt ?? p.placedAt, byPath: touchesPath(ground, d, p.x, p.y)),
    ];
  }

  // ---- academy experience
  /// Starlight from real-life care counts too: every new stardust point since
  /// the last look becomes experience exactly once.
  Future<int> _syncXp(DatabaseExecutor t, [int extra = 0]) async {
    final dust = Sqflite.firstIntValue(await t.rawQuery('SELECT value FROM progress WHERE key = ?', ['stardust'])) ?? 0;
    final seen = await _get(t, 'xp_stardust');
    final int xp = await _get(t, 'xp') + math.max<int>(0, dust - seen) + math.max<int>(0, extra);
    if (dust > seen) await _set(t, 'xp_stardust', dust);
    await _set(t, 'xp', xp);
    return xp;
  }

  // ---- the first round of play
  Future<FirstStep> firstStep(DatabaseExecutor t) async => FirstStep.values[(await _get(t, kFirstLoopKey)).clamp(0, FirstStep.values.length - 1)];

  Future<void> _step(DatabaseExecutor t, FirstStep to) => _set(t, kFirstLoopKey, to.index);

  /// The house of the new player has been set down: the round is over.
  Future<void> firstPlaced() => db.transaction((t) async {
    if (await firstStep(t) == FirstStep.place) await _step(t, FirstStep.done);
  });

  // ---- reading
  Future<EconomySnapshot> load() => db.transaction((t) async {
    final xp = await _syncXp(t), first = await firstStep(t);
    final orders = (await t.query('academy_orders', where: 'delivered_at IS NULL', orderBy: "kind = 'urgent' DESC, id")).map(Order.fromRow).toList();
    if (first.beforeHandIn) {
      // the order of the guide on top, above anything a festival brought
      final i = orders.indexWhere((o) => o.customer == kFirstCustomer && o.wants.length == 1 && o.wants[kFirstRecipe] == 1);
      if (i > 0) orders.insert(0, orders.removeAt(i));
    }
    return EconomySnapshot(
      Bundle({
        Res.starlight: await IslandRepo.starlightOf(t),
        for (final r in const [Res.dew, Res.cloud, Res.shard]) r: await _stockOf(t, r),
      }),
      {for (final r in await t.query('goods')) r['recipe_id'] as String: r['amount'] as int},
      xp,
      await _crew(t),
      await _buildings(t),
      (await t.query('workshop_jobs', orderBy: 'ready_at, id')).map(Job.fromRow).toList(),
      orders,
      [
        for (final table in const ['island_finds', 'friend_drops']) ...(await t.query(table, orderBy: 'id')).map(FoundItem.fromRow),
      ],
      (await t.query('island_gifts', orderBy: 'id')).map(GiftItem.fromRow).toList(),
      (await t.query('letters', orderBy: 'arrived_at DESC, id DESC')).map(LetterItem.fromRow).toList(),
      await _get(t, 'board_due'),
      ground: await IslandGround.load(t),
      learned: await learnedFestivalRecipes(t),
      festivalDone: {for (final f in Festival.values) f: await festivalOrdersDone(t, f)},
      first: first,
    );
  });

  // ---- harvest
  Future<Bundle> _collect(DatabaseExecutor t, Iterable<int>? only) async {
    final all = await _buildings(t);
    final crew = await _crew(t);
    final now = _now, hour = _hour;
    var sum = Bundle.empty;
    var cycles = 0;
    for (final p in all) {
      if (only != null && !only.contains(p.placementId)) continue;
      final h = harvestOf(p, all, now, crew: crew, hour: hour);
      if (h.nextSince != p.since) {
        await t.update('island_placements', {'last_collected_at': h.nextSince}, where: 'id = ?', whereArgs: [p.placementId]);
      }
      sum += h.bundle;
      cycles += math.min(1, h.cycles);
    }
    await _add(t, sum);
    await _syncXp(t, cycles);
    return sum;
  }

  Future<Bundle> collect(int placementId) => db.transaction((t) async => _harvested(t, await _collect(t, [placementId])));

  Future<Bundle> _harvested(DatabaseExecutor t, Bundle got) async {
    if (!got.isEmpty && await firstStep(t) == FirstStep.harvest) await _step(t, FirstStep.craft);
    return got;
  }

  /// 一鍵收成魔法陣, from academy level 5.
  Future<Bundle> collectAll() => db.transaction((t) async {
    if (levelForXp(await _syncXp(t)) < kHarvestCircleLevel) throw IslandError('學院 Lv.$kHarvestCircleLevel 就會學會一鍵收成魔法陣');
    return _harvested(t, await _collect(t, null));
  });

  /// Level up a building. What was ready is harvested first, so an upgrade can
  /// never swallow anything.
  Future<int> upgrade(int placementId) => db.transaction((t) async {
    final r = await t.query('island_placements', where: 'id = ?', whereArgs: [placementId]);
    if (r.isEmpty) throw IslandError('找不到這棟建築');
    final p = Placement.fromRow(r.first);
    final d = catalog[p.defId]!;
    final cost = upgradeCost(d, p.level, crew: await _crew(t), hour: _hour);
    if (cost == null) throw IslandError('已經是最高等級了');
    await _collect(t, [placementId]);
    await _take(t, Bundle({Res.shard: cost}));
    await t.update('island_placements', {'level': p.level + 1}, where: 'id = ?', whereArgs: [placementId]);
    await _syncXp(t, cost * 2);
    return p.level + 1;
  });

  // ---- friends at work
  /// Sends a friend to its post, or lets it stroll again. Friendship is not
  /// touched either way. What is ready is harvested first at the old bonus.
  Future<void> setWorking(String friend, bool working) => db.transaction((t) async {
    if (!friendSpecs.containsKey(friend)) throw IslandError('找不到這位朋友');
    await _collect(t, null);
    if (working) {
      await t.execute('INSERT OR IGNORE INTO stations(creature_id, since) VALUES(?, ?)', [friend, _now]);
    } else {
      await t.delete('stations', where: 'creature_id = ?', whereArgs: [friend]);
    }
  });

  // ---- workshop
  Future<void> craft(String recipeId) => db.transaction((t) async {
    final r = recipeById[recipeId];
    if (r == null) throw IslandError('找不到這個配方');
    final level = levelForXp(await _syncXp(t));
    if (r.level > level) throw IslandError('學院 Lv.${r.level} 會學到這個配方');
    final from = festivalOfRecipe(recipeId);
    if (from != null && !(await learnedFestivalRecipes(t)).contains(recipeId)) {
      throw IslandError(from == Festival.winter ? '打開「$kSnowyName」，就會學到這個配方' : '${from.nameZh}期間到空島走走，就會學到這個配方');
    }
    final busy = Sqflite.firstIntValue(await t.rawQuery('SELECT COUNT(*) FROM workshop_jobs')) ?? 0;
    if (busy >= workshopSlots(level)) throw IslandError('工坊的欄位都在忙，先收成品吧');
    await _take(t, r.cost);
    final now = _now, step = await firstStep(t);
    final first = recipeId == kFirstRecipe && (step == FirstStep.harvest || step == FirstStep.craft);
    await t.insert('workshop_jobs', {
      'recipe_id': recipeId,
      'started_at': now,
      'ready_at': now + (first ? kFirstCraftMs : r.craftMs(crew: await _crew(t), hour: _hour)),
    });
    if (first) await _step(t, FirstStep.making);
  });

  /// Picks up every finished piece. Finished pieces wait as long as they must.
  Future<Map<String, int>> finishJobs() => db.transaction((t) async {
    final now = _now;
    final out = <String, int>{};
    for (final j in (await t.query('workshop_jobs')).map(Job.fromRow)) {
      // a clock that was turned back must not freeze a job for days
      if (!j.ready(now) && now >= j.startedAt) continue;
      if (now < j.startedAt) {
        await t.update(
          'workshop_jobs',
          {'started_at': now, 'ready_at': now + (j.readyAt - j.startedAt)},
          where: 'id = ?',
          whereArgs: [j.id],
        );
        continue;
      }
      await t.delete('workshop_jobs', where: 'id = ?', whereArgs: [j.id]);
      out[j.recipe] = (out[j.recipe] ?? 0) + 1;
    }
    for (final e in out.entries) {
      await _addGoods(t, e.key, e.value);
    }
    if (out.containsKey(kFirstRecipe) && await firstStep(t) == FirstStep.making) await _step(t, FirstStep.deliver);
    if (out.isNotEmpty) await _syncXp(t, out.values.fold<int>(0, (a, b) => a + b) * 2);
    return out;
  });

  Future<void> _addGoods(DatabaseExecutor t, String id, int n) async {
    await t.execute('INSERT OR IGNORE INTO goods(recipe_id, amount) VALUES(?, 0)', [id]);
    await t.execute('UPDATE goods SET amount = amount + ? WHERE recipe_id = ?', [n, id]);
  }

  // ---- orders
  Future<int> _insertOrder(DatabaseExecutor t, OrderDraft o, int at) => t.insert('academy_orders', {
    'kind': o.kind.name,
    'customer': o.customer,
    'wants_json': jsonEncode(o.wants),
    'starlight': o.starlight,
    'xp': o.xp,
    'created_at': at, //
  });

  /// Hands in an order. Returns the starlight received.
  Future<int> deliver(int orderId) => db.transaction((t) async {
    final r = await t.query('academy_orders', where: 'id = ? AND delivered_at IS NULL', whereArgs: [orderId]);
    if (r.isEmpty) throw IslandError('這張訂單已經換新了');
    final o = Order.fromRow(r.first);
    for (final e in o.wants.entries) {
      final have = Sqflite.firstIntValue(await t.rawQuery('SELECT amount FROM goods WHERE recipe_id = ?', [e.key])) ?? 0;
      if (have < e.value) throw NotEnough(recipeById[e.key]?.nameZh ?? e.key, e.value - have);
      await t.execute('UPDATE goods SET amount = amount - ? WHERE recipe_id = ?', [e.value, e.key]);
    }
    final stars = (o.starlight * (1 + (await _crew(t)).bonus('doris', _hour))).round();
    await _add(t, Bundle({Res.starlight: stars}));
    await _syncXp(t, o.xp);
    if (o.kind == OrderKind.festival) await countFestivalOrder(t, o.wants, clock());
    await t.update('academy_orders', {'delivered_at': _now}, where: 'id = ?', whereArgs: [orderId]);
    if (o.wants.containsKey(kFirstRecipe) && (await firstStep(t)).beforeHandIn) await _step(t, FirstStep.place);
    return stars;
  });

  /// The snow look was switched on: what is newly learned, empty after the first time.
  Future<List<Recipe>> learnSnow() => db.transaction((t) => learnSnowRecipes(t, _now));

  // ---- surprises
  /// Lets everything arrive that is due: new order board, finds, gifts and mail.
  /// Safe to call as often as you like; one beat is only ever counted once.
  /// [snowy]: the snow look is on, so its two recipes are known as well.
  Future<ArrivalReport> arrive({Rhythm rhythm = Rhythm.standard, bool festivals = true, bool snowy = false}) => db.transaction((t) async {
    final now = _now, hour = _hour;
    final crew = await _crew(t);
    final level = levelForXp(await _syncXp(t));
    final seed = await _get(t, 'seed', 7);
    final cap = offlineCapMs(crew);
    var finds = 0, gifts = 0, letters = 0;

    Future<({int n, int next, int from})> beats(Beat b) async {
      final key = 'beat_${b.name}';
      final last = await _get(t, key, now);
      final r = beatsSince(last, now, beatMs(b, rhythm), cap);
      if (r.next != last) await _set(t, key, r.next);
      return (n: r.count, next: r.next, from: last);
    }

    // --- glowing finds, at most 16 lying around
    final f = await beats(Beat.find);
    if (f.n > 0) {
      final cells = await _openCells(t);
      var lying = Sqflite.firstIntValue(await t.rawQuery('SELECT COUNT(*) FROM island_finds')) ?? 0;
      for (var i = 0; i < f.n && cells.isNotEmpty; i++) {
        final rng = beatRandom(seed, Beat.find, f.from + i * beatMs(Beat.find, rhythm));
        for (final d in rollFinds(rng, crew: crew, hour: hour)) {
          if (lying >= kMaxFinds) break;
          final c = cells[rng.nextInt(cells.length)];
          await t.insert('island_finds', {
            'res': d.res.name, 'amount': d.amount, 'rare': d.rare ? 1 : 0, 'grid_x': c.x, 'grid_y': c.y, 'spawned_at': now, //
          });
          lying++;
          finds++;
        }
      }
    }

    // --- gifts and little events
    final g = await beats(Beat.gift);
    if (g.n > 0) {
      final fun = (await _buildings(t)).where((p) => p.role == Role.fun).length;
      var waiting = Sqflite.firstIntValue(await t.rawQuery('SELECT COUNT(*) FROM island_gifts')) ?? 0;
      for (var i = 0; i < g.n && waiting < kMaxGifts; i++) {
        final rng = beatRandom(seed, Beat.gift, g.from + i * beatMs(Beat.gift, rhythm));
        for (final x in rollGifts(rng, crew: crew, hour: hour, funBuildings: fun)) {
          await t.insert('island_gifts', {
            'kind': x.kind.name,
            'creature_id': x.friend,
            'bundle_json': jsonEncode(x.bundle.toJson()),
            'event': x.event,
            'arrived_at': now,
          });
          gifts++;
          waiting++;
        }
      }
    }

    // --- floating mailbox
    final m = await beats(Beat.mail);
    if (m.n > 0) {
      var unopened = Sqflite.firstIntValue(await t.rawQuery('SELECT COUNT(*) FROM letters WHERE opened_at IS NULL AND kind NOT IN (\'note\', \'bond\')')) ?? 0;
      for (var i = 0; i < m.n && unopened < kMaxLetters; i++) {
        final next = await _get(t, 'next_letter');
        final mail = rollMail(
          beatRandom(seed, Beat.mail, m.from + i * beatMs(Beat.mail, rhythm)),
          nextLetter: next,
          academyLevel: level,
          crew: crew,
          hour: hour,
        );
        if (mail.kind == MailKind.story) await _set(t, 'next_letter', next + 1);
        int? orderId;
        if (mail.order != null) {
          // a fourth special order takes the place of the oldest one
          final old = await t.query(
            'academy_orders',
            columns: ['id'],
            where: "delivered_at IS NULL AND kind = 'urgent'",
            orderBy: 'id DESC',
            limit: 5,
            offset: kMaxUrgent - 1,
          );
          for (final o in old) {
            await t.delete('academy_orders', where: 'id = ?', whereArgs: [o['id']]);
          }
          orderId = await _insertOrder(t, mail.order!, now);
        }
        await t.insert('letters', {
          'kind': mail.kind.name,
          'letter': mail.letter,
          'bundle_json': jsonEncode(mail.bundle.toJson()),
          'order_id': orderId,
          'arrived_at': now, //
        });
        unopened++;
        letters++;
      }
    }

    // --- a friend's note: rare, and never a pile of them
    await _dropNote(t, now, seed, hour);

    // --- a festival, if one is on: its recipes and special orders
    if (festivals) await visitFestival(t, clock(), math.Random(seed ^ now));
    if (snowy) await learnSnowRecipes(t, now);

    // --- order board: swaps what was not delivered, never charges for it
    final due = await _get(t, 'board_due');
    final fresh = now >= due || due - now > 3 * 3600000; // second case: the clock was set back
    if (fresh) {
      final rng = beatRandom(seed ^ 0x55, Beat.find, now);
      await t.delete('academy_orders', where: "delivered_at IS NULL AND kind = 'normal'");
      // a new player always finds the one order they can fill, at the top
      final guided = (await firstStep(t)).beforeHandIn;
      if (guided) {
        await _insertOrder(t, const OrderDraft(OrderKind.normal, kFirstCustomer, {kFirstRecipe: 1}, kFirstOrderStarlight, kFirstOrderXp), now);
      }
      for (var i = guided ? 1 : 0; i < orderSlots(level, crew: crew); i++) {
        await _insertOrder(t, draftOrder(rng, level, crew: crew, hour: hour), now);
      }
      await _set(t, 'board_due', now + nextBoardDelayMs(rng));
    }
    return ArrivalReport(finds: finds, gifts: gifts, letters: letters, newBoard: fresh);
  });

  Future<List<math.Point<int>>> _openCells(DatabaseExecutor t) async {
    final st = await t.query('island_state', columns: ['unlocked_zones_json'], where: 'id = ?', whereArgs: [1]);
    final open = {...(jsonDecode(st.first['unlocked_zones_json'] as String) as List).cast<String>()};
    final grid = IslandGrid(
      catalog: catalog,
      unlocked: open,
      ground: await IslandGround.load(t),
      placements: (await t.query('island_placements')).map(Placement.fromRow).toList(),
    );
    return [
      for (var y = 1; y < kGrid - 1; y++)
        for (var x = 1; x < kGrid - 1; x++)
          if (grid.standable(x, y)) math.Point(x, y),
    ];
  }

  // ---- what the friends let fall
  /// [at]: where the friends stand right now, as far as the island knows.
  Future<int> friendDrops({Map<String, math.Point<int>> at = const {}}) => db.transaction((t) async {
    final now = _now, seed = await _get(t, 'seed', 7);
    final lying = <String, int>{};
    final taken = <math.Point<int>>{};
    for (final r in await t.query('friend_drops', columns: ['creature_id', 'grid_x', 'grid_y'])) {
      lying.update(r['creature_id'] as String, (n) => n + 1, ifAbsent: () => 1);
      taken.add(math.Point(r['grid_x'] as int, r['grid_y'] as int));
    }
    List<math.Point<int>>? cells;
    Map<String, math.Point<int>>? known;
    var total = lying.values.fold(0, (a, b) => a + b), fell = 0;
    for (final id in friendSpecs.keys) {
      final key = 'drop_$id', due = await _get(t, key);
      final rng = math.Random((seed * 31 + due ~/ 1000) ^ id.hashCode ^ (due == 0 ? now ~/ 1000 : 0));
      final plan = planDrops(due: due, now: now, lying: lying[id] ?? 0, room: kDropsTotal - total, rng: rng);
      if (plan.nextAt != due) await _set(t, key, plan.nextAt);
      for (var i = 0; i < plan.fall; i++) {
        cells ??= await _openCells(t);
        if (cells.isEmpty) return fell;
        known ??= {
          for (final r in await t.query('creature_states')) r['creature_id'] as String: math.Point(r['grid_x'] as int, r['grid_y'] as int),
        };
        final home = at[id] ?? known[id] ?? cells[rng.nextInt(cells.length)];
        final c = _beside(home, cells, taken, rng);
        final d = rollDrop(id, rng);
        await t.insert('friend_drops', {'creature_id': id, 'res': d.res.name, 'amount': d.amount, 'grid_x': c.x, 'grid_y': c.y, 'dropped_at': now});
        taken.add(c);
        fell++;
        total++;
      }
    }
    return fell;
  });

  /// One of the nearest free cells, not under the feet and not on another drop.
  static math.Point<int> _beside(math.Point<int> home, List<math.Point<int>> cells, Set<math.Point<int>> taken, math.Random rng) {
    num far(math.Point<int> c) => (c.x - home.x) * (c.x - home.x) + (c.y - home.y) * (c.y - home.y);
    final near = [for (final c in cells) if (c != home && !taken.contains(c)) c]..sort((a, b) => far(a).compareTo(far(b)));
    if (near.isEmpty) return home;
    return near[rng.nextInt(math.min(5, near.length))];
  }

  /// Everything one friend is keeping, handed over at once.
  Future<Bundle> pickUpFrom(String friend) => db.transaction((t) async {
    var sum = Bundle.empty;
    for (final f in (await t.query('friend_drops', where: 'creature_id = ?', whereArgs: [friend])).map(FoundItem.fromRow)) {
      sum += Bundle({f.res: f.amount});
    }
    await t.delete('friend_drops', where: 'creature_id = ?', whereArgs: [friend]);
    await _add(t, sum);
    return sum;
  });

  /// 星光籃: every find and everything the friends are keeping, all or nothing.
  Future<Bundle> emptyBasket() => db.transaction((t) async {
    var sum = Bundle.empty;
    for (final table in const ['island_finds', 'friend_drops']) {
      for (final f in (await t.query(table)).map(FoundItem.fromRow)) {
        sum += Bundle({f.res: f.amount});
      }
      await t.delete(table);
    }
    await _add(t, sum);
    return sum;
  });

  Future<Bundle> pickUpDrop(int dropId) => db.transaction((t) async {
    final r = await t.query('friend_drops', where: 'id = ?', whereArgs: [dropId]);
    if (r.isEmpty) return Bundle.empty;
    final f = FoundItem.fromRow(r.first);
    await t.delete('friend_drops', where: 'id = ?', whereArgs: [dropId]);
    final b = Bundle({f.res: f.amount});
    await _add(t, b);
    return b;
  });

  // ---- direct exchange
  /// Turns finished things into starlight at once. All or nothing.
  Future<int> exchange(Map<String, int> pieces) => db.transaction((t) async {
    var stars = 0;
    for (final e in pieces.entries) {
      final r = recipeById[e.key];
      if (r == null || e.value <= 0) continue;
      final have = Sqflite.firstIntValue(await t.rawQuery('SELECT amount FROM goods WHERE recipe_id = ?', [e.key])) ?? 0;
      if (have < e.value) throw NotEnough(r.nameZh, e.value - have);
      await t.execute('UPDATE goods SET amount = amount - ? WHERE recipe_id = ?', [e.value, e.key]);
      stars += r.price * e.value;
    }
    if (stars == 0) return 0;
    // the candy was traded in instead: the guide goes back to making one
    if ((pieces[kFirstRecipe] ?? 0) > 0 && await firstStep(t) == FirstStep.deliver) {
      final left = Sqflite.firstIntValue(await t.rawQuery('SELECT amount FROM goods WHERE recipe_id = ?', [kFirstRecipe])) ?? 0;
      if (left == 0) await _step(t, FirstStep.craft);
    }
    await _add(t, Bundle({Res.starlight: stars}));
    await _syncXp(t, math.max(1, (effortOf(pieces) * 0.25).round()));
    return stars;
  });

  /// Picks up one find, or all of them when Chichiro gathers the stardust.
  Future<Bundle> pickUp(int findId) => db.transaction((t) async {
    final all = (await _crew(t)).has('chichiro');
    final rows = all ? await t.query('island_finds') : await t.query('island_finds', where: 'id = ?', whereArgs: [findId]);
    var sum = Bundle.empty;
    for (final f in rows.map(FoundItem.fromRow)) {
      sum += Bundle({f.res: f.amount});
      await t.delete('island_finds', where: 'id = ?', whereArgs: [f.id]);
    }
    await _add(t, sum);
    return sum;
  });

  Future<Bundle> openGift(int giftId) => db.transaction((t) async {
    final r = await t.query('island_gifts', where: 'id = ?', whereArgs: [giftId]);
    if (r.isEmpty) return Bundle.empty;
    final g = GiftItem.fromRow(r.first);
    await t.delete('island_gifts', where: 'id = ?', whereArgs: [giftId]);
    await _add(t, g.bundle);
    return g.bundle;
  });

  Future<void> _dropNote(DatabaseExecutor t, int now, int seed, int hour) async {
    var last = await _get(t, 'note_at');
    // the first one comes a little after moving in; a clock set back starts anew
    if (last == 0 || last > now) {
      last = now - kNoteGapMs + 3600000;
      await _set(t, 'note_at', last);
    }
    if (now - last < kNoteGapMs) return;
    if ((Sqflite.firstIntValue(await t.rawQuery("SELECT COUNT(*) FROM letters WHERE kind = 'note' AND opened_at IS NULL")) ?? 0) > 0) return;
    final rng = math.Random((seed ^ (now ~/ 1000)) & 0x3fffffff);
    final code = noteCode(noteFriends[rng.nextInt(noteFriends.length)], phaseForHour(hour), rng.nextInt(2));
    await t.insert('letters', {'kind': MailKind.note.name, 'letter': code, 'bundle_json': '{}', 'arrived_at': now});
    await _set(t, 'note_at', now);
  }

  /// Throws one note away; nothing but a note can be removed like this.
  Future<void> deleteNote(int letterId) => db.delete('letters', where: 'id = ? AND kind = ?', whereArgs: [letterId, MailKind.note.name]);

  /// Opens a letter (once); opened letters stay in the collection.
  Future<Bundle> openLetter(int letterId) => db.transaction((t) async {
    final r = await t.query('letters', where: 'id = ? AND opened_at IS NULL', whereArgs: [letterId]);
    if (r.isEmpty) return Bundle.empty;
    final l = LetterItem.fromRow(r.first);
    await t.update('letters', {'opened_at': _now}, where: 'id = ?', whereArgs: [letterId]);
    await _add(t, l.bundle);
    return l.bundle;
  });

  // ---- mini-games
  Future<({int plays, int best, int today})> minigameRecord(Minigame g) async {
    final r = await db.query('minigame_records', where: 'game = ?', whereArgs: [g.name]);
    if (r.isEmpty) return (plays: 0, best: 0, today: 0);
    return (plays: r.first['plays'] as int, best: r.first['best'] as int, today: r.first['day'] == _day ? r.first['day_plays'] as int : 0);
  }

  String get _day {
    final n = clock();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  /// Books a finished round. Ending early is a finished round as well.
  Future<({RoundReward reward, bool record})> finishMinigame(Minigame g, int score, int special) => db.transaction((t) async {
    final rows = await t.query('minigame_records', where: 'game = ?', whereArgs: [g.name]);
    final old = rows.isEmpty ? null : rows.first;
    final before = old != null && old['day'] == _day ? old['day_plays'] as int : 0;
    final best = old?['best'] as int? ?? 0;
    final reward = rewardFor(g, score, special, before);
    await t.insert('minigame_records', {
      'game': g.name,
      'plays': (old?['plays'] as int? ?? 0) + 1,
      'best': math.max(best, score),
      'day': _day,
      'day_plays': before + 1,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _add(t, reward.bundle);
    if (reward.petals > 0) await _addGoods(t, kPetal, reward.petals);
    await _syncXp(t, reward.big ? 4 : 1);
    return (reward: reward, record: score > best && best > 0);
  });

  /// Five moon petals for a few shards.
  Future<Bundle> tradePetals() => db.transaction((t) async {
    final have = Sqflite.firstIntValue(await t.rawQuery('SELECT amount FROM goods WHERE recipe_id = ?', [kPetal])) ?? 0;
    if (have < kPetalTrade) throw NotEnough('月光花瓣', kPetalTrade - have);
    await t.execute('UPDATE goods SET amount = amount - ? WHERE recipe_id = ?', [kPetalTrade, kPetal]);
    await _add(t, petalTrade);
    return petalTrade;
  });

  // ---- welcome
  Future<bool> get welcomeWaiting async => await _get(db, 'welcome_gift') == 0;

  /// The welcome gift of the academy, once per island, also when the guide is
  /// played again.
  Future<Bundle> claimWelcome() => db.transaction((t) async {
    if (await _get(t, 'welcome_gift') != 0) return Bundle.empty;
    await _set(t, 'welcome_gift', 1);
    await _add(t, welcomeGift);
    return welcomeGift;
  });

  /// Harvest inside a bigger transaction (switching the whole layout).
  Future<Bundle> harvestAllIn(DatabaseExecutor t) => _collect(t, null);

  /// When the next surprise is due; null when the waiting room is full.
  Future<({int at, Beat beat})?> nextSurprise({Rhythm rhythm = Rhythm.standard}) async => nextArrival(
    {for (final b in Beat.values) b: await _get(db, 'beat_${b.name}', _now)},
    _now,
    rhythm,
    capMs: offlineCapMs(await _crew(db)),
  );
}
