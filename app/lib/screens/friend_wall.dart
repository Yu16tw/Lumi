/// The ten friends as a wall of pastel cards, sorted by what they are doing.
library;

import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/economy/rules.dart';
import '../core/friend_duty.dart';
import '../core/services.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import '../widgets/res_ui.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'friend_story.dart';

/// Pictures are decoded at most this wide: ten of them stay under 6 MB.
const kWallImageWidth = 384;

/// Friends on duty. The value is the name of the shop, or null for a friend at
/// its post without one. A shop that was put away, or swapped with a layout,
/// no longer counts.
Future<Map<String, String?>> _onDuty() async {
  final db = Services.store.db;
  final posts = await db.query('stations', columns: ['creature_id']);
  final shops = await db.rawQuery('SELECT k.creature_id, k.building_def_id FROM shop_keepers k '
      'JOIN island_placements p ON p.id = k.placement_id AND p.building_def_id = k.building_def_id');
  final catalog = (await StoryBook.load()).catalog;
  return {
    for (final r in posts) r['creature_id'] as String: null,
    for (final r in shops) r['creature_id'] as String: catalog[r['building_def_id'] as String]?.nameZh,
  };
}

class FriendWall extends StatefulWidget {
  const FriendWall({super.key});

  @override
  State<FriendWall> createState() => _FriendWallState();
}

class _FriendWallState extends State<FriendWall> {
  /// Null shows everyone.
  FriendDuty? _tab;
  late Future<Map<String, String?>> _duty = _onDuty();

  Future<void> _open(String id) async {
    cue(Cue.letter);
    await Navigator.of(context).push(fadeRoute(FriendStoryScreen(id: id)));
    // hearts and posts may have changed meanwhile
    if (mounted) setState(() => _duty = _onDuty());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, String?>>(
        future: _duty,
        builder: (context, snap) {
          if (snap.hasError) debugPrint('friend wall: ${snap.error}');
          final duty = snap.data ?? (snap.hasError ? const <String, String?>{} : null);
          if (duty == null) return const Center(child: HintBubble(text: '正在請大家過來…'));
          final hour = Services.store.clock().hour;
          final shown = [
            for (final f in friendSpecs.values)
              if (_tab == null || dutyOf(f.id, hour: hour, onDuty: duty.containsKey(f.id)) == _tab) f,
          ];
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 64,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(8, 12, 0, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _sideTab(null, '全部', 'all'),
                  for (final d in FriendDuty.values) _sideTab(d, d.nameZh, d.name),
                ]),
              ),
            ),
            Expanded(child: shown.isEmpty ? _empty() : _cards(shown, duty, hour)),
          ]);
        },
      );

  Widget _sideTab(FriendDuty? d, String label, String name) {
    final on = _tab == d;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: on,
        child: Pressable(
          key: Key('wall-tab-$name'),
          sound: UiSound.tab,
          onTap: () => setState(() => _tab = d),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: studyTile(on ? Wood.walnut : Wood.paper, edge: on ? Wood.walnut : Wood.line),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: on ? Wood.paper : Lumi.ink)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty() => Padding(
        padding: const EdgeInsets.all(Wood.margin),
        child: Align(
          alignment: Alignment.topCenter,
          // out walking is not the thing to say when nobody is out walking
          child: HintBubble(text: _tab == FriendDuty.walking ? '大家都找到舒服的角落了' : '大家都出門走走了'),
        ),
      );

  Widget _cards(List<FriendSpec> shown, Map<String, String?> duty, int hour) {
    final media = MediaQuery.of(context);
    final columns = media.size.width < 340 || media.textScaler.scale(10) >= 13 ? 1 : 2;
    return ListView.builder(
      key: const Key('friend-list'),
      padding: const EdgeInsets.fromLTRB(10, 12, Wood.margin, 28),
      itemCount: (shown.length / columns).ceil(),
      itemBuilder: (context, row) => Padding(
        padding: const EdgeInsets.only(bottom: Wood.gap),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < columns; i++) ...[
            if (i > 0) const SizedBox(width: Wood.gap),
            Expanded(
              child: row * columns + i < shown.length
                  ? _card(shown[row * columns + i], duty, hour)
                  : const SizedBox.shrink(),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _card(FriendSpec f, Map<String, String?> duty, int hour) {
    final color = friendColors[f.id]!;
    final onDuty = duty.containsKey(f.id), shop = duty[f.id];
    final state = dutyOf(f.id, hour: hour, onDuty: onDuty);
    final plate = state == FriendDuty.stationed && shop != null ? '顧$shop中' : '${state.nameZh}中';
    return Pressable(
      key: Key('friend-${f.id}'),
      sound: null,
      onTap: () => _open(f.id),
      child: Container(
        decoration: studyPaper(color: Color.lerp(color, Wood.main, 0.7)!),
        padding: const EdgeInsets.all(7),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(Wood.chip + Wood.round),
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (context, box) => Image.asset(
                  'assets/creatures/${f.id}/card.webp',
                  cacheWidth: (box.maxWidth * MediaQuery.devicePixelRatioOf(context)).round().clamp(1, kWallImageWidth),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => Center(child: FriendFace(f.id, size: box.maxWidth * 0.7)),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(f.nameZh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Lumi.ink)),
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.favorite_rounded, size: 14, color: Color(0xFFC0746A)),
                Text(' ${Services.store.bonds[f.id] ?? 0}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Lumi.ink)),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Container(
                        key: Key('duty-${f.id}'),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: studyTile(Wood.main, lift: 0),
                        child: Text(plate, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Lumi.ink)),
                      ),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
