import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/bonds.dart';
import '../core/cues.dart';
import '../core/economy/rules.dart';
import '../core/island.dart';
import '../core/lore.dart';
import '../core/services.dart';
import '../data.dart';
import '../widgets/bond_ui.dart';
import '../widgets/fx.dart';
import '../widgets/notice_ui.dart';
import '../widgets/res_ui.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'friend_room.dart';
import 'island.dart' show kCatalogAsset;
import 'island_panels.dart' show BuildingThumb;
import '../widgets/study.dart';

/// Texts and buildings the story pages need, read once and kept.
class StoryBook {
  final Lore lore;
  final BuildingCatalog catalog;
  const StoryBook(this.lore, this.catalog);

  static StoryBook? _kept;
  static StoryBook? get kept => _kept;
  static Future<StoryBook> load() async {
    try {
      await BondBook.load();
    } catch (e) {
      debugPrint('bond book: $e'); // the pages open without the reward names
    }
    return _kept ??= StoryBook(await Lore.load(), BuildingCatalog.parse(await rootBundle.loadString(kCatalogAsset, cache: false)));
  }

  /// The three buildings a friend has its own lines for are its favourites.
  List<BuildingDef> favourites(String id) => [
        for (final b in lore.favouritesOf(id))
          if (catalog[b] != null) catalog[b]!,
      ];
}

int _bond(String id) => Services.store.bonds[id] ?? 0;

class _WithBook extends StatelessWidget {
  final Widget Function(BuildContext context, StoryBook book) builder;
  const _WithBook({required this.builder});

  @override
  Widget build(BuildContext context) => FutureBuilder<StoryBook>(
        initialData: StoryBook.kept,
        future: StoryBook.load(),
        builder: (c, s) => s.hasData ? builder(c, s.data!) : const SizedBox.shrink(),
      );
}

/// One friend: where it helps, what it loves, and its five stories.
class FriendStoryScreen extends StatefulWidget {
  final String id;
  const FriendStoryScreen({super.key, required this.id});

  @override
  State<FriendStoryScreen> createState() => _FriendStoryScreenState();
}

class _FriendStoryScreenState extends State<FriendStoryScreen> {
  final _rng = Random();
  final _said = <String>[];
  String? _line;

  void _touch(Lore lore) {
    voiceCue(widget.id, 'pet');
    final l = lore.pick(lore.linesOf(widget.id, 'touch') + lore.linesOf(widget.id, 'time', periodOfHour(Services.store.clock().hour).name), _rng, _said);
    if (l == null) return;
    _said.add(l);
    if (_said.length > 3) _said.removeAt(0);
    setState(() => _line = l);
  }

  @override
  Widget build(BuildContext context) {
    final f = friendSpecs[widget.id]!;
    return Scaffold(
      body: SkyBackdrop(
        tint: Color.lerp(friendColors[f.id], Colors.white, 0.35)!,
        child: Stack(children: [
          const AmbientMotes(count: 14, color: Colors.white),
          SafeArea(
            child: _WithBook(
              builder: (context, book) => ListView(key: const Key('friend-story'), padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(f.nameZh, style: Wood.pageTitle),
                  ),
                  const Icon(Icons.favorite_rounded, color: Color(0xFFC0746A)),
                  Text(' ${_bond(f.id)}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Lumi.ink)),
                ]),
                const SizedBox(height: 10),
                Center(
                  child: GestureDetector(
                    key: const Key('friend-touch'),
                    onTap: () => _touch(book.lore),
                    child: FriendFace(f.id, size: 148),
                  ),
                ),
                const SizedBox(height: 10),
                Center(child: SpeechBubble(_line ?? '點我一下，跟你說句悄悄話')),
                const SizedBox(height: 14),
                Center(
                  child: OutlinedButton.icon(
                    key: const Key('open-room'),
                    icon: const Icon(Icons.bed_rounded, size: 18),
                    label: Text('去${f.nameZh}的小窩坐坐'),
                    onPressed: () => Navigator.of(context).push(fadeRoute(FriendRoomScreen(id: f.id))),
                  ),
                ),
                const SizedBox(height: 14),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('專長・${postNames[f.post]}', style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
                    const SizedBox(height: 4),
                    Text('${f.skill}。活躍時段：${hoursText(f)}', style: const TextStyle(fontSize: 13, height: 1.5, color: Lumi.inkSoft)),
                  ]),
                ),
                BondRewardsPanel(id: f.id, margin: const EdgeInsets.only(top: 14)),
                FriendLorePanel(id: f.id, margin: const EdgeInsets.only(top: 14)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Favourite buildings and the five stories of a friend. Shows nothing for a
/// creature without written stories.
class FriendLorePanel extends StatelessWidget {
  final String id;
  final EdgeInsets margin;
  const FriendLorePanel({super.key, required this.id, this.margin = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => _WithBook(
        builder: (context, book) {
          if (!book.lore.friends.contains(id)) return const SizedBox.shrink();
          final bond = _bond(id), col = friendColors[id] ?? Lumi.deepLavender;
          return Padding(
            padding: margin,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SoftCard(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('最喜歡的 3 種建築', style: TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
                  const SizedBox(height: 8),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final d in book.favourites(id))
                      Expanded(
                        key: Key('favourite-${d.id}'),
                        child: Column(children: [
                          BuildingThumb(d, 72),
                          const SizedBox(height: 4),
                          Text(d.nameZh,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12, height: 1.25, fontWeight: FontWeight.w700, color: Lumi.ink)),
                        ]),
                      ),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              const SectionTitle('背景故事'),
              const SizedBox(height: 8),
              for (final s in book.lore.storiesOf(id)) _story(s, bond, col),
            ]),
          );
        },
      );

  Widget _story(Story s, int bond, Color col) {
    final open = bond >= s.unlockAffinity;
    return Container(
      key: Key('story-${s.no}-${open ? 'open' : 'locked'}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      decoration: studyPaper(color: Wood.paper.withValues(alpha: open ? 0.9 : 0.55), edge: open ? Color.lerp(col, Wood.walnut, 0.45)! : Wood.line, lift: 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(open ? Icons.auto_stories_rounded : Icons.lock_rounded, size: 18, color: open ? deepen(col, 0.25) : Wood.offInk),
          const SizedBox(width: 7),
          Expanded(
            child: Text('${s.no}. ${open ? s.title : '還沒說的故事'}',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: open ? Lumi.ink : Lumi.inkSoft)),
          ),
          if (!open)
            Text('好感 $bond/${s.unlockAffinity}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Lumi.inkSoft)),
        ]),
        const SizedBox(height: 7),
        if (open)
          Text(s.text, style: const TextStyle(fontSize: 14, height: 1.7, color: Lumi.ink))
        else ...[
          SoftBar(bond / max(1, s.unlockAffinity), height: 6, color: col),
          const SizedBox(height: 5),
          const Text('多陪牠玩、多完成委託，牠就會慢慢告訴你', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        ],
      ]),
    );
  }
}
