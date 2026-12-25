import 'dart:async';

import 'package:flutter/material.dart';

import '../core/bonds.dart';
import '../core/cozy/thanks.dart';
import '../core/cues.dart';
import '../core/economy/live.dart';
import '../core/economy/repo.dart';
import '../core/economy/rules.dart';
import '../core/economy/surprises.dart';
import '../core/lore.dart';
import '../core/theatre.dart';
import '../data.dart';
import '../widgets/fx.dart';
import '../widgets/notice_ui.dart';
import '../widgets/res_ui.dart';
import '../widgets/thanks_card.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'island_panels.dart' show GiftCard;
import '../widgets/study.dart';

/// 漂浮信箱: short letters of the friends, parcels, special orders and the
/// little presents. Opened story letters stay in the collection.
class MailboxScreen extends StatefulWidget {
  final IslandLife life;
  final Lore? lore;

  /// Shows the order board, for the letters that bring a special order.
  final VoidCallback? onOpenOrders;
  const MailboxScreen({super.key, required this.life, this.lore, this.onOpenOrders});

  @override
  State<MailboxScreen> createState() => _MailboxScreenState();
}

class _MailboxScreenState extends State<MailboxScreen> {
  int _tab = 0;
  Lore? _lore;
  BondBook? _book;
  IslandLife get life => widget.life;

  @override
  void initState() {
    super.initState();
    _lore = widget.lore;
    life.addListener(_changed);
    unawaited(_start());
  }

  Future<void> _start() async {
    if (_lore == null) {
      try {
        _lore = await Lore.load();
      } catch (e) {
        debugPrint('lore: $e');
      }
    }
    try {
      _book = await BondBook.load();
    } catch (e) {
      debugPrint('bond book: $e');
    }
    await life.arrive();
    if (mounted) setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    life.removeListener(_changed);
    super.dispose();
  }

  LetterText? _text(LetterItem l) {
    if (l.kind == MailKind.bond) {
      final b = _book?.letter(l.letter);
      return b == null ? null : LetterText(0, b.from, b.title, b.text);
    }
    if (l.kind == MailKind.thanks) {
      final c = thanksAt(l.letter);
      return c == null ? null : LetterText(0, c.from, c.title, c.text);
    }
    final all = _lore?.letters;
    return l.kind != MailKind.story || l.letter == null || all == null ? null : all[l.letter! % all.length];
  }

  Future<void> _open(LetterItem l) async {
    cue(Cue.letter);
    final got = l.isNew ? await life.act((r) => r.openLetter(l.id)) : Bundle.empty;
    if (!got.isEmpty) cue(Cue.gift);
    if (!mounted) return;
    final drop = await showDialog<bool>(context: context, builder: (_) => _LetterDialog(item: l, text: _text(l), got: got, onOpenOrders: widget.onOpenOrders));
    if (drop == true) {
      await life.act((r) async {
        await r.deleteNote(l.id);
        return Bundle.empty;
      });
    }
    if (mounted) await showLevelUp(context, life);
  }

