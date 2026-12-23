import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/island.dart';
import '../core/tour_code.dart';
import '../core/visits.dart';
import '../data.dart';
import 'study.dart';

const stickerLooks = <String, (String, IconData, Color)>{
  'heart': ('愛心', Icons.favorite_rounded, Color(0xFFC9788F)),
  'flower': ('花', Icons.local_florist_rounded, Color(0xFFB07FB8)),
  'star': ('星星', Icons.star_rounded, Color(0xFFC39A45)),
  'leaf': ('葉子', Icons.eco_rounded, Color(0xFF6E9E7A)),
  'cloud': ('雲', Icons.cloud_rounded, Color(0xFF7A9BC0)),
};

/// True when [text] is on the clipboard.
Future<bool> copyText(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } catch (_) {
    return false;
  }
}

Widget _note(String text, {Key? key}) => Text(text, key: key, style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink));

Widget _codeBox(String code, Key key) =>
    SizedBox(height: 56, child: SingleChildScrollView(child: SelectableText(code, key: key, style: const TextStyle(fontSize: 11, color: Lumi.inkSoft))));

/// Names the island and copies its sightseeing code. [codeFor] makes the code.
class ShareIslandDialog extends StatefulWidget {
  final ShareProfile profile;
  final String Function(String uid, String islandName) codeFor;
  final Future<void> Function(String name) rename;
  final Future<ShareProfile> Function() renewUid;
  const ShareIslandDialog({super.key, required this.profile, required this.codeFor, required this.rename, required this.renewUid});

  @override
  State<ShareIslandDialog> createState() => _ShareIslandDialogState();
}

class _ShareIslandDialogState extends State<ShareIslandDialog> {
  late final _name = TextEditingController(text: widget.profile.name == kDefaultIslandName ? '' : widget.profile.name);
  late String _uid = widget.profile.uid;
  String? _message, _code;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _copy({bool link = false}) async {
    await widget.rename(_name.text);
    final code = widget.codeFor(_uid, _name.text);
    final fits = code.length <= kMaxTourChars;
    final what = link ? tourLink(code) : code;
    var message = '這座島太熱鬧，分享碼超過上限了';
    if (fits) {
      message = !await copyText(what)
          ? '沒辦法自動複製，請長按下面的文字複製'
          : link
              ? '觀光連結複製好了，朋友點開就能逛。連結很長，若打不開請改貼分享碼'
              : '分享碼複製好了，貼給朋友就可以來逛';
    }
    if (mounted) {
      setState(() {
        _code = fits ? what : null;
        _message = message;
      });
    }
  }

  Future<void> _renew() async {
    final next = await widget.renewUid();
    if (mounted) {
      setState(() {
        _uid = next.uid;
        _code = null;
        _message = '換好新編號了。寄給舊編號的愛心不會再收下';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: Lumi.cream,
        scrollable: true,
        title: const Text('分享我的空島'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('會分享：開拓的區域、地形與臺地、步道、建築的位置與等級、夥伴站的地方、空島時段、一組隨機的島嶼編號，和下面的島名。\n\n不會分享：暱稱、提醒、用藥、手札、紀錄、星光和資源。'),
          const SizedBox(height: 12),
          TextField(
            key: const Key('share-name'),
            controller: _name,
            maxLength: kMaxIslandName,
            decoration: const InputDecoration(labelText: '島名', hintText: kDefaultIslandName),
          ),
          if (_message != null) _note(_message!),
          if (_code != null) _codeBox(_code!, const Key('share-code')),
          TextButton(key: const Key('share-renew'), onPressed: _renew, child: const Text('換一個新編號')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('關閉')),
          OutlinedButton(key: const Key('share-link'), onPressed: () => _copy(link: true), child: const Text('複製觀光連結')),
          FilledButton(key: const Key('share-copy'), onPressed: _copy, child: const Text('複製分享碼')),
        ],
      );
}

/// Where to go: the island and the code it was read from.
typedef VisitPick = ({TourIsland island, String code});

/// Takes a pasted code, or one of the kept islands, and pops once it reads.
class VisitCodeDialog extends StatefulWidget {
  final BuildingCatalog catalog;
  final List<SavedIsland> saved;
  final Future<void> Function(String uid) forget;
  const VisitCodeDialog({super.key, required this.catalog, required this.saved, required this.forget});

  @override
  State<VisitCodeDialog> createState() => _VisitCodeDialogState();
}

class _VisitCodeDialogState extends State<VisitCodeDialog> {
  final _text = TextEditingController();
  late final _saved = [...widget.saved];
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

  void _go(String code) {
    try {
      Navigator.pop<VisitPick>(context, (island: readTour(code, widget.catalog), code: code.replaceAll(RegExp(r'\s'), '')));
    } on TourError catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _forget(SavedIsland i) async {
    await widget.forget(i.uid);
    if (mounted) setState(() => _saved.remove(i));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: Lumi.cream,
        scrollable: true,
        title: const Text('拜訪朋友的島'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(key: const Key('visit-code'), controller: _text, minLines: 2, maxLines: 4, decoration: const InputDecoration(hintText: '貼上分享碼或觀光連結')),
          TextButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste_rounded), label: const Text('從剪貼簿貼上')),
          if (_error != null) _note(_error!, key: const Key('visit-error')),
          if (_saved.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('收藏的島', style: TextStyle(fontWeight: FontWeight.w900, color: Wood.walnut)),
            for (final i in _saved)
              Row(children: [
                Expanded(
                  child: TextButton(
                    key: Key('saved-${i.uid}'),
                    style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                    onPressed: () => _go(i.code),
                    child: Text(i.name),
                  ),
                ),
                IconButton(key: Key('forget-${i.uid}'), tooltip: '移出收藏', onPressed: () => _forget(i), icon: const Icon(Icons.close_rounded, size: 18)),
              ]),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('先不要')),
          FilledButton(key: const Key('visit-go'), onPressed: () => _go(_text.text), child: const Text('出發')),
        ],
      );
}

/// Shows the reply code of a heart that was just left (or left earlier today).
class HeartSentDialog extends StatefulWidget {
  final HeartNote note;
  const HeartSentDialog({super.key, required this.note});

  @override
  State<HeartSentDialog> createState() => _HeartSentDialogState();
}

class _HeartSentDialogState extends State<HeartSentDialog> {
  String? _message;

  @override
  Widget build(BuildContext context) {
    final code = encodeHeart(widget.note);
    return AlertDialog(
      backgroundColor: Lumi.cream,
      scrollable: true,
      title: Text('今天貼了${stickerLooks[widget.note.sticker]?.$1 ?? '愛心'}'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('島主不會自動知道。想讓對方看到，可以把回饋碼傳給他。'),
        const SizedBox(height: 8),
        _codeBox(code, const Key('heart-code')),
        if (_message != null) _note(_message!),
      ]),
      actions: [
        TextButton(key: const Key('heart-close'), onPressed: () => Navigator.pop(context), child: const Text('好了')),
        FilledButton(
          key: const Key('heart-copy'),
          onPressed: () async {
            final ok = await copyText(code);
            if (mounted) setState(() => _message = ok ? '回饋碼複製好了' : '沒辦法自動複製，請長按上面的文字複製');
          },
          child: const Text('複製回饋碼'),
        ),
      ],
    );
  }
}

/// 來訪紀念簿: paste a reply code, and see the ones kept, a page at a time.
/// No counts to compare and nothing to earn.
class VisitBookDialog extends StatefulWidget {
  final List<Heart> hearts;
  final Future<Heart> Function(String code) receive;
  const VisitBookDialog({super.key, required this.hearts, required this.receive});

