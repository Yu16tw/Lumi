import '../prefs.dart';
import '../scheduler.dart';
import 'repo.dart';
import 'surprises.dart';

/// Ids of island notices live far above the blocks of the reminders, and
/// ReminderScheduler.sync never touches them (and the other way round).
const kIslandNoticeBase = 2000000000;
const kIslandChannel = 'lumi_island_q';

/// Optional quiet notices about the island. Off by default, on their own
/// channel, never at night, never more than one waiting. Turning them off has
/// no influence on medicine, water, note or any other reminder.
class IslandNotifier {
  IslandNotifier(this.backend);
  final NotifBackend backend;

  /// The one notice that should exist right now, or null.
  static NotifSpec? wanted({required bool enabled, required DateTime now, required ({int at, Beat beat})? next}) {
    if (!enabled || next == null) return null;
    var at = DateTime.fromMillisecondsSinceEpoch(next.at);
    // at least two quiet hours after leaving, and only between 9:00 and 21:00
    final soonest = now.add(const Duration(hours: 2));
    if (at.isBefore(soonest)) at = soonest;
    if (at.hour >= 21) at = DateTime(at.year, at.month, at.day + 1, 9);
    if (at.hour < 9) at = DateTime(at.year, at.month, at.day, 9);
    return NotifSpec(
      id: kIslandNoticeBase,
      at: at,
      match: 'none',
      title: '雲海空島',
      body: '漂浮信箱飛回來了，裡面有信。想看的時候再來就好。',
      channel: kIslandChannel,
      largeIcon: 'lumi_puff',
      payload: '{"i":"mail"}',
      actions: false,
    );
  }

  Future<void> sync(EconomyRepo eco, Prefs prefs, DateTime now) async {
    final rhythm = prefs.islandRhythm == 'relaxed' ? Rhythm.relaxed : Rhythm.standard;
    final spec = wanted(
      enabled: prefs.islandNotices,
      now: now,
      next: prefs.islandNotices ? await eco.nextSurprise(rhythm: rhythm) : null,
    );
    for (final p in await backend.pending()) {
      if (p.id >= kIslandNoticeBase && p.id != spec?.id) await backend.cancel(p.id);
    }
    if (spec != null) await backend.schedule(spec);
  }
}
