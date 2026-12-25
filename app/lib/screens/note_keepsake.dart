import 'package:flutter/material.dart';

import '../core/moods.dart';
import '../core/notes.dart';
import '../core/services.dart';
import '../data.dart';
import '../widgets/study.dart';
import '../widgets/notice_ui.dart';
import 'codex.dart' show RoundBack;

/// One note as a little wooden-framed card to keep or to screenshot. Tapping the
/// wall around it hides the back button, so only the card is in the picture.
class NoteKeepsake extends StatefulWidget {
  final Note note;
  /// The note's own sticker; without one, the sticker of the day it was written.
  final Mood? mood;
  const NoteKeepsake({super.key, required this.note, this.mood});

  @override
  State<NoteKeepsake> createState() => _NoteKeepsakeState();
}

class _NoteKeepsakeState extends State<NoteKeepsake> {
  bool _bare = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.note;
    final written = n.createdAt > 0 ? DateTime.fromMillisecondsSinceEpoch(n.createdAt) : Services.store.clock();
    final calm = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: Wood.walnutDeep,
      body: GestureDetector(
        key: const Key('keepsake-wall'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _bare = !_bare),
        child: SafeArea(
          child: Column(children: [
            // keeps its room while hidden, so the card does not jump
            Visibility(
              visible: !_bare,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('點一下旁邊，只留下小卡，方便截圖。', style: TextStyle(fontSize: 12.5, color: Wood.paperDeep)),
                  ),
                ]),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: calm ? 1 : 0, end: 1),
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: child)),
                    child: KeepsakeCard(note: n, written: written, mood: widget.mood ?? Services.store.prefs.moodOn(written)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class KeepsakeCard extends StatelessWidget {
  final Note note;
  final DateTime written;
  final Mood? mood;
  const KeepsakeCard({super.key, required this.note, required this.written, this.mood});

  @override
  Widget build(BuildContext context) {
    final color = Color(noteColors[note.colorTag] ?? noteColors['cream']!);
    final body = note.content.trim();
    final friend = note.moodCreatureId;
    return Container(
      key: const Key('keepsake-card'),
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.all(12),
      decoration: studyPaper(color: Wood.oak, edge: Wood.walnut, cut: 16, lift: 2),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        decoration: studyPaper(color: Color.lerp(color, Wood.paper, 0.45)!, edge: Wood.line, cut: 10, lift: 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${written.year} 年 ${written.month} 月 ${written.day} 日・${noteCategories[note.category] ?? '靈感'}',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
          if (note.title.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(note.title.trim(),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Lumi.ink)),
          ],
          const SizedBox(height: 8),
          const Divider(),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(body, style: const TextStyle(fontSize: 15.5, height: 1.7, color: Lumi.ink)),
          ],
          const SizedBox(height: 18),
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, runSpacing: 10, children: [
            const Text('LUMI・星光手札', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Wood.walnut)),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
              if (mood != null) MoodStamp(mood!),
              if (friend != null) CompanionFace(creature: friend, size: 58),
            ]),
          ]),
        ]),
      ),
    );
  }
}

/// The sticker of a day: its friend and the word, a little askew.
class MoodStamp extends StatelessWidget {
  final Mood mood;
  const MoodStamp(this.mood, {super.key});

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: -0.05,
        child: Container(
          padding: const EdgeInsets.fromLTRB(5, 3, 10, 3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 5, offset: Offset(0, 2))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            CompanionFace(creature: mood.friend, size: 28),
            const SizedBox(width: 5),
            Text(mood.label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Lumi.ink)),
          ]),
        ),
      );
}