  @override
  State<VisitBookDialog> createState() => _VisitBookDialogState();
}

class _VisitBookDialogState extends State<VisitBookDialog> {
  static const _page = 10;
  final _text = TextEditingController();
  late final _hearts = [...widget.hearts];
  int _shown = _page;
  String? _message;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _take() async {
    String message;
    try {
      final h = await widget.receive(_text.text);
      _hearts.insert(0, h);
      _text.clear();
      message = '收下了，放進紀念簿';
    } on TourError catch (e) {
      message = e.message;
    }
    if (mounted) setState(() => _message = message);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: Lumi.cream,
        scrollable: true,
        title: const Text('來訪紀念簿'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(key: const Key('heart-input'), controller: _text, decoration: const InputDecoration(hintText: '貼上朋友給的回饋碼')),
          Align(alignment: Alignment.centerRight, child: TextButton(key: const Key('heart-take'), onPressed: _take, child: const Text('收下'))),
          if (_message != null) _note(_message!, key: const Key('heart-message')),
          const SizedBox(height: 8),
          if (_hearts.isEmpty) const Text('還沒有紀念。朋友逛過你的島、傳回饋碼給你，就會留在這裡。', style: TextStyle(color: Lumi.inkSoft)),
          for (final h in _hearts.take(_shown))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(stickerLooks[h.note.sticker]?.$2 ?? Icons.favorite_rounded, color: stickerLooks[h.note.sticker]?.$3),
              title: Text('${creatureById(h.note.friendId).zh}帶來了${stickerLooks[h.note.sticker]?.$1 ?? '愛心'}'),
              subtitle: Text('${h.at.year}.${h.at.month}.${h.at.day}'),
            ),
          if (_hearts.length > _shown) TextButton(onPressed: () => setState(() => _shown += _page), child: const Text('看更早的')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('關閉'))],
      );
}

/// The shelf is full: which kept island makes way? Nothing goes by itself.
class ReplaceIslandDialog extends StatelessWidget {
  final List<SavedIsland> saved;
  const ReplaceIslandDialog({super.key, required this.saved});

  @override
  Widget build(BuildContext context) => SimpleDialog(
        backgroundColor: Lumi.cream,
        title: Text('收藏已滿 ${saved.length} 座，要換掉哪一座？'),
        children: [
          for (final i in saved) SimpleDialogOption(key: Key('replace-${i.uid}'), onPressed: () => Navigator.pop(context, i.uid), child: Text(i.name)),
          SimpleDialogOption(onPressed: () => Navigator.pop(context), child: const Text('先不收藏')),
        ],
      );
}
