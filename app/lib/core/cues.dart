import 'dart:async';

import 'package:flutter/services.dart';

import 'audio_service.dart';
import 'services.dart';

/// Every moment of the app that has a sound, in one place. A sound that is not
/// in this build stays silent (see AudioService); nothing ever waits for it.
enum Cue {
  tap('sfx_ui_tap'),
  openSheet('sfx_ui_open_sheet'),
  closeSheet('sfx_ui_close_sheet'),
  toggle('sfx_ui_toggle'),
  harvest('sfx_starlight_gain'),
  find('sfx_item_pickup'),
  craft('sfx_craft_start'),
  craftDone('sfx_craft_done'),
  deliver('sfx_order_deliver'),
  upgrade('sfx_achievement_unlock'),
  levelUp('sfx_academy_levelup'),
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
  shutter('sfx_camera_shutter'),
  focus('sfx_camera_focus'),
  bookOpen('sfx_ui_book_open'),
  page('sfx_ui_page'),
  bookmark('sfx_ui_bookmark'),
  move('sfx_build_move'),
  paint('sfx_build_paint'),
  mail('sfx_mail_new'),
  festival('sfx_festival_bell'),
  notePin('sfx_note_save_pin');

  const Cue(this.sound);
  final String sound;
}

void cue(Cue c) {
  unawaited(Services.audio?.play(c.sound));
  final f = feelOf(c);
  if (f != null) touch(f);
}

/// The three strengths of a vibration.
enum Feel { tick, light, medium }

/// What a moment feels like; null stays still (mistakes, skipping, putting off).
Feel? feelOf(Cue c) => switch (c) {
      Cue.flip => Feel.tick,
      // putting something down, picking something up, collecting
      Cue.place || Cue.move || Cue.paint || Cue.harvest || Cue.find || Cue.catchStar || Cue.gift || Cue.craftDone || Cue.shutter => Feel.light,
      // a reminder done, an order delivered, something grew
      Cue.noticeDone || Cue.medTaken || Cue.deliver || Cue.upgrade || Cue.levelUp || Cue.zone || Cue.constellation => Feel.medium,
      _ => null,
    };

/// Two vibrations are never closer together than this.
const kHapticGap = Duration(milliseconds: 80);

DateTime _felt = DateTime.fromMillisecondsSinceEpoch(0);

/// The time used to space vibrations; tests move it by hand.
DateTime Function() hapticClock = DateTime.now;

/// The only place that vibrates, and only while the switch in the settings is on.
void touch([Feel feel = Feel.tick]) {
  if (!Services.ready || !Services.store.prefs.haptics) return;
  final now = hapticClock();
  if (now.difference(_felt).abs() < kHapticGap) return;
  _felt = now;
  unawaited(switch (feel) {
    Feel.tick => HapticFeedback.selectionClick(),
    Feel.light => HapticFeedback.lightImpact(),
    Feel.medium => HapticFeedback.mediumImpact(),
  });
}

/// A friend's own little motif, a moment after the other sounds.
void motifCue(String friend, MotifMoment moment) => unawaited(Services.audio?.motif(friend, moment));

/// Voice of a friend ('pet', 'happy', 'pickup', 'sleep'), or a soft greeting
/// as long as this friend has no recording yet.
void voiceCue(String friend, String kind) {
  final a = Services.audio;
  if (a == null) return;
  unawaited(a.has('${friend}_$kind') ? a.voice(friend, kind) : a.play(Cue.station.sound));
}
