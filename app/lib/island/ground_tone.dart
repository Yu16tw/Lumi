import 'dart:ui';

import 'island_game.dart' show Lighting;

/// What a surface is made of, as far as the light is concerned.
enum GroundMat { plant, snow, water, rock, wood }

/// A small correction per material on top of the light of the hour, so that snow
/// stays bright at night and water turns warm at dusk. The corrections travel
/// with [Lighting], so they fade between the hours exactly as the light does.
class GroundTone {
  /// r, g, b for plant, snow, water, rock.
  final List<double> v;

  /// The colour of shadows at this hour.
  final Color shadow;
  const GroundTone(this.v, this.shadow);

  static const day = GroundTone([1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1], Color(0xFF5B4A86));
  static const dawn = GroundTone([1.02, 1.00, 0.98, 1.03, 0.98, 1.00, 1.04, 0.99, 1.00, 1.02, 0.99, 0.97], Color(0xFF7A5A86));
  static const dusk = GroundTone([1.03, 0.99, 0.95, 1.04, 0.97, 0.98, 1.06, 0.97, 0.94, 1.05, 0.98, 0.93], Color(0xFF6B3F70));
  static const night = GroundTone([0.96, 1.02, 1.04, 1.06, 1.08, 1.10, 0.98, 1.05, 1.10, 0.98, 1.00, 1.06], Color(0xFF23204A));

  static GroundTone lerp(GroundTone a, GroundTone b, double t) =>
      GroundTone([for (var i = 0; i < a.v.length; i++) a.v[i] + (b.v[i] - a.v[i]) * t], Color.lerp(a.shadow, b.shadow, t)!);

  (double, double, double) of(GroundMat m) {
    // wood follows stone, but does not turn blue at night
    final i = (m == GroundMat.wood ? GroundMat.rock : m).index * 3;
    return (v[i], v[i + 1], m == GroundMat.wood && v[i + 2] > 1 ? 1 : v[i + 2]);
  }
}

/// The colour filter of the hour for one material.
ColorFilter toned(Lighting l, GroundMat m) {
  final (r, g, b) = l.tone.of(m);
  return Lighting(l.sky1, l.sky2, l.r * r, l.g * g, l.b * b, l.sat, l.glow, l.night, l.tone, l.grade, l.haze).filter;
}

/// The snow of the 雪絨 look. The snow picture is bluish; this makes it cream
/// without letting it burn out. It takes no correction of the hour on top, so
/// it does not turn cold blue again at night.
ColorFilter creamed(Lighting l) => Lighting(l.sky1, l.sky2, l.r, l.g * 0.965, l.b * 0.92, l.sat, l.glow, l.night, l.tone, l.grade, l.haze).filter;

/// A shadow in the colour of the hour, lighter at night.
Color shade(Lighting l, double alpha) => l.tone.shadow.withValues(alpha: alpha * (1 - 0.3 * l.night));
