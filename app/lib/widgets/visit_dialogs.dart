import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/island.dart';
import '../core/tour_code.dart';
import '../data.dart';
import 'study.dart';

/// Names the island and copies its sightseeing code. [codeFor] makes the code.
class ShareIslandDialog extends StatefulWidget {
  final String Function(String islandName) codeFor;
  const ShareIslandDialog({super.key, required this.codeFor});

  @override
  State<ShareIslandDialog> createState() => _ShareIslandDialogState();
}

class _ShareIslandDialogState extends State<ShareIslandDialog> {
  final _name = TextEditingController();
  String? _note, _code;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final code = widget.codeFor(_name.text);
    var note = '分享碼複製好了，貼給朋友就可以來逛';
    if (code.length > kMaxTourChars) {
      note = '這座島太熱鬧，分享碼超過上限了';
    } else {
      try {
        await Clipboard.setData(ClipboardData(text: code));
      } catch (_) {
        note = '沒辦法自動複製，請長按下面的文字複製';
      }
    }
    if (mounted) {
      setState(() {
        _code = code.length > kMaxTourChars ? null : code;
        _note = note;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: Lumi.cream,
        scrollable: true,
        title: const Text('分享我的空島'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('會分享：開拓的區域、地形與臺地、步道、建築的位置與等級、夥伴站的地方、空島時段，和下面的島名。\n\n不會分享：暱稱、提醒、用藥、手札、紀錄、星光和資源。'),
          const SizedBox(height: 12),
          TextField(
            key: const Key('share-name'),
            controller: _name,
            maxLength: kMaxIslandName,
            decoration: const InputDecoration(labelText: '島名', hintText: kDefaultIslandName),
          ),
          if (_note != null) Text(_note!, style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
          if (_code != null) ...[
            const SizedBox(height: 8),
            SizedBox(height: 72, child: SingleChildScrollView(child: SelectableText(_code!, key: const Key('share-code'), style: const TextStyle(fontSize: 11, color: Lumi.inkSoft)))),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('關閉')),
          FilledButton(key: const Key('share-copy'), onPressed: _copy, child: const Text('複製分享碼')),
        ],
      );
}

/// Takes a pasted code and pops with the island, once it reads.
class VisitCodeDialog extends StatefulWidget {
  final BuildingCatalog catalog;
  const VisitCodeDialog({super.key, required this.catalog});

  @override
  State<VisitCodeDialog> createState() => _VisitCodeDialogState();
}

class _VisitCodeDialogState extends State<VisitCodeDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      if (d?.text case final t?) _text.text = t;
    } catch (_) {
      if (mounted) setState(() => _error = '讀不到剪貼簿，請長按輸入框貼上');
    }
  }

  void _go() {
    try {
      Navigator.pop(context, readTour(_text.text, widget.catalog));
    } on TourError catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: Lumi.cream,
        scrollable: true,
        title: const Text('拜訪朋友的島'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(key: const Key('visit-code'), controller: _text, minLines: 2, maxLines: 4, decoration: const InputDecoration(hintText: '貼上 LUMITOUR1. 開頭的分享碼')),
          TextButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste_rounded), label: const Text('從剪貼簿貼上')),
          if (_error != null) Text(_error!, key: const Key('visit-error'), style: const TextStyle(color: Wood.walnut, fontWeight: FontWeight.w800)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('先不要')),
          FilledButton(key: const Key('visit-go'), onPressed: _go, child: const Text('出發')),
        ],
      );
}
