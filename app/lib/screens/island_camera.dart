import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/cues.dart';
import '../core/postcard.dart';
import '../data.dart';
import '../island/island_game.dart';
import '../widgets/notice_ui.dart';
import '../widgets/study.dart';

const _filters = <(DayPhase, String, IconData)>[
  (DayPhase.dawn, '晨曦', Icons.wb_twilight_rounded),
  (DayPhase.day, '白天', Icons.wb_sunny_rounded),
  (DayPhase.dusk, '黃昏', Icons.filter_drama_rounded),
  (DayPhase.night, '星空', Icons.nightlight_round),
];

/// Controls of the postcard camera. The island stays live underneath: it can
/// be dragged and pinched into place while everything else is out of the way.
class IslandCamera extends StatefulWidget {
  final IslandGame game;

  /// Repaint boundary around the island picture.
  final GlobalKey view;
  final DateTime Function() clock;
  final VoidCallback onClose;
  final Future<bool> Function(Uint8List png, String name)? save, share;
  const IslandCamera({super.key, required this.game, required this.view, required this.clock, required this.onClose, this.save, this.share});

  @override
  State<IslandCamera> createState() => IslandCameraState();
}

@visibleForTesting
class IslandCameraState extends State<IslandCamera> {
  bool _frame = true, _date = true, _busy = false, _flash = false;
  String? _friend;
  IslandGame get game => widget.game;

  void _pose(String id) {
    cue(Cue.select);
    voiceCue(id, 'happy');
    setState(() => _friend = _friend == id ? null : id);
    game.posing(_friend);
  }

  Future<void> shoot() async {
    if (_busy) return;
    cue(Cue.shutter);
    setState(() {
      _busy = true;
      _flash = true;
    });
    Uint8List? png;
    try {
      final box = widget.view.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // sharp on every phone, but never a picture that eats the memory
      final ratio = (Postcard.width / box.size.width).clamp(1.0, 3.5);
      final shot = await box.toImage(pixelRatio: ratio);
      final f = Postcard.finder(box.size);
      final card = await Postcard.compose(
        shot,
        Rect.fromLTRB(f.left * ratio, f.top * ratio, f.right * ratio, f.bottom * ratio),
        frame: _frame,
        stamp: _date ? widget.clock() : null,
      );
      shot.dispose();
      png = await Postcard.png(card);
      card.dispose();
    } catch (e) {
      debugPrint('postcard: $e');
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _flash = false;
    });
    if (png == null) return _say('這張沒有拍好，再試一次吧');
    await showDialog<void>(
      context: context,
      builder: (_) => _PhotoDialog(png: png!, name: Postcard.fileName(widget.clock()), save: widget.save ?? PhotoFiles.save, share: widget.share ?? PhotoFiles.share),
    );
  }

  void _say(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          final f = Postcard.finder(c.biggest);
          return Stack(fit: StackFit.expand, children: [
            IgnorePointer(child: CustomPaint(painter: _FinderPainter(f, _frame))),
            if (_flash) const IgnorePointer(child: ColoredBox(color: Color(0x66FFFFFF))),
            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Material(
                    color: Wood.paper.withValues(alpha: 0.88),
                    shape: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
                    child: InkWell(
                      key: const Key('camera-close'),
                      customBorder: const StudyBorder(cut: 8, inner: false, side: BorderSide(color: Wood.line)),
                      onTap: widget.onClose,
                      child: const Tooltip(message: '收起相機', child: Padding(padding: EdgeInsets.all(10), child: Icon(Icons.close_rounded, color: Lumi.inkSoft))),
                    ),
                  ),
                ),
              ),
            ),
            Align(alignment: Alignment.bottomCenter, child: SafeArea(child: _panel(c.maxHeight - f.bottom - 14))),
          ]);
        },
      );

  Widget _panel(double height) => Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        constraints: BoxConstraints(maxHeight: height.clamp(170, 420)),
        decoration: BoxDecoration(color: Wood.paper.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(6)),
        child: Row(children: [
          Expanded(
            child: SingleChildScrollView(
              key: const Key('camera-panel'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final (p, name, icon) in _filters)
                    _chip(name, icon, game.phase == p, () {
                      cue(Cue.toggle);
                      setState(() => game.forcedPhase = p);
                    }, Key('filter-${p.name}')),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                  height: 50,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final c in creatures)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: GestureDetector(
                          key: Key('pose-${c.id}'),
                          onTap: () => _pose(c.id),
                          child: Semantics(
                            button: true,
                            label: '請${c.zh}來揮手',
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _friend == c.id ? Lumi.deepLavender : Colors.transparent, width: 2.5)),
                              child: CompanionFace(creature: c.id, expression: 'happy', size: 42),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  _chip('拍立得邊框', Icons.crop_portrait_rounded, _frame, () => setState(() => _frame = !_frame), const Key('camera-frame')),
                  _chip('日期', Icons.event_rounded, _date, () => setState(() => _date = !_date), const Key('camera-date')),
                ]),
              ]),
            ),
          ),
          const SizedBox(width: 10),
          Semantics(
            button: true,
            label: '拍照',
            child: GestureDetector(
              key: const Key('camera-shoot'),
              onTap: shoot,
              child: Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: const Color(0xFFB0705F), width: 5)),
                child: _busy ? const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 3)) : const Icon(Icons.photo_camera_rounded, color: Color(0xFFB0705F), size: 28),
              ),
            ),
          ),
        ]),
      );

  Widget _chip(String label, IconData icon, bool on, VoidCallback onTap, Key key) => GestureDetector(
        key: key,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: on ? Lumi.lavender : const Color(0xFFF6ECD6), borderRadius: BorderRadius.circular(6)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 15, color: on ? Lumi.ink : Lumi.inkSoft),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: on ? Lumi.ink : Lumi.inkSoft)),
          ]),
        ),
      );
}

