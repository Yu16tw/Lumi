// LUMI day / night lighting for one building sprite. The base frame is
// tinted for dawn, day, dusk or the starry night; only the emissive mask
// (windows, lamps, crystals, water stars) glows, so lights pop at night.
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
  vec3 rgb = b.rgb;
  float l = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
  rgb = mix(vec3(l), rgb, uTint.a) * uTint.rgb;
  float g = uGlow * (1.0 + uPulse * sin(uTime * 2.2));
  vec3 glow = e.rgb * g;
  float a = max(b.a, clamp(max(glow.r, max(glow.g, glow.b)), 0.0, 1.0) * 0.85);
  fragColor = vec4(rgb + glow, a);
}
