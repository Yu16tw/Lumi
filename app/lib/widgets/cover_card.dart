/// The wide picture cards at the top of the 更多 drawer. They move only when
/// the player swipes them.
library;

import 'package:flutter/material.dart';

import '../core/cozy/covers.dart';
import '../core/ui_sfx.dart';
import '../data.dart';
import 'res_ui.dart';
import 'study.dart';

/// Sky from top to bottom, one of the seven pastels down to cream.
const _skies = {
  CoverKind.season: Color(0xFFD8E7F5),
  CoverKind.market: Color(0xFFF4CDBB),
  CoverKind.room: Color(0xFFD9C9F2),
};

/// A card without its callback is not shown (the season card always is, and
/// only answers a tap when [onSeason] is given).
class CoverCards extends StatefulWidget {
  final DateTime now;
  final bool festivals;
  final VoidCallback? onSeason, onMarket, onRoom;
  const CoverCards({super.key, required this.now, this.festivals = true, this.onSeason, this.onMarket, this.onRoom});

  @override
  State<CoverCards> createState() => _CoverCardsState();
}

class _CoverCardsState extends State<CoverCards> {
  final _pages = PageController(viewportFraction: 0.93);
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final covers = coversFor(widget.now, festivals: widget.festivals, market: widget.onMarket != null, room: widget.onRoom != null);
    final scale = MediaQuery.textScalerOf(context);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        // a title and up to four short lines beside the picture
        height: 40 + scale.scale(104),
        child: PageView(
          key: const Key('cover-cards'),
          controller: _pages,
          onPageChanged: (i) => setState(() => _page = i),
          children: [
            for (final c in covers)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _CoverCard(c, switch (c.kind) {
                  CoverKind.season => widget.onSeason,
                  CoverKind.market => widget.onMarket,
                  CoverKind.room => widget.onRoom,
                }),
              ),
          ],
        ),
      ),
      if (covers.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < covers.length; i++)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(shape: BoxShape.circle, color: i == _page ? Wood.oak : Wood.line.withValues(alpha: 0.5)),
              ),
          ]),
        ),
    ]);
  }
}

class _CoverCard extends StatelessWidget {
  final Cover cover;
  final VoidCallback? onTap;
  const _CoverCard(this.cover, this.onTap);

  Widget _cloud(double width, double height) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(height)),
      );

  @override
  Widget build(BuildContext context) {
    const shape = StudyBorder();
    return Material(
      key: Key('cover-${cover.kind.name}'),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_skies[cover.kind]!, Wood.main]),
        ),
        child: InkWell(
          onTap: onTap == null ? null : uiTap(onTap!, UiSound.tap),
          enableFeedback: false,
          child: Stack(children: [
            Positioned(right: -10, bottom: -8, child: _cloud(120, 30)),
            Positioned(right: 70, top: 12, child: _cloud(44, 16)),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(cover.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Lumi.ink)),
                    const SizedBox(height: 4),
                    Flexible(
                      child: Text(cover.line,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600, color: Lumi.ink)),
                    ),
                  ]),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 92,
                  child: Stack(alignment: Alignment.center, children: [
                    Image.asset('assets/world/buildings/${cover.prop}/base_00.webp',
                        width: 92, cacheWidth: 276, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox()),
                    Positioned(left: 0, bottom: 0, child: FriendFace(cover.friend, size: 40)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
