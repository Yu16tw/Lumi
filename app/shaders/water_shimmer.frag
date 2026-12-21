// LUMI water shimmer: drifting caustic sparkles on the watery parts of a
// building sprite (fountains, ponds). Drawn additively over the sprite.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uStrength;
uniform sampler2D uBase;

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
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / uSize;
  vec4 b = texture(uBase, uv);
  if (b.a < 0.05) {
    fragColor = vec4(0.0);
    return;
  }
  vec3 c = b.rgb / b.a;
  float water = smoothstep(0.04, 0.16, c.b - c.r) * smoothstep(0.55, 0.8, c.g);
  vec2 p = uv * vec2(26.0, 52.0);
  float n = noise(p + vec2(uTime * 0.9, uTime * 0.4)) * noise(p * 1.7 - vec2(uTime * 0.6, 0.0));
  float spark = pow(n, 3.0) * 3.2;
  float k = water * spark * uStrength * b.a;
  fragColor = vec4(vec3(0.85, 0.97, 1.0) * k, 0.0);
}
