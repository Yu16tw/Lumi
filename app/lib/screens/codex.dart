import 'package:flutter/material.dart';

import '../core/ui_sfx.dart';
import '../data.dart';
import '../widgets/fx.dart';
import '../widgets/notice_ui.dart' show PillTabs;
import '../widgets/res_ui.dart' show friendColors;
import '../widgets/ui.dart';
import 'detail.dart';
import 'friend_story.dart';
import '../widgets/study.dart';

class CodexScreen extends StatefulWidget {
  const CodexScreen({super.key, this.tab = 0});
  final int tab;

  @override
  State<CodexScreen> createState() => _CodexScreenState();
}

class _CodexScreenState extends State<CodexScreen> {
  late int _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.lavender,
        child: Stack(children: [
          const AmbientMotes(count: 16, color: Colors.white),
          SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 20, 4),
                child: Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('毛球圖鑑',
                          style: Wood.pageTitle),
                      Text(_tab == 0 ? '雲上魔法學院的小居民' : '十位朋友，不急著一次認識',
                          style: Wood.pageSub),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: studyTile(Wood.paper),
                    child: Text(_tab == 0 ? '${creatures.length} / ${creatures.length}' : '${friendColors.length} 位',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.deepLavender)),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: PillTabs(
                    labels: const ['小居民', '朋友故事'],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i)),
              ),
              Expanded(
                child: _tab == 1
                    ? const FriendStoryList()
                    : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 14,
                    childAspectRatio: 0.72,
                  ),
                  itemCount: creatures.length,
                  itemBuilder: (context, i) => CodexCard(creature: creatures[i], index: i),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class RoundBack extends StatelessWidget {
  final VoidCallback onTap;
  final UiSound? sound;
  const RoundBack({super.key, required this.onTap, this.sound = UiSound.back});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Wood.paper.withValues(alpha: 0.85),
      shape: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
      elevation: 0,
      child: InkWell(
        customBorder: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
        // no system click on top of ours
        enableFeedback: false,
        onTap: uiTap(onTap, sound),
        child: const Padding(
          padding: EdgeInsets.all(10),
          child: Icon(Icons.arrow_back_rounded, color: Lumi.inkSoft),
        ),
      ),
    );
  }
}

class CodexCard extends StatelessWidget {
  final Creature creature;
  final int index;
  const CodexCard({super.key, required this.creature, required this.index});

  @override
  Widget build(BuildContext context) {
    final c = creature;
    return Pressable(
      onTap: () => Navigator.of(context).push(fadeRoute(DetailScreen(creature: c))),
      child: Container(
        // a plate in the catalogue: the picture mounted inside the frame
        decoration: studyPaper(),
        padding: const EdgeInsets.all(7),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(Wood.chip), border: Border.all(color: Wood.line)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Wood.chip),
                child: Hero(
                  tag: 'card-${c.id}',
                  child: Image.asset(c.card, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(7, 9, 7, 5),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('No.${(index + 1).toString().padLeft(2, '0')}',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.deep)),
                const Spacer(),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: c.main, shape: BoxShape.circle),
                ),
              ]),
              const SizedBox(height: 2),
              // the name is never cut: it shrinks to the card instead
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('${c.zh}  ${c.name}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Lumi.ink)),
              ),
              Text(c.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }
}
