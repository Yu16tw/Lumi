import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/moods.dart';
import '../core/services.dart';
import '../data.dart';
import 'study.dart';
import 'notice_ui.dart';

/// The little shelf on top of 星光手札: pick today's sticker, or leave it.
class MoodShelf extends StatefulWidget {
  const MoodShelf({super.key});

  @override
  State<MoodShelf> createState() => _MoodShelfState();
}

class _MoodShelfState extends State<MoodShelf> {
  bool _open = false;

  Future<void> _pick(Mood? m) async {
    final store = Services.store;
    cue(Cue.openSheet);
    await store.prefs.setMood(store.clock(), m?.id);
    if (mounted) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final today = Services.store.prefs.moodOn(Services.store.clock());
    final calm = MediaQuery.disableAnimationsOf(context);
    return Container(
      key: const Key('mood-shelf'),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: studyPaper(color: Wood.paper, edge: Wood.oak, inner: false, lift: 0.5),
      child: AnimatedSize(
        duration: Duration(milliseconds: calm ? 1 : 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            key: const Key('mood-toggle'),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              child: Row(children: [
                if (today != null) ...[CompanionFace(creature: today.friend, size: 42), const SizedBox(width: 10)],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(today == null ? '今日心情貼紙' : '今天：${today.label}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
                    Text(today?.reply ?? '想貼就貼，不貼也很好。',
                        style: const TextStyle(fontSize: 12.5, height: 1.4, color: Lumi.inkSoft)),
                  ]),
                ),
                Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Wood.walnut),
              ]),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in moods)
                  ChoiceChip(
                    key: Key('mood-${m.id}'),
                    avatar: CompanionFace(creature: m.friend, size: 24),
                    label: Text(m.label),
                    showCheckmark: false,
                    selected: today?.id == m.id,
                    onSelected: (_) => _pick(today?.id == m.id ? null : m),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}
