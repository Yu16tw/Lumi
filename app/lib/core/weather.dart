/// 空島天氣: worked out from the local time and the island's seed. No network, no
/// location, nothing to save, and it never changes what the player gets.
library;

import 'dart:math' as math;

import '../island/day_phase.dart';

/// What the settings offer: follow the island, or hold one picture for a look.
enum WeatherChoice { auto, clear, rain, mist }

const weatherChoiceNames = <WeatherChoice, String>{
  WeatherChoice.auto: '自動',
  WeatherChoice.clear: '固定晴光',
  WeatherChoice.rain: '固定細雨',
  WeatherChoice.mist: '固定薄霧',
};

WeatherChoice weatherChoiceOf(String key) => WeatherChoice.values.asNameMap()[key] ?? WeatherChoice.auto;

/// How strong each part of the weather is, 0..1.
class Weather {
  /// Soft shafts of sunlight.
  final double beams;
  final double rain;
  final double mist;

  /// Shine on the roofs: as strong as the rain, then drying for a while.
  final double wet;
  const Weather({this.beams = 0, this.rain = 0, this.mist = 0, this.wet = 0});
  static const none = Weather();

  /// Moves every part towards [to] by at most [step].
  Weather toward(Weather to, double step) {
    double t(double v, double goal) => v < goal ? math.min(goal, v + step) : math.max(goal, v - step);
    return Weather(beams: t(beams, to.beams), rain: t(rain, to.rain), mist: t(mist, to.mist), wet: t(wet, to.wet));
  }

  @override
  bool operator ==(Object other) => other is Weather && other.beams == beams && other.rain == rain && other.mist == mist && other.wet == wet;

  @override
  int get hashCode => Object.hash(beams, rain, mist, wet);

  @override
  String toString() => 'Weather(beams $beams, rain $rain, mist $mist, wet $wet)';
}

/// Seconds a change takes to arrive.
const kWeatherRamp = 20.0;

/// Seconds the roofs keep shining after the rain.
const kWetSeconds = 180.0;

const kMistChance = 0.35;

double rainChance(int month) => switch (month) { 6 || 7 || 8 => 0.35, 12 || 1 || 2 => 0.15, _ => 0.25 };

const _day = 86400.0;
const _mistFrom = 5 * 3600.0, _mistTo = 8 * 3600.0, _mistFade = 30 * 60.0;
const _beamsFrom = 5 * 3600.0, _beamsTo = 19 * 3600.0;

/// The plan of one calendar day. [rain] is in seconds after that day's midnight
/// and may run into the next day.
class DayWeather {
  final bool mist;
  final ({double from, double to})? rain;
  const DayWeather(this.mist, this.rain);
}

DayWeather dayWeather(DateTime date, int seed) {
  final number = DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ 86400000;
  // small factors: the same numbers in the browser and on the phone
  final rng = math.Random(((seed & 0xffff) * 7919 + number * 104729) & 0x3fffffff);
  rng.nextDouble(); // neighbouring seeds start out alike
  final mist = rng.nextDouble() < kMistChance;
  if (rng.nextDouble() >= rainChance(date.month)) return DayWeather(mist, null);
  final long = (40 + rng.nextInt(51)) * 60.0;
  var from = rng.nextInt(1440) * 60.0;
  // never rain into the morning mist: that day's shower comes after it
  if (mist && from < _mistTo && from + long > _mistFrom) from = _mistTo + rng.nextInt(16 * 60) * 60.0;
  return DayWeather(mist, (from: from, to: from + long));
}

double _ramp(double t, double from, double to, [double out = kWeatherRamp]) =>
    math.min((t - from) / kWeatherRamp, (to - t) / out).clamp(0.0, 1.0);

/// The weather at [now]. A fixed time of day ([forced]) decides by itself
/// whether there can be morning mist or sunlight.
Weather weatherAt(DateTime now, int seed, {WeatherChoice choice = WeatherChoice.auto, DayPhase? forced}) {
  final dark = forced == DayPhase.night;
  switch (choice) {
    case WeatherChoice.clear:
      return Weather(beams: dark ? 0 : 1);
    case WeatherChoice.rain:
      return const Weather(rain: 1, wet: 1);
    case WeatherChoice.mist:
      return const Weather(mist: 1);
    case WeatherChoice.auto:
      break;
  }
  final t = now.hour * 3600.0 + now.minute * 60 + now.second + now.millisecond / 1000;
  final today = dayWeather(now, seed);
  // calendar arithmetic, so that a day of 23 or 25 hours changes nothing
  final yesterday = dayWeather(DateTime(now.year, now.month, now.day - 1), seed);
  var rain = 0.0, wet = 0.0;
  for (final (w, at) in [(yesterday.rain, t + _day), (today.rain, t)]) {
    if (w == null || at < w.from) continue;
    if (at < w.to) rain = math.max(rain, _ramp(at, w.from, w.to));
    wet = math.max(wet, at < w.to ? _ramp(at, w.from, double.infinity) : (1 - (at - w.to) / kWetSeconds).clamp(0.0, 1.0));
  }
  wet = math.max(wet, rain);
  var mist = 0.0;
  if (today.mist) {
    mist = forced == null ? _ramp(t, _mistFrom, _mistTo, _mistFade) : (forced == DayPhase.dawn ? 1.0 : 0.0);
  }
  mist *= 1 - rain;
  final light = forced == null ? _ramp(t, _beamsFrom, _beamsTo) : (dark ? 0.0 : 1.0);
  return Weather(beams: light * (1 - math.max(rain, mist)), rain: rain, mist: mist, wet: wet);
}
