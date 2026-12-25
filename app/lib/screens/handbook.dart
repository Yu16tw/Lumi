import 'package:flutter/material.dart';

import '../widgets/study.dart';
import '../core/bonds.dart';
import '../core/cozy/items.dart';
import '../core/cozy/wishes.dart' show kWishAffinity;
import '../core/star_fishing.dart' show kBasketSize;
import '../island/friend_brain.dart';
import '../core/cues.dart';
import '../core/economy/drops.dart';
import '../core/festival.dart';
import '../core/economy/rules.dart';
import '../core/flavor.dart';
import '../core/economy/surprises.dart';
import '../core/island.dart';
import '../core/look.dart' show kSnowyName;
import '../core/store.dart' show kStardustPerDone;
import '../core/themes.dart';
import '../data.dart';
import '../island/day_phase.dart';
import '../island/roaming.dart';
import '../widgets/res_ui.dart';
import '../widgets/ui.dart';
import 'atlas.dart';
import 'codex.dart' show RoundBack;
import 'friend_room.dart';
import 'friend_story.dart';
import 'island_panels.dart' show BuildingThumb;
import 'market.dart';

/// 《學院手冊》: a story book that explains the whole game. Every number in it is
/// read from the rules and the catalog the game itself plays with, so a change
/// of balance changes the book too.
class HandbookScreen extends StatefulWidget {
  const HandbookScreen({super.key, this.book, this.chapter = 0});

  /// Texts and buildings; loaded from the app when not given.
  final StoryBook? book;

  /// 0 = contents, 1..6 = a chapter.
  final int chapter;

  @override
  State<HandbookScreen> createState() => _HandbookScreenState();
}

const handbookChapters = <String>['初登雲端學院', '十位夥伴圖鑑', '材料與魔法工坊', '百棟建築與十二主題', '大地、步道與景觀共鳴', '四季、天氣與訪友'];
const _numerals = ['一', '二', '三', '四', '五', '六'];

/// One leaf of the book.
class HandbookPage {
  /// 0 = contents, 1..6.
  final int chapter;
  final String title;
  final Widget Function(BuildContext context) build;
  const HandbookPage(this.chapter, this.title, this.build);
}

class _HandbookScreenState extends State<HandbookScreen> {
  List<HandbookPage> _pages = const [];
  PageController? _turner;
  int _at = 0;

  @override
  void initState() {
    super.initState();
    if (widget.book != null) {
      _open(widget.book!);
    } else {
      StoryBook.load().then((b) {
        if (mounted) setState(() => _open(b));
      });
    }
  }

  void _open(StoryBook b) {
    _pages = handbookPages(b, _goTo);
    _at = _firstOf(widget.chapter);
    _turner = PageController(initialPage: _at);
  }

  int _firstOf(int chapter) {
    final i = _pages.indexWhere((p) => p.chapter == chapter);
    return i < 0 ? 0 : i;
  }

  /// A bookmark sounds like a ribbon; turning a page, by button or swipe, like paper.
  void _goTo(int chapter) {
    final page = _firstOf(chapter);
    if (page == _at) return;
    cue(Cue.bookmark);
    _jumping = true;
    _turnTo(page);
  }

  bool _jumping = false;

