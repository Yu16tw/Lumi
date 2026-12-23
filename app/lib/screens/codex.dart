import 'package:flutter/material.dart';

import '../core/cues.dart';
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
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Lumi.ink, letterSpacing: 2)),
                      Text(_tab == 0 ? '雲上魔法學院的小居民' : '十位朋友，不急著一次認識',
                          style: const TextStyle(fontSize: 13, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Wood.paper.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(6),
                    ),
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
                    onChanged: (i) {
                      cue(Cue.toggle);
                      setState(() => _tab = i);
                    }),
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
  const RoundBack({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Wood.paper.withValues(alpha: 0.85),
      shape: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
      elevation: 0,
      child: InkWell(
        customBorder: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
        onTap: onTap,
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
    return GestureDetector(
      onTap: () => Navigator.of(context).push(fadeRoute(DetailScreen(creature: c))),
      child: Container(
        decoration: BoxDecoration(
          color: Wood.paper,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Wood.line, width: 3),
          boxShadow: [BoxShadow(color: c.deep.withValues(alpha: 0.25), blurRadius: 16, offset: const Offset(0, 8))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Hero(
              tag: 'card-${c.id}',
              child: Image.asset(c.card, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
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
              Text('${c.zh}  ${c.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Lumi.ink)),
              Text(c.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }
}
