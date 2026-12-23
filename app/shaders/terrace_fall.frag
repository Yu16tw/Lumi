// LUMI terrace falls: water running over the edge of a terrace into a pool.
// Unlike waterfall.frag it keeps its full strength down to the water. Drawn on a
// rectangle that the canvas shears onto the face of the terrace: x runs along
// the lip, y falls from 0 (lip) to uSize.y (pool).
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uNight;     // 0 = day, 1 = night
uniform vec3 uLight;      // colour of the light on water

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
  float v = clamp(p.y / uSize.y, 0.0, 1.0);
  float fall = pow(v, 0.7) * 1.2;
  float a = noise(vec2(p.x * 0.20, fall * 1.6 - uTime * 2.2));
  float b = noise(vec2(p.x * 0.45 + 7.0, fall * 3.0 - uTime * 3.4));
  float strand = a * 0.6 + b * 0.4;
  float edge = smoothstep(0.0, 4.0, p.x) * smoothstep(0.0, 4.0, uSize.x - p.x);
  float foam = smoothstep(0.55, 0.82, strand) + smoothstep(0.14, 0.0, v) * 0.6 + smoothstep(0.72, 1.0, v) * 0.8;
  vec3 deep = vec3(0.50, 0.79, 0.92), light = vec3(0.97, 1.0, 1.0);
  vec3 col = mix(deep, light, clamp(foam * 0.8 + strand * 0.25, 0.0, 1.0));
  float alpha = edge * (0.82 + 0.18 * strand);
  col = col * uLight + vec3(0.08, 0.12, 0.24) * uNight * foam;
  fragColor = vec4(clamp(col, 0.0, 1.0) * alpha, alpha);
}
