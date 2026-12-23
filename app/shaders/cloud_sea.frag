// LUMI 雲海: three layers of lit puffs, far to near. Covers locked zones and the
// sky under the island; uDissolve 0 -> 1 makes the puffs break apart (unlock).
// Six texture samples per pixel, no procedural noise: see make_cloud_noise.py.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uCentre;     // canvas point the camera looks at (0, 0 on the island itself)
uniform float uTime;
uniform vec2 uPan;        // camera in world pixels, for the parallax of the sky
uniform float uZoom;
uniform float uNight;     // 0 = day, 1 = starry night
uniform float uDissolve;  // 0 = solid cloud, 1 = fully dissolved
uniform float uOpacity;
uniform float uSolid;     // 1 = hides what is below (locked zones), 0 = open sky
uniform vec3 uLit;        // the side of a puff towards the light (upper left)
uniform vec3 uShade;      // and the side away from it
uniform sampler2D uNoise; // 254 px that repeat, with a border of 1 px

out vec4 fragColor;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float density(vec2 p) {
  return dot(texture(uNoise, (fract(p) * 254.0 + 1.0) / 256.0).rgb, vec3(0.70, 0.22, 0.08));
}

// One layer: premultiplied colour and cover. [tile] is the size of the noise in
// world pixels, [speed] its drift in world pixels per second.
vec4 layer(vec2 frag, float tile, float speed, float depth, vec2 shift, float lo, float strength, float fade, out float d) {
  vec2 p = ((frag - uCentre) / uZoom + uPan * depth - uTime * speed * vec2(1.0, 0.42)) / tile + shift;
  d = density(p);
  float toLight = density(p - vec2(0.022, 0.028));
  float cover = smoothstep(lo, lo + 0.14, d);
  float lit = clamp(0.52 + (d - toLight) * 3.0 + (d - lo - 0.12) * 0.7, 0.0, 1.0);
  vec3 col = mix(uShade, uLit, lit);
  col = mix(col, mix(uShade, uLit, 0.55), fade); // the far ones are fainter
  float a = cover * strength;
  return vec4(col * a, a);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  float dFar, dMid, dNear;
  vec4 far = layer(frag, 700.0, 6.0, 0.35, vec2(0.13, 0.57), 0.22, 0.60, 0.50, dFar);
  vec4 mid = layer(frag, 1050.0, 9.6, 0.50, vec2(0.61, 0.29), 0.34, 0.88, 0.15, dMid);
  vec4 near = layer(frag, 1600.0, 14.4, 0.70, vec2(0.37, 0.83), 0.50, 0.96, 0.0, dNear);
  vec4 c = vec4(mix(uShade, uLit, 0.5) * uSolid, uSolid);
  c = far + c * (1.0 - far.a);
  c = mid + c * (1.0 - mid.a);
  c = near + c * (1.0 - near.a);
  // tiny night sparkles riding on the clouds: each keeps its own place and
  // slowly brightens and dims (never below 40 %), so nothing jumps or blinks
  vec2 q = ((frag - uCentre) / uZoom + uPan * 0.5) / 4.0;
  vec2 cell = mod(floor(q), 289.0);
  float s = step(0.9965, hash(cell)) * smoothstep(0.55, 0.15, length(fract(q) - 0.5));
  s *= 0.7 + 0.3 * sin(uTime * 0.63 + 6.2832 * hash(cell + 7.0));
  c.rgb = min(c.rgb + vec3(1.0, 0.95, 0.8) * s * uNight * 0.6, vec3(c.a));
  float gone = uDissolve * 1.6 - dMid * 0.6;
  fragColor = c * ((1.0 - smoothstep(0.0, 0.45, gone)) * uOpacity);
}
