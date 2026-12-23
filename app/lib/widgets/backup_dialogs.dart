import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'study.dart';
import '../core/backup.dart';
import '../core/backup_code.dart';
import '../core/backup_crypto.dart';
import '../data.dart';

const _private = '備份裡有你的提醒和手札內容，請只貼給自己，不要公開分享。';

/// Past this many characters some chat apps cut a message off.
const kLongCode = 9000;

/// The code of this device, ready to copy.
class BackupCodeDialog extends StatefulWidget {
  final String code;
  const BackupCodeDialog({super.key, required this.code});
  @override
  State<BackupCodeDialog> createState() => _BackupCodeDialogState();
}

class _BackupCodeDialogState extends State<BackupCodeDialog> {
  String? _note;

  Future<void> _copy() async {
    var note = '複製好了，到新裝置按「貼上碼」';
    try {
      await Clipboard.setData(ClipboardData(text: widget.code));
    } catch (_) {
      note = '瀏覽器沒有讓 LUMI 複製，請改用「匯出備份」存成檔案';
    }
    if (mounted) setState(() => _note = note);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const Key('backup-code-dialog'),
        scrollable: true,
        title: const Text('備份碼'),
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Text(_private, style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Text('共 ${widget.code.length} 個字。${widget.code.length > kLongCode ? '有點長，LINE 等聊天 App 可能會截斷；建議貼到記事本或郵件草稿，或改用「匯出備份」傳檔案。' : ''}',
              style: const TextStyle(fontSize: 13, color: Lumi.inkSoft, height: 1.5)),
          if (_note != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_note!, key: const Key('backup-note'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('關閉')),
          FilledButton(key: const Key('backup-do-copy'), onPressed: _copy, child: const Text('複製')),
        ],
      );
}

/// Where a code is pasted; returns the text.
class BackupPasteDialog extends StatefulWidget {
  const BackupPasteDialog({super.key});
  @override
  State<BackupPasteDialog> createState() => _BackupPasteDialogState();
}

class _BackupPasteDialogState extends State<BackupPasteDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      if (mounted && d?.text != null) _text.text = d!.text!;
    } catch (_) {
      // the browser may refuse: the box still takes a long-press paste
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const Key('backup-paste-dialog'),
        scrollable: true,
        title: const Text('貼上備份碼'),
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          TextField(key: const Key('backup-field'), controller: _text, minLines: 3, maxLines: 6, autocorrect: false, enableSuggestions: false, decoration: const InputDecoration(hintText: 'LUMI1.…')),
          const SizedBox(height: 6),
          TextButton.icon(key: const Key('backup-from-clipboard'), onPressed: _paste, icon: const Icon(Icons.content_paste_rounded), label: const Text('從剪貼簿貼上')),
          const Text('下一步會先讓你看看裡面有什麼，還不會改任何資料。', style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(key: const Key('backup-check'), onPressed: () => Navigator.pop(context, _text.text), child: const Text('看看內容')),
        ],
      );
}

/// The backup beside what is on this device.
class BackupPreviewDialog extends StatelessWidget {
  final BackupSummary theirs, mine;
  const BackupPreviewDialog({super.key, required this.theirs, required this.mine});

