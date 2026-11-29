// after xscreensaver's moire2: two ring fields sliding over each other
void mainImage(out vec4 o, in vec2 p) {
  vec2 uv = (p - 0.5 * iResolution.xy) / iResolution.y;
  vec2 a = 0.35 * vec2(sin(iTime * 0.13), cos(iTime * 0.09)), b = -a.yx;
  float r = step(0.5, fract(length(uv - a) * 40.0)), s = step(0.5, fract(length(uv - b) * 40.0));
  float m = abs(r - s);
  o = vec4(mix(iPalette[3], iPalette[4], 0.5 + 0.5 * sin(iTime * 0.2)) * m * 0.45, 1.0);
}
