import 'dart:async';

import 'package:flutter/material.dart';

import '../core/services.dart';
import '../screens/achievements.dart';
import '../screens/atlas.dart';
import '../screens/blueprints.dart';
import '../screens/codex.dart';
import '../screens/detail.dart';
import '../screens/editor.dart';
import '../screens/friend_room.dart';
import '../screens/friend_story.dart';
import '../screens/handbook.dart';
import '../screens/home.dart';
import '../screens/island.dart';
import '../screens/mailbox.dart';
import '../screens/market.dart';
import '../screens/minigame_greenhouse.dart';
import '../screens/minigame_stargaze.dart';
import '../screens/note_keepsake.dart';
import '../screens/notes.dart';
import '../screens/notice.dart';
import '../screens/settings.dart';
import '../screens/star_fishing.dart';
import '../screens/workshop.dart';
import '../screens/yearbook.dart';

/// What a screen sounds like: a piece, 'home' and 'island' for the music of the
/// time of day, or null to leave the music as it is.
String? musicOfScreen(Widget page) => switch (page) {
  HomeScreen() => 'home',
  IslandScreen() => 'island',
  NotesScreen() || NoteEditor() || NoteKeepsake() => 'bgm_notes',
  StarryNoticeScreen() || ReminderEditor() => 'bgm_notice',
  WorkshopScreen() || BlueprintScreen() || MailboxScreen() || MarketScreen() => 'bgm_market',
  HandbookScreen() || AtlasScreen() || CodexScreen() || DetailScreen() || FriendStoryScreen() => 'bgm_book',
  StargazeScreen() || GreenhouseScreen() || StarFishingScreen() => 'bgm_play',
  SettingsScreen() || YearbookScreen() || AchievementScreen() || FriendRoomScreen() => 'bgm_cozy',
  _ => null,
};

/// Follows the screen in front and gives it its music. Sheets and dialogs are
/// not screens and change nothing.
class ScreenMusic extends NavigatorObserver {
  Route<dynamic>? _front;
  bool _queued = false;

  /// Once the sounds are ready: the music of whatever is in front now.
  void start() => _later();

  void _show(Route<dynamic>? route) {
    if (route is! PageRoute) return;
    _front = route;
    _later();
  }

  /// Several screens may go and come in one go (back to the start, then on):
  /// only the last one is heard.
  void _later() {
    if (_queued) return;
    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      final route = _front, audio = Services.audio;
      if (route == null || audio == null) return;
      final page = route.settings.arguments;
      // the first route is the home screen; it is not opened through fadeRoute
      final music = page is Widget ? musicOfScreen(page) : (route.isFirst ? 'home' : null);
      if (music == 'home') {
        unawaited(audio.homeMusic());
      } else if (music != null) {
        unawaited(audio.screenMusic(music == 'island' ? null : music));
      }
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _show(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _show(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute?.isCurrent ?? false) _show(newRoute);
  }
}