  void _turnTo(int page) {
    if (_turner == null || page < 0 || page >= _pages.length) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (MediaQuery.disableAnimationsOf(context) || (page - _at).abs() > 1) {
      _turner!.jumpToPage(page);
    } else {
      _turner!.animateToPage(page, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _turner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _pages.isEmpty ? null : _pages[_at];
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.lavender,
        child: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(children: [
                RoundBack(onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('學院手冊',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Wood.pageTitle),
                ),
                IconButton(
                  key: const Key('handbook-atlas'),
                  tooltip: '雲海圖鑑',
                  icon: const Icon(Icons.public_rounded, color: Lumi.ink),
                  onPressed: () => AtlasScreen.open(context, catalog: widget.book?.catalog),
                ),
                IconButton(
                  key: const Key('handbook-toc'),
                  tooltip: '目錄',
                  icon: const Icon(Icons.toc_rounded, color: Lumi.ink),
                  onPressed: () => _goTo(0),
                ),
              ]),
            ),
            if (page != null) ...[
              BookmarkTabs(
                labels: [for (var i = 0; i < handbookChapters.length; i++) '第${_numerals[i]}章'],
                selected: page.chapter - 1,
                onTap: (i) => _goTo(i + 1),
                keyOf: (i) => Key('handbook-tab-${i + 1}'),
              ),
              Expanded(
                child: PageView.builder(
                  key: const Key('handbook-pages'),
                  controller: _turner,
                  itemCount: _pages.length,
                  onPageChanged: (i) {
                    if (!_jumping) cue(Cue.page);
                    _jumping = false;
                    setState(() => _at = i);
                  },
                  itemBuilder: (context, i) => _Leaf(page: _pages[i]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                child: Row(children: [
                  IconButton(
                      key: const Key('handbook-prev'),
                      tooltip: '上一頁',
                      onPressed: _at == 0 ? null : () => _turnTo(_at - 1),
                      icon: const Icon(Icons.chevron_left_rounded)),
                  Expanded(
                    child: Text('第 ${_at + 1} 頁，共 ${_pages.length} 頁',
                        key: const Key('handbook-folio'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Lumi.inkSoft)),
                  ),
                  IconButton(
                      key: const Key('handbook-next'),
                      tooltip: '下一頁',
                      onPressed: _at == _pages.length - 1 ? null : () => _turnTo(_at + 1),
                      icon: const Icon(Icons.chevron_right_rounded)),
                ]),
              ),
            ] else
              const Expanded(child: Center(child: HintBubble(text: '正在翻開手冊…'))),
          ]),
        ),
      ),
    );
  }
}

class _Leaf extends StatelessWidget {
  const _Leaf({required this.page});
  final HandbookPage page;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
        child: SoftCard(book: true, padding: const EdgeInsets.all(4), child: Material(type: MaterialType.transparency, child: Builder(builder: page.build))),
      );
}

// ------------------------------------------------------------------ pieces

const _body = TextStyle(fontSize: 14, height: 1.6, color: Lumi.ink);
const _soft = TextStyle(fontSize: 12.5, height: 1.5, color: Lumi.inkSoft);

Widget _sheet(String title, List<Widget> children, {String? kicker}) => ListView(
      key: PageStorageKey(title),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
      children: [
        if (kicker != null) Text(kicker, style: _soft),
        Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Lumi.ink)),
        const Divider(height: 18),
        ...children,
      ],
    );

Widget _p(String text) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(text, style: _body));
Widget _note(String text) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(text, style: _soft));
Widget _h(String text) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Lumi.ink)));

/// A term and what it means, one below the other on narrow screens too.
Widget _row(String name, String text, {Widget? leading, Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (leading != null) ...[leading, const SizedBox(width: 10)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Lumi.ink)),
            Text(text, style: _soft),
          ]),
        ),
      ]),
    );

String _percent(double v) => '${(v * 100).round()}%';
String _minutes(int ms) => '${(ms / 60000).round()} 分';
String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

// ------------------------------------------------------------------ the book

