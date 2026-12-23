// LUMI 雲海: flowing pastel cloud sea. Covers locked zones and the sky under
// the island; uDissolve 0 -> 1 makes the puffs break apart (zone unlock).
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform vec2 uOffset;     // world offset of the canvas origin (clouds stay anchored to the world)
uniform float uZoom;
uniform float uNight;     // 0 = day, 1 = starry night
uniform float uDissolve;  // 0 = solid cloud, 1 = fully dissolved

out vec4 fragColor;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 5; i++) {
    v += a * noise(p);
    p = p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return v;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 w = (frag / uZoom + uOffset) * 0.0065;
  float t = uTime * 0.035;
  float n = fbm(w + vec2(t, t * 0.45));
  float n2 = fbm(w * 1.85 - vec2(t * 1.25, -t * 0.2));
  float puff = smoothstep(0.32, 0.78, n * 0.62 + n2 * 0.48);
  vec3 lo = mix(vec3(0.86, 0.81, 0.95), vec3(0.24, 0.23, 0.42), uNight);
  vec3 hi = mix(vec3(1.0, 0.975, 0.945), vec3(0.58, 0.56, 0.80), uNight);
  vec3 col = mix(lo, hi, puff);
  col += mix(vec3(1.0, 0.84, 0.91), vec3(0.75, 0.70, 1.0), uNight) * 0.09 * smoothstep(0.55, 0.9, n2);
  // tiny night sparkles riding on the clouds: each keeps its own place and
  // slowly brightens and dims (never below 40 %), so nothing jumps or blinks
  vec2 q = (frag / uZoom + uOffset) / 4.0;
  vec2 cell = mod(floor(q), 289.0);
  float s = step(0.9965, hash(cell)) * smoothstep(0.55, 0.15, length(fract(q) - 0.5));
  s *= 0.7 + 0.3 * sin(uTime * 0.63 + 6.2832 * hash(cell + 7.0));
  col += vec3(1.0, 0.95, 0.8) * s * uNight * 0.6;
  float d = uDissolve * 1.6 - n * 0.6;
  float a = 1.0 - smoothstep(0.0, 0.45, d);
  fragColor = vec4(col * a, a);
}
