import 'dart:async';

import 'package:flutter/services.dart';

import 'services.dart';

/// Every moment of the app that has a sound, in one place. A sound that is not
/// in this build stays silent (see AudioService); nothing ever waits for it.
enum Cue {
  tap('sfx_ui_tap'),
  openSheet('sfx_ui_open_sheet'),
  closeSheet('sfx_ui_close_sheet'),
  toggle('sfx_ui_toggle'),
  harvest('sfx_starlight_gain'),
  find('sfx_starlight_gain'),
  craft('sfx_feed_toss'),
  craftDone('sfx_note_save_pin'),
  deliver('sfx_notice_complete'),
  upgrade('sfx_achievement_unlock'),
  levelUp('sfx_achievement_unlock'),
  letter('sfx_note_open_page'),
  gift('sfx_starlight_gain'),
  station('sfx_creature_greet'),
  select('sfx_building_tap'),
  place('sfx_build_place'),
  invalid('sfx_build_invalid'),
  flip('sfx_build_flip'),
  recall('sfx_build_recall'),
  zone('sfx_zone_unlock'),
  feedToss('sfx_feed_toss'),
  feedEat('sfx_feed_eat'),
  noticeDone('sfx_notice_complete'),
  noticeSnooze('sfx_notice_snooze'),
  noticeSkip('sfx_notice_skip'),
  medTaken('sfx_med_taken'),
  catchStar('sfx_starlight_gain'),
  constellation('sfx_achievement_unlock'),
  water('sfx_ui_toggle'),
  shutter('sfx_camera_focus');

  const Cue(this.sound);
  final String sound;
}

void cue(Cue c) {
  unawaited(Services.audio?.play(c.sound));
  if (_felt.contains(c)) touch();
}

/// Moments that can also be felt, as long as the switch in the settings is on.
const _felt = {Cue.place, Cue.zone, Cue.upgrade, Cue.levelUp, Cue.constellation, Cue.shutter, Cue.craftDone};

void touch() {
  if (Services.ready && Services.store.prefs.haptics) unawaited(HapticFeedback.selectionClick());
}

/// Voice of a friend ('pet', 'happy', 'pickup', 'sleep'), or a soft greeting
/// as long as this friend has no recording yet.
void voiceCue(String friend, String kind) {
  final a = Services.audio;
  if (a == null) return;
  unawaited(a.has('${friend}_$kind') ? a.voice(friend, kind) : a.play(Cue.station.sound));
}