List<HandbookPage> handbookPages(StoryBook book, void Function(int chapter) goTo) => [
      HandbookPage(
          0,
          '目錄',
          (context) => _sheet('給新同學的一封信', [
                _p('歡迎來到雲上的魔法學院。這本手冊不趕時間，好奇什麼，再翻到哪一章就好。'),
                for (var i = 0; i < handbookChapters.length; i++)
                  ListTile(
                    key: Key('handbook-toc-${i + 1}'),
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(backgroundColor: Lumi.lavender, child: Text(_numerals[i], style: const TextStyle(color: Lumi.ink))),
                    title: Text(handbookChapters[i], style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => goTo(i + 1),
                  ),
                const Divider(height: 12),
                ListTile(
                  key: const Key('handbook-toc-atlas'),
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: Lumi.lavender, child: Icon(Icons.public_rounded, color: Lumi.ink)),
                  title: const Text('雲海圖鑑', style: TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
                  subtitle: const Text('每一區的風土小故事', style: _soft),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => AtlasScreen.open(context, catalog: book.catalog),
                ),
              ])),
      ..._chapter1(),
      ..._chapter2(book),
      ..._chapter3(book.catalog),
      HandbookPage(4, handbookChapters[3], (_) => BuildingIndex(catalog: book.catalog)),
      ..._chapter5(),
      ..._chapter6(),
    ];

List<HandbookPage> _chapter1() => [
      HandbookPage(
          1,
          '星光與委託',
          (_) => _sheet('星光是怎麼來的', kicker: '第一章｜初登雲端學院', [
                _p('在星光委託所寫下想被提醒的事。時間到了，信會輕輕敲門；完成一件，就收到 $kStardustPerDone 星光。'),
                _p('這裡沒有連續簽到，沒有逾期扣分，也沒有體力條。忘記了沒關係，星光只會變多，不會因為你休息而不見。'),
                _h('星光還可以從哪裡來'),
                _row('空島上的建築', '觀星與學院類建築，收成時會帶回星光。'),
                _row('工坊與訂單', '把做好的小禮物直接兌換，或交給訂單板（第三章）。'),
                _row('朋友和驚喜', '夥伴幫你保管的光點、星光籃裡的發現、小遊戲。'),
              ])),
      HandbookPage(1, '收成', (_) {
        final levels = [for (var l = 2; l <= kAcademyMax; l++) if (unlocksAt(l).isNotEmpty) l];
        return _sheet('收成與一鍵收成', kicker: '第一章｜初登雲端學院', [
          _p('建築會自己慢慢忙。上面冒出小泡泡，就是做好了，點一下泡泡收下來；點建築本身，可以看看它的近況。'),
          _p('學院 Lv.$kHarvestCircleLevel 會學會「一鍵收成魔法陣」，一次把整座島收好。'),
          _p('離開再久也不會壞掉：最多累積 ${offlineCapMs(Crew.nobody) ~/ 3600000} 小時'
              '（妮夢駐點時 ${offlineCapMs(const Crew({'nimo'})) ~/ 3600000} 小時），滿了就停在那裡等你。'),
          _h('學院等級（最高 Lv.$kAcademyMax）'),
          for (final l in levels) _row('Lv.$l', unlocksAt(l).join('、')),
        ]);
      }),
      HandbookPage(1, '開拓雲海', (_) {
        // what the n-th new piece of land costs, whichever it is
        final open = [...kLand.where((z) => zoneTier(z) == ZoneTier.open)];
        int cost(int more) => zoneCost(open.last, {...open.take(kFreeZones + more)});
        final last = kLand.length - kFreeZones - 1;
        return _sheet('解鎖大區', kicker: '第一章｜初登雲端學院', [
          _p('空島一共有 ${kLand.length} 個大區，每區 $kZoneCells×$kZoneCells 格。一開始有 $kFreeZones 區是你的，'
              '其他蓋著柔雲。點旁邊相鄰的雲區，用星光撥開它。'),
          _p('價格只看「已經開了幾區」，往哪個方向長都一樣。'),
          for (final n in {0, 4, 9, 14, last})
            if (n <= last) _row('新開的第 ${n + 1} 區', '${cost(n)} 星光'),
          _row('四處秘境', '晨霧林間、晨露秘境、星願高台、極光花園，各多 $kSecretExtra 星光，藏著最稀有的建築。'),
          _note('外圈的山川和飛瀑是風景，一開始就看得見，不佔格子，也不能蓋房子。'),
        ]);
      }),
    ];

List<HandbookPage> _chapter2(StoryBook book) => [
      HandbookPage(
          2,
          '十位夥伴',
          (_) => _sheet('十位夥伴', kicker: '第二章｜十位夥伴圖鑑', [
                _p('每位朋友都有一個喜歡的崗位。請牠駐點，牠會幫上一點忙；不請也沒關係，牠照樣在島上過得很好。'),
                _p('也可以點一棟建築，請一位夥伴來顧店。誰顧哪一棟都行，想換人或讓牠去散步，隨時都可以。有些夥伴特別喜歡某個地方。'),
                _p('朋友們照著自己的一天過日子：清晨、白天、黃昏、星空，下雨和起霧時又不一樣。島上沒有牠想去的地方也沒關係，牠會自己找地方散步。'),
                _p('好感慢慢累積，牠們會想給你看東西：${BondKind.values.map((k) => '${k.affinity} ${k.nameZh}').join('、')}。給了就是你的，不會收回。'),
                _p('往後翻，一頁住著一位。'),
                for (final f in friendSpecs.values) _row(f.nameZh, postNames[f.post]!, leading: FriendFace(f.id, size: 40)),
              ])),
      HandbookPage(
          2,
          '小窩與小願望',
          (_) => _sheet('小窩與小願望', kicker: '第二章｜十位夥伴圖鑑', [
                _h('迷你小窩'),
                _p('每位夥伴都有一間自己的小窩，從牠的故事頁走進去。點一下空位，就能擺上小擺飾；同一件擺飾只會在一個地方，擺進小窩就會從島上收起來。'),
                _p('從市集帶回來的樂譜，也可以在小窩裡點播。'),
                _h('溫柔小願望'),
                _p('有時候，朋友會帶著一個小願望來坐坐，頭旁邊會有一顆小愛心。點愛心，或到空島「更多」裡的「來坐坐的朋友」，就能聽聽牠想做什麼。'),
                _p('牠會一直等你，想先放著或換一個都可以。陪牠完成以後，好感 +$kWishAffinity，還會收到一張感謝明信片，收在漂浮信箱。'),
              ])),
      for (final f in friendSpecs.values) HandbookPage(2, f.nameZh, (context) => _friend(context, book, f)),
    ];

Widget _friend(BuildContext context, StoryBook book, FriendSpec f) {
  final c = creatures.firstWhere((c) => c.id == f.id);
  final habit = friendHabits[f.id]!;
  String series(DayPhase p) {
    final m = habit.at(p).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return m.map((e) => e.key.nameZh).join('、');
  }

  final fav = dropFavourite[f.id]!;
  final favourites = book.favourites(f.id);
  return _sheet(f.nameZh, kicker: '第二章｜${c.title}', [
    Center(child: FriendFace(f.id, size: 104)),
    const SizedBox(height: 10),
    _p(c.story),
    _row('個性', c.traits.join('、')),
    _row('喜歡', c.likes.join('、')),
    _row('崗位與專長', '${postNames[f.post]}：${f.skill}'),
    _row('最有精神的時段', '${hoursText(f)}（加成 ${_percent(f.best)}${f.best == f.normal ? '' : '，其他時間 ${_percent(f.normal)}'}）'),
    _row('掉落物', fav == Res.starlight ? '總是掉下${resNames[fav]}' : '多半是${resNames[fav]}，偶爾帶來別的'),
    _row('散步時愛去', '白天：${series(DayPhase.day)}\n黃昏：${series(DayPhase.dusk)}\n夜晚：${series(DayPhase.night)}'),
    _h('一天的作息'),
    for (final s in RoutineSlot.values) _row(s.nameZh, routineLabel(f.id, s)),
    _h('好感的紀念'),
    _row('小擺飾', '${BondBook.kept?.keepsakeName(f.id) ?? BondKind.keepsake.nameZh}（好感 ${BondKind.keepsake.affinity}）'),
    for (final k in BondKind.values.skip(1)) _row(k.nameZh, '好感 ${k.affinity}'),
    if (habit.ground.isNotEmpty) _row('喜歡的地面', habit.ground.map((t) => t.nameZh).join('、')),
    if (favourites.isNotEmpty) _row('最喜歡的建築', favourites.map((d) => d.nameZh).join('、')),
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        key: Key('handbook-story-${f.id}'),
        icon: const Icon(Icons.auto_stories_rounded, size: 18),
        label: Text('讀${f.nameZh}的故事'),
        onPressed: () => Navigator.of(context).push(fadeRoute(FriendStoryScreen(id: f.id))),
      ),
    ),
    const SizedBox(height: 6),
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        key: Key('handbook-room-${f.id}'),
        icon: const Icon(Icons.bed_rounded, size: 18),
        label: Text('去${f.nameZh}的小窩坐坐'),
        onPressed: () => Navigator.of(context).push(fadeRoute(FriendRoomScreen(id: f.id))),
      ),
    ),
  ]);
}

