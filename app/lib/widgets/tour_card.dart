import 'package:flutter/material.dart';

import '../core/economy/rules.dart';
import '../data.dart';
import 'res_ui.dart';

/// One step of the island guide. It lies where the hint usually is, blocks
/// nothing, and can be left at any time.
class TourStep {
  final String title, text;
  final IconData icon;
  const TourStep(this.title, this.text, this.icon);
}

const tourSteps = <TourStep>[
  TourStep('歡迎來到雲海空島', '學院為你準備了一份見面禮，收下它，我們慢慢逛。', Icons.card_giftcard_rounded),
  TourStep('放下一棟建築', '點右上角的小屋，選一棟喜歡的放到草地上。旁邊有步道、燈飾或水景時，產量會更好。', Icons.home_work_rounded),
  TourStep('摸摸毛球', '點一隻毛球摸摸牠。長按還可以把牠抱起來。', Icons.back_hand_rounded),
  TourStep('看看學院在忙什麼', '訂單板會有人想要你做的小禮物；星光手札可以記下今天的心情。選一個打開看看。', Icons.assignment_rounded),
];

class TourCard extends StatelessWidget {
  final int step;
  final VoidCallback onSkip;

  /// Buttons of the step: label, key, action.
  final List<(String, Key, VoidCallback)> actions;
  final bool gift;
  const TourCard({super.key, required this.step, required this.onSkip, required this.actions, this.gift = false});

  @override
  Widget build(BuildContext context) {
    final s = tourSteps[step];
    return Container(
      key: Key('tour-$step'),
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.42),
      decoration: BoxDecoration(
        color: Lumi.cream.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0xFFF2D9A0), width: 2),
        boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 20, backgroundColor: const Color(0xFFFFE9B8), child: Icon(s.icon, color: const Color(0xFFC98F2E), size: 22)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: Lumi.ink)),
                const SizedBox(height: 2),
                Text(s.text, style: const TextStyle(fontSize: 13, height: 1.45, color: Lumi.inkSoft)),
                if (gift) ...[const SizedBox(height: 6), const BundleRow(welcomeGift, size: 14)],
              ]),
            ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < tourSteps.length; i++)
              Container(
                width: i == step ? 16 : 7,
                height: 7,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(color: i <= step ? const Color(0xFFE8B95C) : const Color(0xFFEADFCB), borderRadius: BorderRadius.circular(4)),
              ),
            Expanded(
              child: Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                TextButton(
                  key: const Key('tour-skip'),
                  style: TextButton.styleFrom(foregroundColor: Lumi.inkSoft, minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 8)),
                  onPressed: onSkip,
                  child: const Text('略過引導', style: TextStyle(fontSize: 12.5)),
                ),
                for (final (label, key, action) in actions)
                  FilledButton(
                    key: key,
                    style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE0A33E), minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14)),
                    onPressed: action,
                    child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }
}
