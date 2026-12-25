/// One friend's little room. Tap a place to choose what stands there; tap the
/// friend to hear a whisper. A plain Flutter page, no second game.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/audio_service.dart' show MotifMoment;
import '../core/bonds.dart';
import '../core/cozy/items.dart';
import '../core/cozy/market.dart' show ownedSheets, sheetSound;
import '../core/cozy/rooms.dart';
import '../core/cues.dart';
import '../core/decor.dart';
import '../core/economy/rules.dart';
import '../core/services.dart';
import '../data.dart';
import '../island/day_phase.dart';
import '../island/decor_layer.dart';
import '../widgets/notice_ui.dart';
import '../widgets/res_ui.dart';
import '../widgets/room_painter.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;
import 'friend_story.dart' show StoryBook;

/// The idle pictures are decoded no wider than this: sixteen of them stay
/// around 4 MB.
const kRoomFriendWidth = 256;

/// How large an ornament and the friend are, in room units.
const _ornament = 60.0, _friend = 132.0;

class FriendRoomScreen extends StatefulWidget {
  final String id;
  const FriendRoomScreen({super.key, required this.id});

  @override
  State<FriendRoomScreen> createState() => _FriendRoomScreenState();
}

class _FriendRoomScreenState extends State<FriendRoomScreen> {
  final _rng = Random();
  final _said = <String>[];
  String? _line;