/// One building of a size, to ask the rules what it makes.
Rate _sample(String category, int side, int level) => rateOf(
    Producer(placementId: 0, def: BuildingDef(id: 'sample', nameZh: '', category: category, w: side, h: side), x: 0, y: 0, level: level, since: 0));

List<HandbookPage> _chapter3(BuildingCatalog catalog) => [
      HandbookPage(3, '四種資源', (_) {
        String categories(Role r) => {for (final d in catalog.defs) if (categoryRole[d.category] == r) d.categoryZh}.join('、');
        String yields(Role r) {
          final cat = categoryRole.entries.firstWhere((e) => e.value == r).key;
          String one(String size, int side) {
            final a = _sample(cat, side, 1), b = _sample(cat, side, kMaxLevel);
            return '$size：${_num(a.perCycle)} 個／${_minutes(a.cycleMs)}，Lv.$kMaxLevel ${_num(b.perCycle)} 個／${_minutes(b.cycleMs)}';
          }

          return '${one('小型', 1)}\n${one('中型', 2)}\n${one('大型', 3)}';
        }

        return _sheet('四大資源', kicker: '第三章｜材料與魔法工坊', [
          for (final (res, role) in const [(Res.dew, Role.dew), (Res.cloud, Role.cloud), (Res.shard, Role.shard)])
            _row(resNames[res]!, '來自：${categories(role)}\n${yields(role)}', leading: ResIcon(res, size: 26)),
          _row(resNames[Res.starlight]!, '完成提醒、碎片類建築的收成、兌換與訂單。', leading: const ResIcon(Res.starlight, size: 26)),
        ]);
      }),
      HandbookPage(
          3,
          '其他取得方式',
          (_) => _sheet('不靠建築也有收穫', kicker: '第三章｜材料與魔法工坊', [
                _row('夥伴幫忙保管',
                    '每 ${kDropMinMs ~/ 60000}–${kDropMaxMs ~/ 60000} 分鐘一次；每位最多保管 $kDropsPerFriend 份，全島最多 $kDropsTotal 份；點一下夥伴就全部領回。'),
                _row('星光籃裡的發現',
                    '每 ${beatMs(Beat.find, Rhythm.standard) ~/ 60000} 分鐘（悠閒節奏 ${beatMs(Beat.find, Rhythm.relaxed) ~/ 60000} 分鐘），最多留 $kMaxFinds 個。'),
                for (final g in Minigame.values)
                  _row(minigameNames[g]!, '每天前 $kBigRewards 回比較豐盛，之後想玩幾回都可以。'),
                _row('月之花瓣', '溫室小遊戲有機會帶回；$kPetalTrade 片可在工坊換 $petalTrade。'),
              ])),
      HandbookPage(3, '小市集與釣星星', (context) {
        final prices = [for (final i in cozyItems) if (i.kind == CozyKind.trinket) i.starlight]..sort();
        return _sheet('小市集與釣星星', kicker: '第三章｜材料與魔法工坊', [
          _h('雲海小市集'),
          _p('飛船停在岸邊，架上的東西一直都在，價格也不變。櫥窗每週換一批介紹，沒擺進櫥窗的照樣換得到。'),
          _p('可以用星光換，也可以用工坊的成品換；訂單要的會先幫你留著。擺飾每件 ${prices.first}–${prices.last} 星光。'),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('handbook-market'),
              icon: const Icon(Icons.storefront_rounded, size: 18),
              label: const Text('去市集看看'),
              onPressed: () => Navigator.of(context).push(fadeRoute(const MarketScreen())),
            ),
          ),
          const SizedBox(height: 10),
          _h(minigameNames[Minigame.starfishing]!),
          _p('把釣線垂進雲海，等星星亮起來。它會一直等你，什麼時候點都釣得到。一籃 $kBasketSize 顆，隨時可以帶著籃子裡的星星回家。'),
          _p('釣滿一籃，會漂來一只瓶子，裡面有一張小紙條；星星慢慢累積，雲海還會送來小擺飾。入口在空島的「更多」。'),
        ]);
      }),
      HandbookPage(
          3,
          '合成物',
          (_) => _sheet('工坊的 ${recipes.length} 種合成物', kicker: '第三章｜材料與魔法工坊', [
                for (final r in recipes)
                  _row(
                    r.nameZh,
                    '${recipeFlavor[r.id] ?? ''}\n'
                    '${r.cost}，${r.minutes} 分鐘${r.advanced ? '，學院 Lv.${r.level} 學會' : ''}\n'
                    '直接兌換 ${r.price} 星光，訂單約 ${(r.price * kOrderFactorMin).ceil()}–${(r.price * kOrderFactorMax).ceil()} 星光',
                    key: Key('handbook-recipe-${r.id}'),
                    leading: Image.asset(r.picture, width: 40, height: 40, errorBuilder: (_, _, _) => const Icon(Icons.redeem_rounded, size: 32)),
                  ),
              ])),
      HandbookPage(
          3,
          '直兌還是訂單',
          (_) => _sheet('直接兌換，還是交訂單', kicker: '第三章｜材料與魔法工坊', [
                _p('做好的東西有三種去處：現在就換星光、交給訂單、或先留著。'),
                _row('直接兌換', '立刻入帳，不用等。'),
                _row('一般訂單', '是直兌價的 $kOrderFactorMin–$kOrderFactorMax 倍。'),
                _row('特別急件', '再乘 $kUrgentFactorMin–$kUrgentFactorMax 倍，露米婭駐點時更多。'),
                _row('訂單板', '每 $kBoardMinutesMin–$kBoardMinutesMax 分鐘換一批。沒交的訂單只是換新，不扣任何東西。'),
              ])),
    ];

