import 'package:flutter/material.dart';

import '../core/island.dart';
import '../core/milestones.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../data.dart';
import '../widgets/notice_ui.dart';
import '../widgets/res_ui.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import '../widgets/study.dart';
import 'yearbook.dart';

const _icons = <String, (IconData, Color)>{
  'starlight': (Icons.auto_awesome_rounded, Color(0xFFE8B34A)),
  'zones': (Icons.cloud_rounded, Color(0xFF8A6242)),
  'buildings': (Icons.home_work_rounded, Color(0xFFB0705F)),
  'notices': (Icons.mark_email_read_rounded, Color(0xFF6CB394)),
  'orders': (Icons.assignment_turned_in_rounded, Color(0xFF6F869C)),
  'notes': (Icons.edit_note_rounded, Color(0xFFE39A6B)),
  'letters': (Icons.drafts_rounded, Color(0xFFD28BC6)),
  'games': (Icons.spa_rounded, Color(0xFF6FB7C9)),
};
const _badgeIcons = <String, IconData>{
  'letter': Icons.mail_rounded,
  'star': Icons.star_rounded,
  'sparkle': Icons.auto_awesome_rounded,
  'jar': Icons.wb_iridescent_rounded,
  'moon': Icons.nightlight_round,
  'water': Icons.water_drop_rounded,
  'heart': Icons.favorite_rounded,
  'pets': Icons.pets_rounded,
};

/// 學院成就牆: everything that has been gathered on the way. It counts what is
/// there and never mentions what is not.
class AchievementScreen extends StatefulWidget {
  const AchievementScreen({super.key});
  @override
  State<AchievementScreen> createState() => _AchievementScreenState();
}

class _AchievementScreenState extends State<AchievementScreen> {
  late final Future<Milestones> _data = Milestones.read(Services.store.db, friendIds: {for (final c in creatures) c.id}, catalogSize: kBuildingCount);

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SkyBackdrop(
          tint: Lumi.vanilla,
          child: SafeArea(
            child: FutureBuilder<Milestones>(
              future: _data,
              builder: (context, s) {
                final m = s.data;
                return ListView(key: const Key('achievements'), padding: const EdgeInsets.fromLTRB(14, 8, 14, 28), children: [
                  Row(children: [
                    RoundBack(onTap: () => Navigator.of(context).pop()),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('學院成就牆', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Lumi.ink)),
                        Text('一路收集到的，都在這裡', style: TextStyle(fontSize: 12, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  NoteCard(
                    key: const Key('open-yearbook'),
                    tint: Lumi.vanilla,
                    onTap: () => Navigator.of(context).push(fadeRoute(const YearbookScreen())),
                    child: const Row(children: [
                      Icon(Icons.auto_stories_rounded, color: Lumi.inkSoft),
                      SizedBox(width: 12),
                      Expanded(child: Text('雲島年鑑：這個月與上個月', style: TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink))),
                      Icon(Icons.chevron_right_rounded, color: Lumi.inkSoft),
                    ]),
                  ),
                  if (m == null)
                    Padding(
                      padding: const EdgeInsets.all(40),
                      child: Center(child: s.hasError ? const Text('成就牆正在整理，等一下再來看看') : const CircularProgressIndicator()),
                    )
                  else ...[
                    _hero(m),
                    const SectionTitle('里程碑'),
                    for (final g in goals) _goal(g, g.value(m)),
                    const SectionTitle('最常互動的毛球'),
                    _friends(m),
                    const SectionTitle('徽章'),
                    _badges(m),
                    const SizedBox(height: 14),
                    const HintBubble(text: '這裡只會越來越多，不會減少。照自己的步調來就好。'),
                  ],
                ]);
              },
            ),
          ),
        ),
      );

  Widget _hero(Milestones m) => Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFFFF1CF), Color(0xFFF1E2FB)]),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Wood.line, width: 3),
        ),
        child: Row(children: [
          const Icon(Icons.auto_awesome_rounded, size: 44, color: Color(0xFFE8B34A)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('累計星光', style: TextStyle(fontWeight: FontWeight.w700, color: Lumi.inkSoft, fontSize: 13)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${m.starlight}', key: const Key('total-starlight'), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Lumi.ink)),
              ),
              Text('學院 Lv.${m.level}・徽章 ${m.unlocked.length} 枚', style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
            ]),
          ),
        ]),
      );

  Widget _goal(Goal g, int v) {
    final (icon, color) = _icons[g.id]!;
    final n = g.reached(v), all = n == g.steps.length, next = g.next(v);
    // the two collections have a natural whole; the others just count up
    final whole = switch (g.id) { 'zones' => '$v / ${kLand.length}', 'buildings' => '$v / $kBuildingCount', _ => '$v ${g.unit}' };
    return Padding(
      key: Key('goal-${g.id}'),
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 12),
        child: Row(children: [
          CircleAvatar(radius: 20, backgroundColor: color.withValues(alpha: 0.18), child: Icon(icon, color: color, size: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text(g.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: Lumi.ink))),
                Text(whole, key: Key('value-${g.id}'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Lumi.ink)),
              ]),
              const SizedBox(height: 6),
              SoftBar(all ? 1 : v / next, height: 8, color: color),
              const SizedBox(height: 5),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 3, children: [
                for (var i = 0; i < g.steps.length; i++)
                  Icon(i < n ? Icons.star_rounded : Icons.star_outline_rounded, size: 17, color: i < n ? color : const Color(0xFFD5CADF)),
                const SizedBox(width: 4),
                Text(all ? '全部點亮了' : '下一顆星 $next ${g.unit}', style: const TextStyle(fontSize: 11.5, color: Lumi.inkSoft)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _friends(Milestones m) {
    if (m.friends.isEmpty) return const HintBubble(text: '摸摸毛球，或請牠陪你完成一件事，牠就會出現在這裡。');
    const crowns = [Color(0xFFF2C14E), Color(0xFFB9C4D6), Color(0xFFDDA77B)];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, f) in m.friends.take(3).indexed)
        Expanded(
          key: Key('top-${i + 1}'),
          child: Container(
            margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
            decoration: BoxDecoration(color: Wood.paper.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(6)),
            child: Column(children: [
              CompanionFace(creature: f.id, expression: 'love', size: 62),
              const SizedBox(height: 4),
              Text(creatureById(f.id).zh, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.favorite_rounded, size: 13, color: crowns[i]),
                const SizedBox(width: 3),
                Flexible(child: Text('友好 ${f.affinity}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Lumi.inkSoft))),
              ]),
            ]),
          ),
        ),
      for (var i = m.friends.length; i < 3; i++) const Spacer(),
    ]);
  }

  String _day(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.year}/${d.month}/${d.day}';
  }

  Widget _badges(Milestones m) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in achievementList)
          () {
            final at = m.unlocked[a.key];
            return Container(
              width: 158,
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              decoration: BoxDecoration(
                color: at != null ? const Color(0xFFFFF3D2) : Colors.white.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(children: [
                Icon(_badgeIcons[a.icon] ?? Icons.star_rounded, color: at != null ? const Color(0xFFE0A33E) : const Color(0xFFD5CADF), size: 26),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Lumi.ink)),
                    Text(at != null ? _day(at) : a.desc, style: const TextStyle(fontSize: 11, height: 1.35, color: Lumi.inkSoft)),
                  ]),
                ),
              ]),
            );
          }(),
      ]);
}