  List<DecorItem>? _owned;
  Map<String, RoomPlace> _places = const {};
  List<CozyItem> _sheets = const [];
  BondBook? _book;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final db = Services.store.db;
    try {
      _book = await BondBook.load();
    } catch (e) {
      debugPrint('room names: $e'); // ornaments then go by a plain name
    }
    try {
      final owned = await DecorRepo(db).load(), places = await RoomRepo(db).places(), sheets = await ownedSheets(db);
      if (!mounted) return;
      setState(() {
        _owned = owned;
        _places = places;
        _sheets = [for (final s in sheets) if (Services.audio?.has(sheetSound(s.id)) ?? false) s];
      });
    } catch (e) {
      debugPrint('room: $e');
    }
  }

  Map<int, DecorItem> get _here => {
        for (final d in _owned ?? const <DecorItem>[])
          if (_places[d.id] case final p? when p.room == widget.id)
            p.spot: DecorItem(d.source, d.id, d.owner, flipped: p.flipped),
      };

  Future<void> _whisper() async {
    voiceCue(widget.id, 'pet');
    try {
      final lore = (await StoryBook.load()).lore;
      final hour = Services.store.clock().hour;
      final l = lore.pick(
          lore.linesOf(widget.id, 'touch') + lore.linesOf(widget.id, 'time', periodOfHour(hour).name), _rng, _said);
      if (l == null || !mounted) return;
      _said.add(l);
      if (_said.length > 3) _said.removeAt(0);
      setState(() => _line = l);
    } catch (e) {
      debugPrint('room words: $e');
    }
  }

  /// A friend's tune is heard once over the music; a piece of the day takes its
  /// place until the page is left.
  void _playSheet(CozyItem s) {
    final sound = sheetSound(s.id);
    if (sound.startsWith('motif_')) {
      motifCue(sound.substring('motif_'.length), MotifMoment.commission);
    } else {
      unawaited(Services.audio?.screenMusic(sound));
    }
  }

  /// Where an ornament is now, in words.
  String _where(DecorItem d) {
    final p = _places[d.id];
    if (p != null) {
      return p.room == widget.id ? '在這間小窩' : '在${friendSpecs[p.room]?.nameZh ?? '朋友'}的小窩';
    }
    return d.placed ? '在島上' : '收著';
  }

  Future<void> _choose(int spot) async {
    if (_busy || _owned == null) return;
    final standing = _here[spot];
    final others = [for (final d in _owned!) if (d.id != standing?.id) d];
    final pick = await showModalBottomSheet<(String, DecorItem)>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
          child: ListView(key: const Key('room-sheet'), shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 16, 16, 20), children: [
            Text('${kRoomSpots[spot].nameZh}要放什麼？', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Lumi.ink)),
            const SizedBox(height: 8),
            if (standing != null)
              Wrap(spacing: 8, runSpacing: 4, children: [
                OutlinedButton(key: const Key('room-flip'), onPressed: () => Navigator.pop(c, ('flip', standing)), child: const Text('轉個方向')),
                OutlinedButton(key: const Key('room-remove'), onPressed: () => Navigator.pop(c, ('remove', standing)), child: const Text('收起來')),
              ]),
            if (_owned!.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('還沒有小擺飾。和夥伴慢慢相處，就會有第一件了。', style: TextStyle(height: 1.5, color: Lumi.inkSoft)),
              ),
            for (final d in others)
              ListTile(
                key: Key('room-pick-${d.id}'),
                contentPadding: EdgeInsets.zero,
                leading: DecorThumb(DecorItem(d.source, d.id, d.owner), size: 48),
                title: Text(decorName(d, _book), style: const TextStyle(fontWeight: FontWeight.w800, color: Lumi.ink)),
                subtitle: Text(_where(d), style: const TextStyle(color: Lumi.inkSoft)),
                onTap: () => Navigator.pop(c, ('put', d)),
              ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    final (action, d) = pick;
    final repo = RoomRepo(Services.store.db);
    _busy = true;
    try {
      switch (action) {
        case 'flip':
          await repo.flip(d.id);
        case 'remove':
          await repo.remove(d.id);
        default:
          await repo.put(widget.id, spot, d);
      }
      cue(Cue.move);
      await _load();
    } catch (e) {
      debugPrint('room: $e'); // the transaction rolled back: nothing moved
    } finally {
      _busy = false;
    }
  }

  Widget _spot(int i, DecorItem? d) {
    final at = kRoomSpotAt[i];
    return Positioned(
      // the drawing stands at 44/52 of its box
      left: at.dx - _ornament / 2,
      top: at.dy - _ornament * 44 / 52,
      width: _ornament,
      height: _ornament,
      child: Semantics(
        button: true,
        label: d == null ? '${kRoomSpots[i].nameZh}空位' : decorName(d, _book),
        child: GestureDetector(
          key: Key('room-spot-$i'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _choose(i),
          child: d == null
              ? Align(
                  alignment: const Alignment(0, 0.5),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xCCFFF4E8),
                      border: Border.all(color: Wood.line),
                    ),
                    child: const Icon(Icons.add_rounded, size: 18, color: Wood.walnut),
                  ),
                )
              : DecorThumb(d, key: Key('room-item-${d.id}'), size: _ornament),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = friendSpecs[widget.id]!;
    final phase = phaseForHour(Services.store.clock().hour);
    final here = _here;
    return Scaffold(
      body: SkyBackdrop(
        tint: Color.lerp(friendColors[f.id], Colors.white, 0.35)!,
        child: SafeArea(
          child: ListView(key: const Key('friend-room'), padding: const EdgeInsets.fromLTRB(12, 8, 12, 24), children: [
            Row(children: [
              RoundBack(onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 10),
              Expanded(child: Text('${f.nameZh}的小窩', style: Wood.pageTitle)),
            ]),
            const SizedBox(height: 10),
            Center(child: SpeechBubble(_line ?? '點我一下，跟你說句悄悄話')),
            const SizedBox(height: 10),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Wood.card + Wood.round),
                  child: FittedBox(
                    child: SizedBox.fromSize(
                      size: kRoomSize,
                      child: Stack(children: [
                        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: RoomPainter(f.id, phase)))),
                        // the sill and the shelves lie behind the friend, the floor in front
                        for (final i in const [6, 7, 9, 8]) _spot(i, here[i]),
                        Positioned(
                          left: kRoomFriendAt.dx - _friend / 2,
                          top: kRoomFriendAt.dy - _friend * 0.92,
                          width: _friend,
                          height: _friend,
                          child: GestureDetector(
                            key: const Key('room-friend'),
                            onTap: _whisper,
                            child: RoomFriend(f.id),
                          ),
                        ),
                        for (var i = 0; i < 6; i++) _spot(i, here[i]),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const HintBubble(text: '點一下位置，就能換擺飾'),
            if (_sheets.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('點播樂譜', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: Lumi.ink)),
              const SizedBox(height: 6),
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 4, children: [
                for (final s in _sheets)
                  ActionChip(
                    key: Key('room-play-${s.id}'),
                    avatar: const Icon(Icons.music_note_rounded, size: 18, color: Wood.walnut),
                    label: Text(s.nameZh, style: const TextStyle(fontWeight: FontWeight.w700, color: Lumi.ink)),
                    onPressed: () => _playSheet(s),
                  ),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}

/// The friend's idle loop, decoded small. A timer at the loop's own pace moves
/// only this picture; it rests while the page is covered, the app is away or
/// motion is turned down. The pictures leave the memory with the page.
class RoomFriend extends StatefulWidget {
  final String id;
  const RoomFriend(this.id, {super.key});

  @override
  State<RoomFriend> createState() => _RoomFriendState();
}

class _RoomFriendState extends State<RoomFriend> {
  late final _creature = creatureById(widget.id);
  late final _pictures = <ImageProvider>[
    for (final f in _creature.frames(clips.first)) ResizeImage(AssetImage(f), width: kRoomFriendWidth),
  ];
  final _frame = ValueNotifier(0);
  Timer? _timer;
  late final AppLifecycleListener _life;
  bool _away = false, _ready = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onStateChange: (s) {
      _away = s != AppLifecycleState.resumed;
      _sync();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_ready) {
      _ready = true;
      for (final p in _pictures) {
        precacheImage(p, context, onError: (_, _) {});
      }
    }
    _sync();
  }

  void _sync() {
    final move = _pictures.length > 1 &&
        !_away &&
        !MediaQuery.disableAnimationsOf(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (!move) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(Duration(milliseconds: (1000 / clips.first.fps).round()),
        (_) => _frame.value = (_frame.value + 1) % _pictures.length);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life.dispose();
    _frame.dispose();
    for (final p in _pictures) {
      p.evict();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ValueListenableBuilder<int>(
          valueListenable: _frame,
          builder: (context, i, _) => Image(
            image: _pictures[i],
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => Center(child: FriendFace(widget.id, size: _friend * 0.7)),
          ),
        ),
      );
}