List<HandbookPage> _chapter5() => [
      HandbookPage(
          5,
          '大地與臺地',
          (_) => _sheet('大地與臺地', kicker: '第五章｜大地、步道與景觀共鳴', [
                for (final t in Terrain.values) _row(t.nameZh, t.hint),
                _h('臺地'),
                _p('每一格可以抬高一層，邊緣會長出石階與小瀑布。建築要站在同樣高度的格子上。'),
                _note('改地面不花星光，也可以隨時改回來。'),
              ])),
      HandbookPage(
          5,
          '十種步道',
          (_) => _sheet('${PathStyle.values.length} 種步道', kicker: '第五章｜大地、步道與景觀共鳴', [
                _p('款式買一次，之後想鋪多少都可以。'),
                for (final s in PathStyle.values)
                  _row(s.nameZh, [s.price == 0 ? '免費' : '${s.price} 星光', if (s.bridge) '可以過水', if (s.glows) '晚上發光'].join('，')),
              ])),
      HandbookPage(
          5,
          '景觀共鳴',
          (_) => _sheet('景觀共鳴', kicker: '第五章｜大地、步道與景觀共鳴', [
                _p('步道、燈飾、水景擺在建築 $kAuraRange 格內，產量會更好。'),
                const _AuraDiagram(),
                for (var l = 1; l <= auraByLevel.length; l++) _row('Lv.$l 的景觀', '+${_percent(auraByLevel[l - 1])}'),
                _row('門前的步道', '附近有 $kPathAuraCells 格以上步道，+${_percent(kPathAura)}。'),
                _row('上限', '同一棟最多 +${_percent(kAuraCap)}，所以不必為了數字把島塞滿。'),
                _row('薇拉', friendSpecs['vera']!.skill),
                _row('菲歐娜', friendSpecs['fiona']!.skill),
              ])),
      HandbookPage(
          5,
          '主題街區',
          (_) => _sheet('主題街區的天氣', kicker: '第五章｜大地、步道與景觀共鳴', [
                _p('$kDistrictCells×$kDistrictCells 格的範圍裡擺了 $kDistrictBuildings 棟以上同系列建築，'
                    '那一小塊就會有自己的天氣：冬季雪境會飄雪，春花野餐會飄花瓣。只在那附近，不會蓋住整座島。'),
                for (final s in ThemeSeries.values) _row(s.nameZh, '飄起${_moodNames[s.mood]}', leading: Icon(Icons.circle, size: 14, color: s.color)),
                _note('開啟「減少動態」時，這些飄落會停下來。'),
              ])),
    ];

