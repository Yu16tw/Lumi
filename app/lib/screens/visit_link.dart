import 'package:flutter/material.dart';

import '../core/island.dart';
import '../core/prefs.dart';
import '../core/tour_code.dart';
import '../core/visits.dart';
import 'visit.dart';

/// Puts a visit in place of the current screen, from the island or from a link.
/// No transition: only one island is ever in memory.
Future<void> openVisit(
  NavigatorState nav, {
  required TourIsland island,
  required String code,
  required BuildingCatalog catalog,
  required VisitsRepo visits,
  required Prefs prefs,
  required String friend,
  required WidgetBuilder home,
}) async {
  final entry = SavedIsland(island.uid, island.name, code);
  final kept = (await visits.saved()).any((i) => i.uid == island.uid);
  if (kept) await visits.touch(entry);
  if (!nav.mounted) return;
  nav.pushReplacement(PageRouteBuilder<void>(
    transitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => VisitScreen(
      island: island,
      catalog: catalog,
      kept: kept,
      actions: VisitActions(
        leftToday: () => visits.leftToday(island.uid),
        leave: (sticker) => visits.leave(island.uid, sticker, friend),
        keep: ({replacing}) => visits.keep(entry, replacing: replacing),
        saved: visits.saved,
      ),
      picture: VisitPicture(
        saver: prefs.qualityMode == 'saver',
        farLowFps: prefs.farLowFps,
        calm: prefs.reducedMotion,
        minimapOpen: prefs.minimapOpen,
        weatherShown: prefs.weatherShown,
        particles: prefs.particles / 100 * (prefs.reducedMotion ? 0.15 : 1),
      ),
      home: home,
    ),
  ));
}
