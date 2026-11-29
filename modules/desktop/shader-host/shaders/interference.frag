// after xscreensaver's interference: waves from drifting sources, banded through the palette
void mainImage(out vec4 o, in vec2 p) {
  vec2 uv = (p - 0.5 * iResolution.xy) / iResolution.y;
  float t = iTime * 0.25, v = 0.0;
  for (int i = 0; i < 4; i++) {
    float k = float(i);
    vec2 c = 0.6 * vec2(sin(t * (0.7 + 0.13 * k) + k * 1.7), cos(t * (0.5 + 0.11 * k) + k * 2.3));
    v += sin(length(uv - c) * 38.0 - iTime * 1.5);
  }
  float band = floor((v * 0.25 + 1.0) * 2.5);
  vec3 col = iPalette[int(mod(band, 5.0))];
  o = vec4(col * 0.55 * smoothstep(-1.0, 1.0, v), 1.0);
}
