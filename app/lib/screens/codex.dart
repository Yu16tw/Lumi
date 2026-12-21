import 'package:flutter/material.dart';

import '../data.dart';
import '../widgets/fx.dart';
import '../widgets/ui.dart';
import 'detail.dart';

class CodexScreen extends StatelessWidget {
  const CodexScreen({super.key});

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
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('毛球圖鑑',
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Lumi.ink, letterSpacing: 2)),
                      Text('雲上魔法學院的六位小居民',
                          style: TextStyle(fontSize: 13, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text('${creatures.length} / ${creatures.length}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.deepLavender)),
                  ),
                ]),
              ),
              Expanded(
                child: GridView.builder(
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
      color: Colors.white.withValues(alpha: 0.85),
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        customBorder: const CircleBorder(),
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
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white, width: 3),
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