List<HandbookPage> _chapter6() {
  String two(Festival f) => '${f.fromMonth}/${f.fromDay}～${f.toMonth}/${f.toDay}';
  return [
    HandbookPage(
        6,
        '四季小節慶',
        (_) => _sheet('四季小節慶', kicker: '第六章｜四季、天氣與訪友', [
              _p('一年裡有四個小節慶。日子到了，空島會自己換上佈置；沒遇到也沒關係，明年同一時候會再回來。'),
              for (final f in Festival.values) _row(f.nameZh, '每年 ${two(f)}', key: Key('handbook-festival-${f.name}')),
              _note('平常的日子，空中也會偶爾飄過一點當季的小東西。想先看看佈置，可以到「設定與收藏」的「季節與節慶」。'),
            ])),
    HandbookPage(
        6,
        '節慶合成與訂單',
        (_) => _sheet('限定合成與特別訂單', kicker: '第六章｜四季、天氣與訪友', [
              _p('節慶期間到空島走走，就學會當季的兩種配方。學會以後全年都能做。雪絨熱可可和雪燈，任何時候打開「$kSnowyName」也會學到。'),
              for (final r in festivalRecipes)
                _row(r.nameZh, '${recipeFlavor[r.id] ?? ''}\n${festivalOfRecipe(r.id)!.nameZh}・${r.cost}，${r.minutes} 分鐘，直接兌換 ${r.price} 星光', key: Key('handbook-festival-recipe-${r.id}')),
              _h('節慶訂單'),
              _p('同時最多 $kFestivalOrdersOpen 張；交完大約 ${kFestivalOrderGapMs ~/ 3600000} 小時後才有下一張。收到的訂單會一直留著，節慶結束後也能慢慢交。'),
              _h('紀念擺飾'),
              _p('同一個節慶累計交 $kSouvenirOrders 張就會得到，今年和明年的算在一起。'),
              for (final f in Festival.values) _row(f.nameZh, f.souvenirZh),
            ])),
  ];
}

