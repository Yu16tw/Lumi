import 'package:flutter/material.dart';

import '../core/cues.dart';
import '../core/services.dart';
import '../data.dart';
import '../screens/handbook.dart';
import 'ui.dart';
import 'study.dart';

/// The book at the top right: opens 《學院手冊》.
class BookButton extends StatelessWidget {
  const BookButton({super.key, this.onOpen});

  /// Called before the book opens.
  final VoidCallback? onOpen;

  static void open(BuildContext context) {
    // two quick taps must not lay a second book on the first
    if (ModalRoute.of(context)?.isCurrent == false) return;
    cue(Cue.bookOpen);
    Services.store.prefs.setBookTourSeen();
    Navigator.of(context).push(fadeRoute(const HandbookScreen()));
  }

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        key: const Key('open-handbook'),
        tooltip: '學院手冊',
        style: IconButton.styleFrom(backgroundColor: Wood.paper.withValues(alpha: 0.85)),
        icon: const Icon(Icons.menu_book_rounded, color: Lumi.inkSoft),
        onPressed: () {
          onOpen?.call();
          open(context);
        },
      );
}

/// Shown once, under the book button: a gentle pointer at it.
class BookHint extends StatelessWidget {
  const BookHint({super.key, required this.onRead, required this.onLater});
  final VoidCallback onRead, onLater;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 270),
        child: Column(key: const Key('book-hint'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          const Padding(
            padding: EdgeInsets.only(right: 58),
            child: Icon(Icons.arrow_drop_up_rounded, size: 32, color: Lumi.cream),
          ),
          Transform.translate(
            offset: const Offset(0, -10),
            child: SoftCard(
              color: Lumi.cream,
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('這是《學院手冊》', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Lumi.ink)),
                const SizedBox(height: 4),
                const Text('怎麼玩、朋友們喜歡什麼，都寫在裡面。想看的時候點右上角的書就好。',
                    style: TextStyle(fontSize: 13, height: 1.45, color: Lumi.inkSoft)),
                Wrap(alignment: WrapAlignment.end, spacing: 6, children: [
                  TextButton(key: const Key('book-hint-later'), onPressed: onLater, child: const Text('知道了')),
                  TextButton(key: const Key('book-hint-read'), onPressed: onRead, child: const Text('翻開看看')),
                ]),
              ]),
            ),
          ),
        ]),
      );
}