  Future<void> _unwrap(GiftItem g) async {
    final got = await life.act((r) => r.openGift(g.id));
    if (got.isEmpty || !mounted) return;
    cue(g.kind == GiftKind.jackpot ? Cue.levelUp : Cue.gift);
    voiceCue(g.friend, 'happy');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Lumi.deepLavender,
        content: Text('${g.kind == GiftKind.jackpot ? '驚喜大獎！' : ''}收下了：$got', style: const TextStyle(fontWeight: FontWeight.w700)),
        duration: const Duration(seconds: 2),
      ));
    await showLevelUp(context, life);
  }

  String _giftText(GiftItem g) {
    final name = friendSpecs[g.friend]?.nameZh ?? '朋友';
    return switch (g.kind) {
      GiftKind.jackpot => '$name 找到一顆會唱歌的大星星，堅持要跟你平分！',
      GiftKind.event when _lore != null && g.event != null => _lore!.event(g.event!, g.friend),
      _ => '$name 在路上撿到漂亮的東西，第一個想到你。',
    };
  }

  @override
  Widget build(BuildContext context) {
    final letters = life.snap.letters;
    final kept = {
      for (final l in letters)
        if (l.kind == MailKind.story && !l.isNew && l.letter != null) l.letter! % kLetterCount: l,
    };
    final fresh = letters.where((l) => l.isNew).toList();
    return Scaffold(
      body: SkyBackdrop(
        tint: Lumi.pink,
        child: Stack(children: [
          const AmbientMotes(count: 16, color: Colors.white),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                child: Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('漂浮信箱', style: Wood.pageTitle),
                      Text('大約每 ${life.rhythm == Rhythm.relaxed ? 4 : 2} 小時飄來一封，放著也不會消失',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Wood.pageSub),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: PillTabs(
                    labels: ['新信 ${fresh.length}', '小禮 ${life.snap.gifts.length}', '收藏 ${kept.length}/$kLetterCount'],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i)),
              ),
              Expanded(
                child: switch (_tab) {
                  0 => _new(fresh),
                  1 => _gifts(),
                  _ => _collection(kept),
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _empty(String text) => ListView(children: [const SizedBox(height: 60), HintBubble(text: text)]);

  Widget _new(List<LetterItem> fresh) {
    if (fresh.isEmpty) return _empty('信箱出門散步了。回來的時候，口袋裡應該會有信。');
    return ListView.builder(
      key: const Key('letters'),
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 28),
      itemCount: fresh.length,
      itemBuilder: (_, i) {
        final l = fresh[i], t = _text(l);
        final (title, sub, color) = switch (l.kind) {
          MailKind.story => (t?.title ?? '一封信', '${_lore?.nameOf(t?.from ?? 'lumia') ?? '朋友'}寄來的信', friendColors[t?.from] ?? Lumi.pink),
          MailKind.parcel => ('驚喜包裹', '緞帶綁得有點歪，搖起來沙沙響', Lumi.vanilla),
          MailKind.urgent => ('特別急件訂單', '蓋著亮晶晶的星星郵戳', const Color(0xFFF2B27C)),
          MailKind.bond => (t?.title ?? '一封長信', '${friendSpecs[t?.from]?.nameZh ?? '朋友'}寫的長信', friendColors[t?.from] ?? Lumi.pink),
          MailKind.note => ('${_noteName(l)}的小紙條', '摺得小小的一張', friendColors[noteOf(l.letter ?? 0).friend] ?? Lumi.pink),
          MailKind.thanks => (t?.title ?? '一張明信片', '${friendSpecs[t?.from]?.nameZh ?? '朋友'}寄來的明信片', friendColors[t?.from] ?? Lumi.pink),
        };
        return NoteCard(
          key: Key('letter-${l.id}'),
          tint: color,
          sound: null,
          onTap: () => _open(l),
          child: Row(children: [
            if (t != null)
              FriendFace(t.from, size: 46)
            else if (l.kind == MailKind.note)
              FriendFace(noteOf(l.letter ?? 0).friend, size: 46)
            else
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: Color.lerp(color, Colors.white, 0.45), shape: BoxShape.circle),
                child: Icon(l.kind == MailKind.parcel ? Icons.card_giftcard_rounded : Icons.local_shipping_rounded, color: deepen(color, 0.45)),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: Lumi.ink)),
                Text(sub,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Lumi.inkSoft),
          ]),
        );
      },
    );
  }

  Widget _gifts() {
    final gifts = life.snap.gifts;
    if (gifts.isEmpty) return _empty('小禮都收好了。朋友們每小時還會出去找找看。');
    return ListView.builder(
      key: const Key('gifts'),
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 28),
      itemCount: gifts.length,
      itemBuilder: (_, i) => GiftCard(gift: gifts[i], text: _giftText(gifts[i]), onOpen: () => _unwrap(gifts[i])),
    );
  }

  String _noteName(LetterItem l) => friendSpecs[noteOf(l.letter ?? 0).friend]?.nameZh ?? '朋友';

  Widget _collection(Map<int, LetterItem> kept) {
    final all = _lore?.letters ?? const <LetterText>[];
    if (all.isEmpty) return _empty('信件收藏暫時打不開，信都還在喔。');
    final notes = [for (final l in life.snap.letters) if (l.kind == MailKind.note && !l.isNew) l];
    final long = [for (final l in life.snap.letters) if (l.kind == MailKind.bond && !l.isNew) l];
    final thanks = [for (final l in life.snap.letters) if (l.kind == MailKind.thanks && !l.isNew && thanksAt(l.letter) != null) l];
    return CustomScrollView(key: const Key('letter-collection'), slivers: [
      if (thanks.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
          sliver: SliverList.list(children: [
            Text('感謝明信片 ${thanks.length}', style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
            const SizedBox(height: 6),
            for (final n in thanks)
              NoteCard(
                key: Key('thanks-${n.id}'),
                tint: friendColors[thanksAt(n.letter)!.from] ?? Lumi.pink,
                sound: null,
                onTap: () {
                  cue(Cue.letter);
                  unawaited(showThanksCard(context, thanksAt(n.letter)!));
                },
                child: Row(children: [
                  FriendFace(thanksAt(n.letter)!.from, size: 36),
                  const SizedBox(width: 10),
                  Expanded(child: Text(thanksAt(n.letter)!.title, style: const TextStyle(fontSize: 13.5, color: Lumi.ink))),
                ]),
              ),
          ]),
        ),
      if (long.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
          sliver: SliverList.list(children: [
            const Text('朋友的長信', style: TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
            const SizedBox(height: 6),
            for (final n in long)
              NoteCard(
                key: Key('bond-letter-${n.id}'),
                tint: friendColors[_text(n)?.from] ?? Lumi.pink,
                sound: null,
                onTap: () => _open(n),
                child: Row(children: [
                  FriendFace(_text(n)?.from ?? 'lumia', size: 36),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_text(n)?.title ?? '一封長信', style: const TextStyle(fontSize: 13.5, color: Lumi.ink))),
                ]),
              ),
          ]),
        ),
      if (notes.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
          sliver: SliverList.list(children: [
            Text('收著的小紙條 ${notes.length}', style: const TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
            const SizedBox(height: 6),
            for (final n in notes)
              NoteCard(
                key: Key('note-${n.id}'),
                tint: friendColors[noteOf(n.letter ?? 0).friend] ?? Lumi.pink,
                sound: null,
                onTap: () => _open(n),
                child: Row(children: [
                  FriendFace(noteOf(n.letter ?? 0).friend, size: 36),
                  const SizedBox(width: 10),
                  Expanded(child: Text(noteOf(n.letter ?? 0).text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Lumi.ink))),
                ]),
              ),
          ]),
        ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 28),
        sliver: SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 120, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.92),
      itemCount: all.length,
      itemBuilder: (_, i) {
        final l = kept[i], t = all[i];
        return GestureDetector(
          key: Key('kept-${t.no}'),
          onTap: l == null ? null : () => _open(l),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Wood.paper.withValues(alpha: l == null ? 0.45 : 0.9),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Wood.line, width: 2),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (l == null)
                const Icon(Icons.mail_outline_rounded, size: 30, color: Wood.line)
              else
                FriendFace(t.from, size: 40),
              const SizedBox(height: 6),
              Text(l == null ? 'No.${t.no}' : t.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12, height: 1.2, fontWeight: FontWeight.w800, color: l == null ? Wood.offInk : Lumi.ink)),
            ]),
          ),
        );
      },
        ),
      ),
    ]);
  }
}

