import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/services.dart';
import '../data.dart';
import 'notice_ui.dart';

const kNotifOffText = '通知沒有開啟，委託到時間不會響';
const _howTo = '請到手機的「設定 → 應用程式 → LUMI → 通知」打開';

/// Called right after a reminder is saved. Asks for what it needs to ring, each
/// thing once; a "no" is respected and the reminder stays saved either way.
Future<void> ensureReminderCanRing(BuildContext context, Reminder r, {required bool isMed}) async {
  final notif = Services.notif;
  final store = Services.store;
  if (!notif.canRing || !r.enabled) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    var on = await notif.notificationsEnabled();
    var changed = false;
    if (!on && !store.prefs.notifAsked) {
      await store.prefs.setNotifAsked();
      if (!context.mounted) return;
      if (await _ask(context, r,
          key: const Key('notif-ask'),
          text: '要讓我在時間到的時候叫你，需要你允許 LUMI 傳送通知。',
          yes: '開啟通知')) {
        on = await notif.requestNotifications() || await notif.notificationsEnabled();
        changed = on;
      }
    }
    if (!on) {
      messenger.showSnackBar(const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('存好了。不過$kNotifOffText。'),
      ));
      return;
    }
    // medicine, or one particular moment: a few minutes late matters
    await notif.refreshPermissions();
    if ((isMed || r.repeat == Repeat.once) && !notif.exact && !store.prefs.exactAsked) {
      await store.prefs.setExactAsked();
      if (context.mounted &&
          await _ask(context, r,
              key: const Key('exact-ask'),
              text: '手機目前可能讓提醒晚幾分鐘。想準時響的話，請在下一頁允許「鬧鐘和提醒」。',
              yes: '前往允許')) {
        changed = await notif.requestExact() || changed;
      }
    }
    // what was scheduled before the answer has to be scheduled again
    if (changed) {
      await store.syncNotifications();
      store.touch();
    }
  } catch (e) {
    debugPrint('notification permission: $e');
  }
}

Future<bool> _ask(BuildContext context, Reminder r, {required Key key, required String text, required String yes}) async {
  final c = creatureById(r.companion);
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          key: key,
          backgroundColor: Lumi.cream,
          scrollable: true,
          icon: CompanionFace(creature: r.companion, size: 64),
          title: Text('${c.zh}想叫得到你',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Lumi.ink)),
          content: Text(text, style: const TextStyle(height: 1.6, color: Lumi.inkSoft)),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('先不要')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;
}

/// Stays at the top of 星光委託所 while there are reminders that can not ring.
class NotifOffBar extends StatefulWidget {
  const NotifOffBar({super.key});

  @override
  State<NotifOffBar> createState() => _NotifOffBarState();
}

class _NotifOffBarState extends State<NotifOffBar> {
  bool _off = false;

  @override
  void initState() {
    super.initState();
    // the store is touched when the app comes back from the system settings
    Services.store.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    Services.store.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    if (!Services.notif.canRing) return;
    try {
      final off = Services.store.reminders.any((r) => r.enabled) && !await Services.notif.notificationsEnabled();
      if (mounted && off != _off) setState(() => _off = off);
    } catch (e) {
      debugPrint('notification check: $e');
    }
  }

  Future<void> _open() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Services.notif.requestNotifications();
      if (await Services.notif.notificationsEnabled()) {
        await Services.store.syncNotifications();
        Services.store.touch();
      } else {
        // after two refusals Android shows nothing any more
        messenger.showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text(_howTo)));
      }
    } catch (e) {
      debugPrint('notification request: $e');
    }
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    if (!_off) return const SizedBox.shrink();
    return Padding(
      key: const Key('notif-off'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Material(
        color: const Color(0xFFF4CDBB),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: _open,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Icon(Icons.notifications_off_rounded, size: 20, color: Lumi.ink),
              SizedBox(width: 8),
              Expanded(
                child: Text('$kNotifOffText。點這裡開啟',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Lumi.ink)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
