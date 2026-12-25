import 'package:flutter/material.dart';

import '../core/cozy/thanks.dart';
import '../core/cozy/wishes.dart';
import '../core/economy/rules.dart';
import '../core/island.dart' show IslandError;
import '../data.dart';
import 'res_ui.dart';
import 'study.dart';
import 'thanks_card.dart';
import 'ui.dart';

/// What the sheet pops with: the wish to grant, and the treat chosen for it.
typedef WishChoice = ({Visit visit, String? recipeId});

/// Shows who is waiting. A choice closes the sheet, so the island can be seen
/// while the camera flies or a game opens; then the postcard arrives.
///
/// [onPlay] and [onPhoto] answer whether a round was played or a picture taken:
/// only then is the wish granted. Without them those wishes simply keep waiting.
Future<void> showWishSheet(
  BuildContext context, {
  required WishRepo repo,
  Future<void> Function(int placementId, String friend)? onWalk,
  Future<void> Function(String friend)? onSit,
  Future<bool> Function()? onPlay,
  Future<bool> Function()? onPhoto,
  Future<void> Function()? onChanged,
}) async {
  // the context of the page below outlives the sheet
  final navigator = Navigator.of(context);
  final choice = await showModalBottomSheet<WishChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Lumi.cream,
    builder: (_) => WishSheet(repo: repo),
  );
  if (choice != null) {
    final v = choice.visit;
    switch (v.wish.kind) {
      case WishKind.walk:
        if (v.placementId != null) await onWalk?.call(v.placementId!, v.wish.friend);
      case WishKind.sit:
        await onSit?.call(v.wish.friend);
      case WishKind.play:
        if (!(await onPlay?.call() ?? false)) return;
      case WishKind.photo:
        if (!(await onPhoto?.call() ?? false)) return;
      case WishKind.treat:
        break;
    }
    ThanksCard? card;
    try {
      card = await repo.grant(v.id, recipeId: choice.recipeId);
    } on IslandError catch (e) {
      if (navigator.mounted) {
        ScaffoldMessenger.maybeOf(navigator.context)?.showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
    if (card != null && navigator.mounted) await showThanksCard(navigator.context, card);
  }
  await onChanged?.call();
}

class WishSheet extends StatefulWidget {
  final WishRepo repo;
  const WishSheet({super.key, required this.repo});

  @override
  State<WishSheet> createState() => _WishSheetState();
}

class _WishSheetState extends State<WishSheet> {
  List<Visit>? _visits;
  Map<String, int> _goods = const {};

  /// The visit whose treat is being chosen.
  int? _picking;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final visits = await widget.repo.waiting(), goods = await widget.repo.treats();
    if (mounted) {
      setState(() {
        _visits = visits;
        _goods = goods;
      });
    }
  }

  Future<void> _swap(Visit v) async {
    if (_busy) return;
    _busy = true;
    await widget.repo.swap(v.id);
    _picking = null;
    await _load();
    _busy = false;
  }

  void _done(Visit v, [String? recipeId]) => Navigator.pop<WishChoice>(context, (visit: v, recipeId: recipeId));

  static String _action(WishKind k) => switch (k) {
        WishKind.treat => '選一件送牠',
        WishKind.walk => '帶牠去',
        WishKind.sit => '陪牠坐一下',
        WishKind.play => '去玩一局',
        WishKind.photo => '拍一張',
      };

  @override
  Widget build(BuildContext context) {
    final visits = _visits;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: SingleChildScrollView(
          key: const Key('wish-sheet'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('來坐坐的朋友', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Lumi.ink)),
            const SizedBox(height: Wood.gap),
            if (visits != null && visits.isEmpty) const HintBubble(text: '今天的椅子空著，曬著太陽。有朋友來的時候會坐在這裡。'),
            for (final v in visits ?? const <Visit>[]) Padding(padding: const EdgeInsets.only(bottom: Wood.gap), child: _card(v)),
          ]),
        ),
      ),
    );
  }

  Widget _card(Visit v) {
    final name = friendSpecs[v.wish.friend]?.nameZh ?? '朋友';
    return SoftCard(
      key: Key('wish-${v.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          FriendFace(v.wish.friend, size: 46),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Lumi.ink))),
        ]),
        const SizedBox(height: 8),
        Text(v.wish.text, style: const TextStyle(fontSize: 14, height: 1.6, color: Lumi.ink)),
        const SizedBox(height: 10),
        if (!v.ready)
          const Text('這件事現在不太方便，先放著就好。', style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft))
        else if (_picking == v.id) ...[
          for (final g in _goods.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: OutlinedButton(
                key: Key('treat-${g.key}'),
                style: OutlinedButton.styleFrom(foregroundColor: Lumi.ink, minimumSize: const Size(0, 48)),
                onPressed: () => _done(v, g.key),
                child: Text('${recipeById[g.key]?.nameZh ?? '小禮物'}（有 ${g.value} 個）', textAlign: TextAlign.center),
              ),
            ),
        ] else
          PuffyButton(
            key: Key('wish-go-${v.id}'),
            label: _action(v.wish.kind),
            height: 48,
            onTap: () => v.wish.kind == WishKind.treat ? setState(() => _picking = v.id) : _done(v),
          ),
        const SizedBox(height: 4),
        Wrap(alignment: WrapAlignment.center, children: [
          TextButton(
            key: Key('wish-swap-${v.id}'),
            style: TextButton.styleFrom(foregroundColor: Lumi.inkSoft, minimumSize: const Size(64, 48)),
            onPressed: () => _swap(v),
            child: const Text('換一個'),
          ),
          TextButton(
            key: Key('wish-later-${v.id}'),
            style: TextButton.styleFrom(foregroundColor: Lumi.inkSoft, minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(context),
            child: const Text('先放著'),
          ),
        ]),
      ]),
    );
  }
}
