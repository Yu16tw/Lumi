import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../data.dart';
import '../widgets/notice_ui.dart';
import '../widgets/status_mark.dart';
import '../widgets/ui.dart';
import '../widgets/study.dart';
import 'yearbook.dart';

/// 紀錄: today / this week / this month, completion rates and a searchable
/// history. Unanswered past items are shown as "未確認", never as done.
class RecordsView extends StatefulWidget {
  const RecordsView({super.key});

  @override
  State<RecordsView> createState() => _RecordsViewState();
}

class _RecordsViewState extends State<RecordsView> {
  late DateTime _month;
  String _query = '';
  String? _cat;
  PeriodStats? _week, _monthStats;
  List<Occurrence> _todayOcc = [], _history = [];

  AppStore get store => Services.store;

  @override
  void initState() {
    super.initState();
    final n = store.clock();
    _month = DateTime(n.year, n.month);
    store.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    store.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final now = store.clock();
    final today = dateOnly(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final monthEnd = DateTime(_month.year, _month.month + 1);
    final end = monthEnd.isAfter(tomorrow) ? tomorrow : monthEnd;
    final week = await store.stats(DateTime(today.year, today.month, today.day - 6), tomorrow);
    final month = await store.stats(_month, end);
    final hist = end.isAfter(_month) ? await store.occurrences(_month, end) : <Occurrence>[];
    final t = await store.today();
    if (!mounted) return;
    setState(() {
      _week = week;
      _monthStats = month;
      _todayOcc = t;
      _history = hist.where((o) => !o.at.isAfter(now) || o.log != null).toList().reversed.toList();
    });
  }

  void _shiftMonth(int d) {
    final n = store.clock();
    final m = DateTime(_month.year, _month.month + d);
    if (m.isAfter(DateTime(n.year, n.month))) return;
    setState(() => _month = m);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final now = store.clock();
    final doneToday = _todayOcc.where((o) => o.status(now) == OccStatus.done).toList();
    final openToday = _todayOcc.where((o) {
      final s = o.status(now);
      return s == OccStatus.pending || s == OccStatus.snoozed;
    }).toList();
    final filtered = _history.where((o) {
      if (_cat != null && store.categoryOf(o.reminder.categoryId).key != _cat) return false;
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return o.reminder.title.toLowerCase().contains(q) ||
          (o.reminder.med?.name.toLowerCase().contains(q) ?? false) ||
          o.reminder.description.toLowerCase().contains(q);
    }).toList();

    final groups = <String, List<Occurrence>>{};
    for (final o in filtered) {
      groups.putIfAbsent(ymd(o.at), () => []).add(o);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        SoftCard(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('今天', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            Row(children: [
              _Big('${doneToday.length}', '已完成', const Color(0xFF7FB58C)),
              _Big('${openToday.length}', '尚未完成', Lumi.deepLavender),
              _Big('${_todayOcc.length}', '今天全部', Lumi.inkSoft),
            ]),
            if (doneToday.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final o in doneToday) StatusChip(OccStatus.done, text: o.reminder.title),
              ]),
            ],
            if (openToday.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final o in openToday) StatusChip(o.status(now), text: '${hm(o.at.hour * 60 + o.at.minute)} ${o.reminder.title}'),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        NoteCard(
          key: const Key('records-yearbook'),
          tint: Lumi.vanilla,
          onTap: () => Navigator.of(context).push(fadeRoute(const YearbookScreen())),
          child: const Row(children: [
            Icon(Icons.auto_stories_rounded, color: Lumi.inkSoft),
            SizedBox(width: 12),
            Expanded(child: Text('翻開雲島年鑑', style: TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink))),
            Icon(Icons.chevron_right_rounded, color: Lumi.inkSoft),
          ]),
        ),
        if (_week != null)
          _StatCard(title: '最近 7 天', stats: _week!, labels: (d) => weekdayNames[d.weekday - 1]),
        const SizedBox(height: 12),
        if (_monthStats != null)
          _StatCard(
            title: '${_month.year} 年 ${_month.month} 月',
            stats: _monthStats!,
            labels: (d) => (d.day == 1 || d.day % 5 == 0) ? '${d.day}' : '',
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
              IconButton(onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
            ]),
          ),
        const SectionTitle('歷史紀錄查詢'),
        TextField(
          decoration: InputDecoration(
            hintText: '搜尋委託名稱或藥名',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: Wood.paper.withValues(alpha: 0.85),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            SoftChoice(label: '全部分類', selected: _cat == null, onTap: () => setState(() => _cat = null)),
            for (final c in store.categories)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: SoftChoice(
                    label: c.name,
                    color: Color(c.color),
                    selected: _cat == c.key,
                    onTap: () => setState(() => _cat = c.key)),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        if (groups.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('這個月還沒有紀錄', textAlign: TextAlign.center, style: TextStyle(color: Lumi.inkSoft)),
          ),
        for (final g in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
            child: Text(
              () {
                final d = parseYmd(g.key);
                return '${d.month}/${d.day}（${weekdayNames[d.weekday - 1]}）';
              }(),
              style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.inkSoft),
            ),
          ),
          for (final o in g.value) _historyRow(o, now),
        ],
      ],
    );
  }

  Widget _historyRow(Occurrence o, DateTime now) {
    final cat = store.categoryOf(o.reminder.categoryId);
    final st = o.status(now);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: studyPaper(color: Wood.paper.withValues(alpha: 0.8), edge: Wood.line, inner: false, lift: 0),
      child: Row(children: [
        Text(hm(o.at.hour * 60 + o.at.minute), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(width: 10),
        IconBubble(icon: o.reminder.icon, color: cat.color, size: 28),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(o.reminder.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (o.reminder.med != null)
              Text(o.reminder.med!.summary,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
            const SizedBox(height: 4),
            // under the name, so large letters never push it off the card
            Wrap(spacing: 6, runSpacing: 4, children: [if (o.reminder.med != null) const MedMark(), StatusChip(st)]),
          ]),
        ),
      ]),
    );
  }
}

