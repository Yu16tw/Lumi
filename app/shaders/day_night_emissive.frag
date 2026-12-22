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
uniform sampler2D uBase;
uniform sampler2D uEmit;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec4 b = texture(uBase, uv);           // premultiplied
  vec4 e = texture(uEmit, uv);           // premultiplied glow colour
  float l = dot(b.rgb, vec3(0.2126, 0.7152, 0.0722));
  vec3 rgb = mix(vec3(l), b.rgb, uTint.a) * uTint.rgb;
  float g = uGlow * (1.0 + uPulse * sin(uTime));
  fragColor = vec4(min(rgb + e.rgb * g, vec3(1.0)), b.a);
}