  @override
  Widget build(BuildContext context) {
    final at = theirs.createdAt;
    String two(int v) => v.toString().padLeft(2, '0');
    Widget cell(String t, {bool head = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(t, style: TextStyle(fontSize: 13, fontWeight: head ? FontWeight.w800 : FontWeight.w500)),
        );
    return AlertDialog(
      key: const Key('backup-preview'),
      scrollable: true,
      title: const Text('匯入這份備份？'),
      content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(
            [
              if (at != null) '製作於 ${at.year}/${two(at.month)}/${two(at.day)} ${two(at.hour)}:${two(at.minute)}',
              if (theirs.appVersion.isNotEmpty) 'LUMI ${theirs.appVersion}',
              if (theirs.nickname.isNotEmpty) '暱稱「${theirs.nickname}」',
            ].join('・'),
            style: const TextStyle(fontSize: 13, color: Lumi.inkSoft)),
        const SizedBox(height: 10),
        Table(columnWidths: const {0: FlexColumnWidth(1.6)}, children: [
          TableRow(children: [cell(''), cell('這支裝置', head: true), cell('備份裡', head: true)]),
          for (final (i, (name, n)) in theirs.counts.indexed) TableRow(children: [cell(name), cell('${mine.counts[i].$2}'), cell('$n')]),
        ]),
        const SizedBox(height: 10),
        const Text('匯入後，左邊的資料會換成右邊的，島的樣子和夥伴也跟著換；兩邊不會合併。想保留現在的，請先取消並匯出一份。', style: TextStyle(fontSize: 13, height: 1.5)),
      ]),
      actions: [
        TextButton(key: const Key('backup-cancel'), onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        FilledButton(key: const Key('backup-apply'), onPressed: () => Navigator.pop(context, true), child: const Text('匯入')),
      ],
    );
  }
}

/// Before a file export: the privacy reminder, and a password if wanted.
/// Returns null when cancelled; an empty string means "no password".
class BackupExportDialog extends StatefulWidget {
  const BackupExportDialog({super.key});
  @override
  State<BackupExportDialog> createState() => _BackupExportDialogState();
}

class _BackupExportDialogState extends State<BackupExportDialog> {
  final _one = TextEditingController(), _two = TextEditingController();
  bool _lock = false;
  String? _error;

  @override
  void dispose() {
    _one.dispose();
    _two.dispose();
    super.dispose();
  }

  void _go() {
    if (!_lock) return Navigator.pop(context, '');
    if (_one.text.length < kMinPassword) return setState(() => _error = '密碼至少要 $kMinPassword 個字');
    if (_one.text != _two.text) return setState(() => _error = '兩次輸入的密碼不一樣，再看一下就好');
    Navigator.pop(context, _one.text);
  }

  Widget _field(Key key, TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
            key: key,
            controller: c,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const Key('backup-export-dialog'),
        scrollable: true,
        title: const Text('匯出備份'),
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Text('備份裡有你的提醒、藥物資訊和手札。請收在只有你看得到的地方，不要公開分享或傳到群組。',
              key: Key('backup-privacy'), style: TextStyle(height: 1.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          CheckboxListTile(
            key: const Key('backup-lock'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('用密碼保護這份備份（選用）'),
            value: _lock,
            onChanged: (v) => setState(() {
              _lock = v ?? false;
              _error = null;
            }),
          ),
          if (_lock) ...[
            _field(const Key('backup-pw'), _one, '密碼'),
            _field(const Key('backup-pw2'), _two, '再輸入一次'),
            const SizedBox(height: 8),
            const Text('LUMI 不會記下密碼，忘記了就打不開這份備份。請寫在安全的地方。',
                style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft, height: 1.5)),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: Wood.danger, fontWeight: FontWeight.w700)),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(key: const Key('backup-do-export'), onPressed: _go, child: const Text('匯出')),
        ],
      );
}

/// Asks for the password until it opens the file or the user gives up.
/// Returns the plain JSON.
class BackupUnlockDialog extends StatefulWidget {
  final String text;
  const BackupUnlockDialog({super.key, required this.text});
  @override
  State<BackupUnlockDialog> createState() => _BackupUnlockDialogState();
}

class _BackupUnlockDialogState extends State<BackupUnlockDialog> {
  final _pw = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final json = await decryptBackup(widget.text, _pw.text);
      if (mounted) Navigator.pop(context, json);
    } on BackupError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const Key('backup-unlock-dialog'),
        scrollable: true,
        title: const Text('這份備份有密碼'),
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          TextField(
              key: const Key('backup-unlock-pw'),
              controller: _pw,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _open(),
              decoration: const InputDecoration(labelText: '匯出時設定的密碼')),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: Text('解鎖中，請稍等一下…')),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, key: const Key('backup-unlock-error'), style: const TextStyle(color: Wood.danger, height: 1.5)),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(key: const Key('backup-unlock'), onPressed: _busy ? null : _open, child: const Text('解鎖')),
        ],
      );
}