class _FinderPainter extends CustomPainter {
  final Rect finder;
  final bool frame;
  const _FinderPainter(this.finder, this.frame);

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(finder, const Radius.circular(12));
    canvas.drawPath(Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRRect(r)), Paint()..color = const Color(0x4D3A2B3F));
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = frame ? 8 : 2.5;
    canvas.drawRRect(frame ? r.inflate(4) : r, p);
  }

  @override
  bool shouldRepaint(covariant _FinderPainter old) => old.finder != finder || old.frame != frame;
}

class _PhotoDialog extends StatefulWidget {
  final Uint8List png;
  final String name;
  final Future<bool> Function(Uint8List png, String name) save, share;
  const _PhotoDialog({required this.png, required this.name, required this.save, required this.share});
  @override
  State<_PhotoDialog> createState() => _PhotoDialogState();
}

class _PhotoDialogState extends State<_PhotoDialog> {
  String? _note;
  bool _busy = false;

  Future<void> _run(Future<bool> Function(Uint8List, String) f, String done) async {
    setState(() {
      _busy = true;
      _note = null;
    });
    String? note;
    try {
      if (await f(widget.png, widget.name)) note = done;
    } catch (e) {
      debugPrint('photo: $e');
      note = '這支手機沒有讓 LUMI 存檔，可以改用分享';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _note = note;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const Key('photo-dialog'),
        backgroundColor: Lumi.cream,
        insetPadding: const EdgeInsets.all(22),
        contentPadding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DecoratedBox(
            decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))]),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
              child: Image.memory(widget.png, key: const Key('photo'), fit: BoxFit.contain, gaplessPlayback: true),
            ),
          ),
          if (_note != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_note!, key: const Key('photo-note'), textAlign: TextAlign.center, style: const TextStyle(color: Lumi.inkSoft, fontWeight: FontWeight.w700)),
            ),
        ]),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('再拍')),
          OutlinedButton(key: const Key('photo-share'), onPressed: _busy ? null : () => _run(widget.share, '交給你選的 App 了'), child: const Text('分享')),
          FilledButton(
            key: const Key('photo-save'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB0705F)),
            onPressed: _busy ? null : () => _run(widget.save, '存進相簿的 LUMI 資料夾了'),
            child: const Text('存到相簿'),
          ),
        ],
      );
}
