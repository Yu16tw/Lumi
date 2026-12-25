import 'package:flutter/material.dart';

import '../core/cozy/thanks.dart';
import '../core/economy/rules.dart';
import '../data.dart';
import 'res_ui.dart';
import 'study.dart';

/// A thank-you postcard, held open.
Future<void> showThanksCard(BuildContext context, ThanksCard card) =>
    showDialog<void>(context: context, builder: (_) => ThanksCardDialog(card));

class ThanksCardDialog extends StatelessWidget {
  final ThanksCard card;
  const ThanksCardDialog(this.card, {super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const Key('thanks-card'),
        backgroundColor: Lumi.cream,
        shape: const StudyBorder(cut: 8, side: BorderSide(color: Wood.line)),
        scrollable: true,
        title: Column(children: [
          FriendFace(card.from, size: 64),
          const SizedBox(height: 8),
          Text(card.title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19, color: Lumi.ink)),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(card.text, style: const TextStyle(fontSize: 15, height: 1.7, color: Lumi.ink)),
          const SizedBox(height: 10),
          Text(friendSpecs[card.from]?.nameZh ?? '朋友', textAlign: TextAlign.end, style: const TextStyle(fontSize: 13, color: Lumi.inkSoft)),
        ]),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            key: const Key('thanks-close'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF8A5A4C)),
            onPressed: () => Navigator.pop(context),
            child: const Text('收好'),
          ),
        ],
      );
}
