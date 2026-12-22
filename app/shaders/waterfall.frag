// LUMI waterfalls: water that leaves the edge of the island and dissolves in the
// clouds below. Drawn on the rectangle around it; the lip runs along uEdge.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uEdge;       // from the left end of the lip to the right end
uniform float uDepth;     // how far it falls, world pixels
uniform float uTime;
uniform float uNight;     // 0 = day, 1 = night
uniform float uSeed;
uniform vec3 uLight;      // colour of the light

out vec4 fragColor;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 15731.743); }

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = p.x / uEdge.x;
  float y = p.y - uEdge.y * u;
  float v = y / uDepth;
  if (u < -0.05 || u > 1.05 || v < 0.0 || v > 1.0) {
    fragColor = vec4(0.0);
    return;
  }
  float wide = abs(uEdge.x) / 9.0;                     // strands
  float fall = pow(v, 0.72) * uDepth / 46.0;           // the water gets faster on its way
  float a = noise(vec2(u * wide + uSeed, fall * 0.55 - uTime * 1.7));
  float b = noise(vec2(u * wide * 2.3 + uSeed * 3.1, fall * 1.1 - uTime * 2.6));
  float c = noise(vec2(u * wide * 5.0 - uSeed, fall * 2.4 - uTime * 3.4));
  float strand = a * 0.5 + b * 0.32 + c * 0.18;
  float ragged = (noise(vec2(uSeed + 7.0, fall * 1.3 - uTime * 2.0)) - 0.5) * 0.12 + v * 0.05;
  float side = smoothstep(0.0, 0.13, u - 0.02 - ragged) * smoothstep(0.0, 0.13, 0.98 - ragged - u);
  float foam = smoothstep(0.52, 0.80, strand) + smoothstep(0.10, 0.0, v) * 0.45 + smoothstep(0.55, 0.95, v) * 0.55;
  vec3 deep = vec3(0.50, 0.77, 0.92), light = vec3(0.97, 1.0, 1.0);
  vec3 col = mix(deep, light, clamp(foam * 0.75 + strand * 0.35, 0.0, 1.0));
  float gone = 1.0 - smoothstep(0.58, 1.0, v + (b - 0.5) * 0.30);
  float alpha = side * gone * (0.80 + 0.20 * strand);
  col = col * uLight + vec3(0.10, 0.16, 0.30) * uNight * foam;
  fragColor = vec4(clamp(col, 0.0, 1.0) * alpha, alpha);
}
