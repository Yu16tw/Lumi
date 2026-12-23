// LUMI day / night lighting for one building sprite. The base frame is
// tinted for dawn, day, dusk or the starry night; only the emissive mask
// (windows, lamps, crystals, water stars) glows, so lights pop at night.
//
// Light outside the building is written with the alpha of the building, i.e. it
// is ADDED to whatever is behind. Adding does not depend on the order, so the
// glow of neighbours can overlap in any way without one covering the other.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;      // sprite size in local pixels
uniform vec4 uTint;      // rgb multiplier, a = saturation
uniform float uGlow;     // emissive strength (0 by day, ~1.6 at night)
uniform float uTime;
uniform float uPulse;    // gentle breathing amount
uniform vec3 uLift;      // grade of the hour: colour of the shadows,
uniform vec3 uGain;      // highlights held below white,
uniform float uGradeSat; // saturation (same order as Lighting.filter)
uniform sampler2D uBase;
uniform sampler2D uEmit;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec4 b = texture(uBase, uv);           // premultiplied
  vec4 e = texture(uEmit, uv);           // premultiplied glow colour
  float l = dot(b.rgb, vec3(0.2126, 0.7152, 0.0722));
  vec3 rgb = mix(vec3(l), b.rgb, uTint.a) * uTint.rgb;
  float l2 = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
  rgb = mix(vec3(l2), rgb, uGradeSat) * uGain * (1.0 - uLift) + uLift * b.a;
  rgb = clamp(rgb, vec3(0.0), vec3(b.a));
  float g = uGlow * (1.0 + uPulse * sin(uTime));
  // screen-like inside the building, so that a lamp keeps its colour instead of
  // turning into a white blot; outside (b.a = 0) the light is simply added
  vec3 lit = rgb + e.rgb * g * (1.0 - 0.65 * clamp(rgb / max(b.a, 0.001), 0.0, 1.0));
  fragColor = vec4(min(lit, vec3(1.0)), b.a);
}