class _LetterDialog extends StatelessWidget {
  final LetterItem item;
  final LetterText? text;
  final Bundle got;
  final VoidCallback? onOpenOrders;
  const _LetterDialog({required this.item, required this.text, required this.got, this.onOpenOrders});

  @override
  Widget build(BuildContext context) {
    final t = text;
    final body = switch (item.kind) {
      MailKind.story => t?.text ?? '信紙上印著一朵小小的雲。',
      MailKind.parcel => '緞帶一鬆，東西差點滿出來。最上面壓著一張紙條：「剛好想到你。」',
      MailKind.urgent => '有人很想要你做的小禮物，報酬比平常更高。訂單已經貼到訂單板上了，想做再做就好。',
      MailKind.note => noteOf(item.letter ?? 0).text,
      MailKind.bond => t?.text ?? '信紙上印著一朵小小的雲。',
      MailKind.thanks => t?.text ?? '明信片上印著一朵小小的雲。',
    };
    final noteFrom = item.kind == MailKind.note ? noteOf(item.letter ?? 0).friend : null;
    return AlertDialog(
      key: const Key('letter-dialog'),
      backgroundColor: Lumi.cream,
      shape: const StudyBorder(cut: 8, side: BorderSide(color: Wood.line)),
      scrollable: true,
      title: Column(children: [
        if (t != null || noteFrom != null) FriendFace(t?.from ?? noteFrom!, size: 64) else Icon(item.kind == MailKind.parcel ? Icons.card_giftcard_rounded : item.kind == MailKind.thanks ? Icons.mail_rounded : Icons.local_shipping_rounded, size: 48, color: const Color(0xFFB0705F)),
        const SizedBox(height: 8),
        Text(t?.title ?? (noteFrom != null ? '${friendSpecs[noteFrom]?.nameZh ?? '朋友'}的小紙條' : item.kind == MailKind.parcel ? '驚喜包裹' : item.kind == MailKind.thanks ? '一張明信片' : '特別急件訂單'),
            textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19, color: Lumi.ink)),
      ]),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(body, style: const TextStyle(fontSize: 15, height: 1.7, color: Lumi.ink)),
        if (!got.isEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(color: Wood.paper, borderRadius: BorderRadius.circular(6)),
            child: BundleRow(got, size: 15),
          ),
        ],
      ]),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        if (item.kind == MailKind.note)
          TextButton(key: const Key('note-delete'), onPressed: () => Navigator.pop(context, true), child: const Text('丟掉這張')),
        if (item.kind == MailKind.urgent && onOpenOrders != null)
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              onOpenOrders!();
            },
            child: const Text('看訂單'),
          ),
        FilledButton(
          key: const Key('letter-close'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB0705F)),
          onPressed: () => Navigator.pop(context),
          child: Text(got.isEmpty ? '收好' : '收下'),
        ),
      ],
    );
  }
}