class _Big extends StatelessWidget {
  final String value, label;
  final Color color;
  const _Big(this.value, this.label, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: color)),
          Text(label, style: const TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        ]),
      );
}

class _StatCard extends StatelessWidget {
  final String title;
  final PeriodStats stats;
  final String Function(DateTime) labels;
  final Widget? trailing;
  const _StatCard({required this.title, required this.stats, required this.labels, this.trailing});

  @override
  Widget build(BuildContext context) {
    final rate = stats.rate;
    final maxDue = stats.days.fold<int>(1, (a, d) => d.due + d.pending > a ? d.due + d.pending : a);
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          ?trailing,
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(rate == null ? '—' : '${(rate * 100).round()}%',
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Lumi.deepLavender)),
          const SizedBox(width: 8),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('完成率・完成 ${stats.done} / 應處理 ${stats.due}',
                  style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
            ),
          ),
        ]),
        const Text('長條裡的深色框＝完成', style: TextStyle(fontSize: 11, color: Lumi.inkSoft)),
        const SizedBox(height: 10),
        SizedBox(
          height: 60 + textRoom(context, 10.5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in stats.days)
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    height: 52 * (d.due + d.pending) / maxDue + 4,
                    decoration: BoxDecoration(
                        color: Lumi.lavender.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(6)),
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: (d.due + d.pending) == 0 ? 0 : d.done / (d.due + d.pending),
                      child: Container(
                        // the dark rim tells "done" from the rest without colour
                        decoration: BoxDecoration(
                            color: const Color(0xFF9FD0AA),
                            border: Border.all(color: const Color(0xFF34573F), width: 1.4),
                            borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(labels(d.day), style: const TextStyle(fontSize: 10.5, color: Lumi.inkSoft))),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}
