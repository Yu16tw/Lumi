import 'package:flutter/material.dart';

import '../core/economy/rules.dart';
import '../data.dart';
import 'res_ui.dart';
import 'study.dart';

/// One step of the island guide. It lies where the hint usually is, blocks
/// nothing, and can be left at any time.
class TourStep {
  final String title, text;
  final IconData icon;
  const TourStep(this.title, this.text, this.icon);
}

const tourSteps = <TourStep>[
  TourStep('歡迎來到雲海空島', '學院幫你留了一份見面禮。先收下，我們慢慢逛。', Icons.card_giftcard_rounded),
  TourStep('放下一棟建築', '點右上角的小屋，選一棟喜歡的放到草地上。旁邊有步道、燈飾或水景時，產量會更好。', Icons.home_work_rounded),
  TourStep('摸摸毛球', '點一隻毛球，摸摸牠。長按可以抱起來，牠多半很樂意。', Icons.back_hand_rounded),
  TourStep('看看學院在忙什麼', '訂單板會有人想要你做的小禮物；星光手札可以記下今天的心情。打開右上角的「更多」或下面的按鈕看看。', Icons.assignment_rounded),
];

/// The first round of play of a new game. The first entry is the welcome gift.
const loopSteps = <TourStep>[
  TourStep('歡迎來到雲海空島', '學院幫你留了一份見面禮。收下後，我們一起做一顆雲朵糖。', Icons.card_giftcard_rounded),
  TourStep('奶油雲屋有東西可以收了', '點一下雲屋上的泡泡就能收成，或讓我帶你收。', Icons.home_work_rounded),
  TourStep('合成一顆雲朵糖', '到工坊按「合成」。第一顆只要 10 秒。', Icons.science_rounded),
  TourStep('交給露米婭', '訂單板第一張就是露米婭的訂單，把雲朵糖交給她。', Icons.assignment_rounded),
  TourStep('把雲屋擺上島', '收藏裡還有一間雲屋，挑個喜歡的地方放下。', Icons.add_location_alt_rounded),
];

class TourCard extends StatelessWidget {
  final int step;
  final List<TourStep> steps;
  final VoidCallback onSkip;

  /// Buttons of the step: label, key, action.
  final List<(String, Key, VoidCallback)> actions;
  final bool gift;
  const TourCard({super.key, required this.step, required this.onSkip, required this.actions, this.gift = false, this.steps = tourSteps});

  @override
  Widget build(BuildContext context) {
    final s = steps[step];
    return Container(
      key: Key(steps == loopSteps && step > 0 ? 'loop-$step' : 'tour-$step'),
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.42),
      decoration: studyPaper(edge: Wood.walnut),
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
            for (var i = 0; i < steps.length; i++)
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
