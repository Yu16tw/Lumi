import 'package:flutter/material.dart';

import '../core/services.dart';
import '../data.dart';

const kMedNotice = '僅作個人紀錄提醒，不構成醫療建議';

bool _open = false;

/// Shown the first time a medicine notice is opened, until it has been read once.
Future<void> showMedNotice(BuildContext context) async {
  final prefs = Services.store.prefs;
  if (prefs.medNoticeSeen || _open) return;
  _open = true;
  try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        key: const Key('med-notice'),
        backgroundColor: Lumi.cream,
        scrollable: true,
        icon: const Icon(Icons.medication_rounded, size: 40, color: Color(0xFF8FB8E0)),
        title: const Text(kMedNotice, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Lumi.ink)),
        content: const Text(
          'LUMI 會在你設定的時間提醒你，並幫你記下數量。它不是醫療器材，不會判斷用藥是否合適，也不能保證每一次通知都準時送達。\n\n'
          '劑量、時間、漏服或身體不舒服時，請照醫師或藥師的指示。重要的藥物，請再多準備一種提醒方式。',
          style: TextStyle(height: 1.6, color: Lumi.inkSoft),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [FilledButton(key: const Key('med-notice-ok'), onPressed: () => Navigator.pop(c, true), child: const Text('我知道了'))],
      ),
    );
    if (ok == true) await prefs.setMedNoticeSeen(true);
  } finally {
    _open = false;
  }
}