const _moodNames = <Mood, String>{
  Mood.pages: '書頁',
  Mood.puffs: '小雲朵',
  Mood.petals: '花瓣',
  Mood.sunbeams: '陽光',
  Mood.leaves: '落葉',
  Mood.snow: '雪花',
  Mood.stars: '星星',
  Mood.fireflies: '螢火蟲',
  Mood.gears: '小齒輪',
  Mood.confetti: '彩紙',
  Mood.steam: '暖霧',
  Mood.ribbons: '緞帶',
};

/// A building, the cells that reach it, and nothing else.
class _AuraDiagram extends StatelessWidget {
  const _AuraDiagram();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Semantics(
          label: '示意圖：中間是建築，周圍 $kAuraRange 格內的景觀會共鳴',
          child: const Center(child: CustomPaint(size: Size(168, 168), painter: _AuraPainter())),
        ),
      );
}

class _AuraPainter extends CustomPainter {
  const _AuraPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const n = 2 + 2 * kAuraRange + 2; // a 2 x 2 house, its reach and a border
    final step = size.width / n;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final house = x >= n ~/ 2 - 1 && x <= n ~/ 2 && y >= n ~/ 2 - 1 && y <= n ~/ 2;
        final near = x >= 1 && x < n - 1 && y >= 1 && y < n - 1;
        canvas.drawRect(Rect.fromLTWH(x * step + 1, y * step + 1, step - 2, step - 2),
            Paint()..color = house ? const Color(0xFF9C7A5A) : (near ? const Color(0xFFD9EBDD) : const Color(0xFFF2E8D8)));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AuraPainter oldDelegate) => false;
}

