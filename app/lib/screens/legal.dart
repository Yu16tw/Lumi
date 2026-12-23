import 'package:flutter/material.dart';

import '../core/legal.dart';
import '../core/version.dart';
import '../data.dart';
import '../widgets/study.dart';
import '../widgets/ui.dart';
import 'codex.dart' show RoundBack;

/// A page of plain words: the privacy policy, or the credits.
class LegalScreen extends StatelessWidget {
  final String title;
  final List<LegalSection> sections;

  /// The credits also open Flutter's page of open-source licences.
  final bool licences;
  const LegalScreen({super.key, required this.title, required this.sections, this.licences = false});

  const LegalScreen.privacy({super.key})
      : title = '隱私權政策',
        sections = kPrivacyPolicy,
        licences = false;

  const LegalScreen.credits({super.key})
      : title = '音訊與開源署名',
        sections = kCredits,
        licences = true;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SkyBackdrop(
          tint: Lumi.blue,
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
              children: [
                Row(children: [
                  RoundBack(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                  Expanded(child: Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
                ]),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: studyPaper(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final s in sections) ...[
                      Text(s.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Lumi.ink)),
                      const SizedBox(height: 4),
                      SelectableText(s.body, style: const TextStyle(fontSize: 13.5, color: Lumi.ink, height: 1.6)),
                      const SizedBox(height: 16),
                    ],
                    if (licences)
                      OutlinedButton.icon(
                        key: const Key('open-licences'),
                        icon: const Icon(Icons.article_outlined, size: 18),
                        label: const Text('開源授權條款'),
                        onPressed: () => showLicensePage(context: context, applicationName: 'LUMI', applicationVersion: kAppVersion),
                      )
                    else
                      const Text('版本：$kPolicyVersion', style: TextStyle(fontSize: 12.5, color: Lumi.inkSoft)),
                  ]),
                ),
              ],
            ),
          ),
        ),
      );
}
