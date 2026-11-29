// after xscreensaver's wormhole: stars streaming out of a turning tunnel
float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
void mainImage(out vec4 o, in vec2 p) {
  vec2 uv = (p - 0.5 * iResolution.xy) / iResolution.y;
  // the angle as a turn, wrapped: 24 whole cells round, so no seam where atan jumps
  float a = fract(atan(uv.y, uv.x) / 6.2832 + iTime * 0.008) * 24.0, r = length(uv);
  vec3 col = vec3(0.0);
  for (int l = 0; l < 3; l++) {
    float z = fract(0.6 / max(r, 1e-3) * 0.15 + iTime * 0.12 + float(l) / 3.0);
    vec2 cell = vec2(floor(a), floor(z * 40.0));
    float h = hash(cell + float(l) * 17.0);
    float star = step(0.93, h) * smoothstep(0.5, 0.0, abs(fract(a) - 0.5)) * smoothstep(0.5, 0.0, abs(fract(z * 40.0) - 0.5));
    col += iPalette[int(h * 50.0) % 5] * star * smoothstep(0.0, 0.4, r);
  }
  o = vec4(col * 0.8, 1.0);
}
