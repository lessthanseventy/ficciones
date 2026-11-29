// after xscreensaver's lavalite and metaballs: blobs that rise, meet and part
void mainImage(out vec4 o, in vec2 p) {
  vec2 uv = (p - 0.5 * iResolution.xy) / iResolution.y;
  float f = 0.0;
  for (int i = 0; i < 7; i++) {
    float k = float(i);
    vec2 c = vec2(0.75 * sin(iTime * 0.11 * (1.0 + 0.3 * k) + k * 2.1), 0.45 * sin(iTime * 0.17 * (1.0 + 0.2 * k) + k));
    f += (0.012 + 0.004 * sin(k)) / dot(uv - c, uv - c);
  }
  float body = smoothstep(0.95, 1.05, f), rim = smoothstep(0.6, 1.0, f) - body;
  o = vec4(iPalette[0] * body * 0.6 + iPalette[2] * rim * 0.5, 1.0);
}
