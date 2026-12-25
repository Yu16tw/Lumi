/// The six sounds of buttons and taps (art/audio/compose_ui_buttons.py).
///
/// Mute, the 「互動音效」 slider, the background rule and missing files are all
/// handled by [AudioService]; this file only says which sound belongs to which
/// kind of tap, and keeps quick taps from piling up.
///
/// Wiring into the shared widgets (not done yet, `widgets/ui.dart` belongs to
/// another track):
///
/// ```dart
/// import '../core/ui_sfx.dart';
/// // Pressable: a new field with a default, so no caller has to change
/// this.sound = UiSound.tap;            // in the constructor
/// final UiSound? sound;                // null stays silent
/// onTap: uiTap(widget.onTap, widget.sound),   // instead of onTap: widget.onTap
/// ```
///
/// Where a tap already calls `cue(...)` with a sound of its own, give that
/// button `sound: null`, or both are heard.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'services.dart';

enum UiSound {
  /// Any ordinary button.
  tap('sfx_btn_tap'),

  /// The main button of a page: save, send, confirm.
  confirm('sfx_btn_confirm'),

  /// Back, cancel, close.
  back('sfx_btn_back'),

  /// Another tab, a drawer opening or closing.
  tab('sfx_btn_tab'),

  /// Something ticked off or a reward collected.
  reward('sfx_btn_reward'),

  /// A switch or a checkbox.
  toggle('sfx_btn_toggle');

  const UiSound(this.id);
  final String id;
}

abstract final class UiSfx {
  /// The same sound again within this time is left out.
  static const cooldown = Duration(milliseconds: 70);

  static final Map<UiSound, DateTime> _last = {};

  /// Tests move the time by hand and listen in place of [Services.audio].
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;
  @visibleForTesting
  static Future<void> Function(String id)? output;

  @visibleForTesting
  static void reset() {
    _last.clear();
    clock = DateTime.now;
    output = null;
  }

  static void play(UiSound sound) {
    final now = clock(), last = _last[sound];
    // a clock that was set back must not silence anything
    if (last != null && !now.isBefore(last) && now.difference(last) < cooldown) return;
    _last[sound] = now;
    unawaited((output ?? Services.audio?.play)?.call(sound.id));
  }
}

/// [onTap] with its sound in front; a disabled button (null) stays disabled.
VoidCallback? uiTap(VoidCallback? onTap, [UiSound? sound = UiSound.tap]) => onTap == null || sound == null
    ? onTap
    : () {
        UiSfx.play(sound);
        onTap();
      };