/// Chapter four: all the buildings, to search and to filter by series.
class BuildingIndex extends StatefulWidget {
  const BuildingIndex({super.key, required this.catalog});
  final BuildingCatalog catalog;

  @override
  State<BuildingIndex> createState() => _BuildingIndexState();
}

class _BuildingIndexState extends State<BuildingIndex> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  ThemeSeries? _series;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<BuildingDef> get _found {
    final q = _search.text.trim();
    return [
      for (final d in widget.catalog.defs)
        if ((_series == null || d.series == _series!.id) &&
            (q.isEmpty || d.nameZh.contains(q) || d.categoryZh.contains(q) || ThemeSeries.of(d.series).nameZh.contains(q)))
          d,
    ];
  }

  String _about(BuildingDef d) {
    final role = categoryRole[d.category];
    final makes = switch (role) {
      Role.dew => '生產星露',
      Role.cloud => '生產雲絮',
      Role.shard => '生產魔法碎片和星光',
      Role.aura => '景觀共鳴：讓鄰居更好',
      _ => '趣味擺設',
    };
    final how = d.isZoneReward
        ? '解鎖「${zoneNames[d.unlockZone]}」後取得'
        : switch (bandOf(d.id, d.w)) {
            PriceBand.large => '${d.cost} 星光（多開拓一區後）',
            PriceBand.legend => '${d.cost} 星光（解鎖任一秘境後）',
            _ => '${d.cost} 星光',
          };
    return '${ThemeSeries.of(d.series).nameZh}・${d.categoryZh}・${d.w}×${d.h} 格\n$makes・$how';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final found = _found;
    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        sliver: SliverList.list(children: [
          const Text('第四章｜百棟建築與十二主題', style: _soft),
          Text('${widget.catalog.defs.length} 棟建築', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Lumi.ink)),
          const SizedBox(height: 8),
          TextField(
            key: const Key('handbook-search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search_rounded), hintText: '找名字、種類或系列'),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final s in <ThemeSeries?>[null, ...ThemeSeries.values])
              ChoiceChip(
                key: Key('handbook-series-${s?.id ?? 'all'}'),
                label: Text(s?.badge ?? '全部'),
                selected: _series == s,
                onSelected: (_) => setState(() => _series = s),
              ),
          ]),
          const SizedBox(height: 6),
          Text('找到 ${found.length} 棟', key: const Key('handbook-found'), style: _soft),
        ]),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
        sliver: SliverList.builder(
          itemCount: found.length,
          itemBuilder: (_, i) => _row(found[i].nameZh, '${buildingFlavor[found[i].id] ?? ''}\n${_about(found[i])}', leading: BuildingThumb(found[i], 52)),
        ),
      ),
    ]);
  }
}
