import 'package:flutter/material.dart';

import '../core/note_book.dart';
import '../core/notes.dart';
import 'note_editor.dart' show noteBook;
import 'notes.dart';
import '../core/island.dart';
import '../core/land.dart';
import '../core/services.dart';
import '../core/yearbook.dart';
import '../data.dart';
import '../widgets/notice_ui.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;

/// 雲島年鑑: this month and last month, told gently. No score, no comparison.
class YearbookScreen extends StatefulWidget {
  const YearbookScreen({super.key});

  @override
  State<YearbookScreen> createState() => _YearbookScreenState();
}

class _YearbookScreenState extends State<YearbookScreen> {
  int _back = 0; // 0 this month, 1 last month
  late Future<MonthPage> _page = _read();

  Future<MonthPage> _read() {
    final now = Services.store.clock();
    return MonthPage.read(Services.store.db, DateTime(now.year, now.month - _back), friendIds: {for (final c in creatures) c.id});
  }

  void _show(int back) => setState(() {
        _back = back;
        _page = _read();
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SkyBackdrop(
          tint: Lumi.vanilla,
          child: SafeArea(
            child: ListView(key: const Key('yearbook'), padding: const EdgeInsets.fromLTRB(14, 8, 14, 28), children: [
              Row(children: [
                RoundBack(onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('雲島年鑑', style: Wood.pageTitle),
                    Text('把這個月的小事收成一頁', style: TextStyle(fontSize: 12, color: Lumi.inkSoft, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                SoftChoice(key: const Key('yearbook-this'), label: '這個月', selected: _back == 0, onTap: () => _show(0)),
                SoftChoice(key: const Key('yearbook-last'), label: '上個月', selected: _back == 1, onTap: () => _show(1)),
              ]),
              const SizedBox(height: 10),
              FutureBuilder<MonthPage>(
                future: _page,
                builder: (context, s) {
                  final p = s.data;
                  if (s.hasError) return const HintBubble(text: '年鑑還在整理，等一下再翻翻看。');
                  if (p == null) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ..._leaf(p),
                    _Bookmarked(key: ValueKey(p.month), month: p.month),
                  ]);
                },
              ),
            ]),
          ),
        ),
      );

  List<Widget> _leaf(MonthPage p) {
    final friend = p.friend;
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        decoration: studyPaper(),
        child: Column(children: [
          Text('${p.month.year} 年 ${p.month.month} 月',
              key: const Key('yearbook-month'), style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.inkSoft)),
          const SizedBox(height: 8),
          Text('${p.done}',
              key: const Key('yearbook-done'), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: Lumi.ink)),
          Text(p.done == 0 ? '這一頁還留著白，之後的小事會寫在這裡。' : '封委託，好好地完成了',
              textAlign: TextAlign.center, style: const TextStyle(color: Lumi.ink, height: 1.5)),
        ]),
      ),
      const SectionTitle('最常陪著你的夥伴'),
      if (friend == null)
        const HintBubble(text: '完成一封委託，陪著你的那位夥伴就會出現在這一頁。')
      else
        SoftCard(
          child: Row(children: [
            CompanionFace(creature: friend, expression: 'love', size: 64),
            const SizedBox(width: 12),
            Expanded(
              child: Text('${creatureById(friend).zh}陪你完成了 ${p.friendDone} 件事。',
                  key: const Key('yearbook-friend'), style: const TextStyle(fontWeight: FontWeight.w700, color: Lumi.ink, height: 1.5)),
            ),
          ]),
        ),
      const SectionTitle('工坊與信箱'),
      _line(Icons.assignment_turned_in_rounded, '送出的訂單', '${p.orders} 張'),
      _line(Icons.card_giftcard_rounded, '跟著訂單出門的作品', '${p.pieces} 件'),
      _line(Icons.drafts_rounded, '拆開的信', '${p.letters} 封'),
      const SectionTitle('雲島現在的樣子'),
      _line(Icons.cloud_rounded, '已解鎖大區', '${p.zones} / ${kLand.length}'),
      _line(Icons.home_work_rounded, '收藏的建築', '${p.buildings} / $kBuildingCount'),
      _line(Icons.inventory_2_rounded, '倉庫裡的工坊作品', '${p.inStore} 件'),
    ];
  }

  Widget _line(IconData icon, String name, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SoftCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(children: [
            Icon(icon, color: Wood.walnut, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(name, style: const TextStyle(color: Lumi.ink))),
            const SizedBox(width: 8),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
          ]),
        ),
      );
}

/// The notes of the month that carry a 星光書籤.
class _Bookmarked extends StatefulWidget {
  const _Bookmarked({super.key, required this.month});
  final DateTime month;

  @override
  State<_Bookmarked> createState() => _BookmarkedState();
}

class _BookmarkedState extends State<_Bookmarked> {
  late Future<List<({Note note, NoteMeta meta})>> _notes = _read();

  Future<List<({Note note, NoteMeta meta})>> _read() async {
    final book = noteBook(Services.store);
    bool here(Note n) {
      final d = DateTime.fromMillisecondsSinceEpoch(n.createdAt);
      return d.year == widget.month.year && d.month == widget.month.month;
    }

    return [
      for (final archived in [false, true])
        for (final e in await book.list(bookmarked: true, archived: archived))
          if (here(e.note)) e,
    ];
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _notes,
        builder: (context, s) {
          final notes = s.data ?? const [];
          if (notes.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionTitle('夾著星光書籤的手札'),
            for (final e in notes)
              NoteTile(
                note: e.note,
                meta: e.meta,
                onTap: () async {
                  await Navigator.of(context).push(fadeRoute(NoteEditor(note: e.note)));
                  if (mounted) setState(() => _notes = _read());
                },
              ),
          ]);
        },
      );
}
