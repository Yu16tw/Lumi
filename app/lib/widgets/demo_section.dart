import 'package:flutter/material.dart';

import '../core/demo_layouts.dart';
import '../core/island.dart';
import '../data.dart';
import 'study.dart';
import 'ui.dart';

/// The demo seen from above: ground, paths and buildings in their square.
class DemoPicture extends StatelessWidget {
  const DemoPicture({super.key, required this.demo, required this.catalog, this.side = 96});
  final DemoLayout demo;
  final BuildingCatalog catalog;
  final double side;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(side), painter: _DemoPainter(demo, catalog));
}

class _DemoPainter extends CustomPainter {
  const _DemoPainter(this.demo, this.catalog);
  final DemoLayout demo;
  final BuildingCatalog catalog;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / kDemoSide;
    Rect cell(int x, int y, [int w = 1, int h = 1]) => Rect.fromLTWH(x * u, y * u, w * u, h * u);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFD9EBDD));
    for (final (x, y) in demo.raised) {
      canvas.drawRect(cell(x, y), Paint()..color = const Color(0xFFB9CFA8));
    }
    for (final (x, y) in demo.path) {
      canvas.drawRect(cell(x, y).deflate(1), Paint()..color = const Color(0xFFD7C3A0));
    }
    for (final (id, x, y) in demo.items) {
      final d = catalog[id];
      if (d == null) continue;
      canvas.drawRRect(RRect.fromRectAndRadius(cell(x, y, d.w, d.h).deflate(1.5), const Radius.circular(3)), Paint()..color = demo.series.color);
    }
  }

  @override
  bool shouldRepaint(covariant _DemoPainter old) => old.demo != demo;
}

class DemoCard extends StatelessWidget {
  const DemoCard({super.key, required this.demo, required this.catalog, required this.owned, required this.done, required this.onPreview});
  final DemoLayout demo;
  final BuildingCatalog catalog;
  final Map<String, int> owned;
  final bool done;
  final VoidCallback? onPreview;

  @override
  Widget build(BuildContext context) {
    final lines = [
      for (final e in demo.wanted.entries)
        '${catalog[e.key]?.nameZh ?? e.key} ${(owned[e.key] ?? 0).clamp(0, e.value)}/${e.value}',
    ];
    var cost = 0;
    for (final e in demo.wanted.entries) {
      cost += (e.value - (owned[e.key] ?? 0)).clamp(0, e.value) * (catalog[e.key]?.cost ?? 0);
    }
    const soft = TextStyle(fontSize: 12, height: 1.45, color: Lumi.inkSoft);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        key: Key('demo-${demo.id}'),
        color: Wood.paper,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DemoPicture(demo: demo, catalog: catalog, side: 84),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(demo.name, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Lumi.ink)),
                Text(demo.blurb, style: soft),
                Text('地形：${demo.terrainTip}', style: soft),
              ]),
            ),
          ]),
          const SizedBox(height: 6),
          Text('建築：${lines.join('、')}', style: soft),
          Text('步道：${demo.style.nameZh} ${demo.path.length} 格${demo.raised.isEmpty ? '' : '・臺地 ${demo.raised.length} 格'}', style: soft),
          Text(cost == 0 ? '建築都收集到了' : '補齊缺的建築約 $cost 星光', style: soft),
          Text(done ? '已完成，紀念框收下了' : '完成條件：在同一個大區擺齊這些建築和步道', style: soft),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(key: Key('demo-preview-${demo.id}'), onPressed: onPreview, child: const Text('預覽擺法')),
          ),
        ]),
      ),
    );
  }
}

/// Lets the player pick a zone and see what would happen there. Pops with the
/// zone when they say yes; nothing has been changed until then.
class DemoPreviewDialog extends StatefulWidget {
  const DemoPreviewDialog({super.key, required this.demo, required this.catalog, required this.zones, required this.plan});
  final DemoLayout demo;
  final BuildingCatalog catalog;
  final List<String> zones;
  final Future<DemoPlan> Function(String zone) plan;

  @override
  State<DemoPreviewDialog> createState() => _DemoPreviewDialogState();
}

class _DemoPreviewDialogState extends State<DemoPreviewDialog> {
  late String _zone = widget.zones.first;
  DemoPlan? _plan;

  @override
  void initState() {
    super.initState();
    _look(_zone);
  }

  Future<void> _look(String zone) async {
    setState(() {
      _zone = zone;
      _plan = null;
    });
    final p = await widget.plan(zone);
    if (mounted && zone == _zone) setState(() => _plan = p);
  }

  String _name(String id) => widget.catalog[id]?.nameZh ?? id;
  String _count(Iterable<String> ids) {
    final n = <String, int>{};
    for (final i in ids) {
      n[_name(i)] = (n[_name(i)] ?? 0) + 1;
    }
    return n.entries.map((e) => '${e.key}×${e.value}').join('、');
  }

  @override
  Widget build(BuildContext context) {
    final p = _plan;
    const body = TextStyle(fontSize: 13, height: 1.5, color: Lumi.ink);
    return AlertDialog(
      backgroundColor: Lumi.cream,
      scrollable: true,
      title: Text(widget.demo.name, style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
      content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        DemoPicture(demo: widget.demo, catalog: widget.catalog, side: 160),
        const SizedBox(height: 8),
        DropdownButton<String>(
          key: const Key('demo-zone'),
          value: _zone,
          isExpanded: true,
          items: [for (final z in widget.zones) DropdownMenuItem(value: z, child: Text(zoneNames[z] ?? z))],
          onChanged: (z) => _look(z!),
        ),
        if (p == null)
          const Text('看看這一區…', style: body)
        else ...[
          if (p.at == null && p.missing.isEmpty && !p.styleMissing) const Text('這一區擺不下，換一區或先騰出空地。', style: body),
          if (p.add.isNotEmpty) Text('從收藏拿出：${_count(p.add.map((a) => a.$1))}', style: body),
          if (p.move.isNotEmpty) Text('從島上搬過來：${_count(p.move.map((m) => m.$1.defId))}', style: body),
          if (p.ground.isNotEmpty) Text('地面會改 ${p.ground.length} 格', style: body),
          if (p.missing.isNotEmpty) Text('還缺：${p.missing.entries.map((e) => '${_name(e.key)}×${e.value}').join('、')}', style: body),
          if (p.styleMissing) Text('還沒有步道樣式「${widget.demo.style.nameZh}」', style: body),
          if (p.cost > 0) Text('補齊約需 ${p.cost} 星光', style: body),
          if (p.ready) const Text('現在的擺設會先留一份，隨時可以換回來。', style: TextStyle(fontSize: 12, color: Lumi.inkSoft)),
        ],
      ]),
      actions: [
        TextButton(key: const Key('demo-cancel'), onPressed: () => Navigator.pop(context), child: const Text('先不要')),
        FilledButton(key: const Key('demo-apply'), onPressed: p?.ready == true ? () => Navigator.pop(context, _zone) : null, child: const Text('照這樣擺')),
      ],
    );
  }
}
