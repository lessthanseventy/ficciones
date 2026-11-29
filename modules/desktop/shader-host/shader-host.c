// shader-host OUTPUT FILE FPS SCALE [PALETTE]: a Shadertoy-style fragment shader as OUTPUT's
// background layer. One wlr-layer-shell surface, EGL and GLES 3 on whatever Mesa glvnd is
// pointed at; no X server. FILE holds mainImage(out vec4, in vec2) with iResolution, iTime,
// iFrame and iPalette[5] in scope. It draws FPS times a second at most, and only when the
// compositor asks for a frame, so a monitor that is off or covered costs nothing. SCALE draws
// at that fraction of the monitor, stretched by the compositor. PALETTE is five hex colours,
// comma-separated. Exits 3 when the GPU resets under it, for the shell to start another.
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>
#include <errno.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/timerfd.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include <wayland-egl.h>

#include "viewporter-client-protocol.h"
#include "wlr-layer-shell-unstable-v1-client-protocol.h"

static const char *want;
static struct wl_compositor *compositor;
static struct zwlr_layer_shell_v1 *layer_shell;
static struct wp_viewporter *viewporter;
static struct wl_output *output;

static struct wl_egl_window *egl_window;
static EGLDisplay egl_display;
static EGLSurface egl_surface;
static int width, height, configured, frame_pending, closed;
static double scale = 1;
static int stats;
static volatile sig_atomic_t quit;

static void die(const char *what) {
  fprintf(stderr, "shader-host: %s\n", what);
  exit(1);
}

static void out_geometry(void *d, struct wl_output *o, int32_t x, int32_t y, int32_t pw, int32_t ph, int32_t sub,
                         const char *make, const char *model, int32_t t) {}
static void out_mode(void *d, struct wl_output *o, uint32_t f, int32_t w, int32_t h, int32_t r) {}
static void out_done(void *d, struct wl_output *o) {}
static void out_scale(void *d, struct wl_output *o, int32_t f) {}
static void out_name(void *d, struct wl_output *o, const char *name) {
  if (!output && strcmp(name, want) == 0) output = o;
  else if (o != output) wl_output_destroy(o);
}
static void out_description(void *d, struct wl_output *o, const char *s) {}
static const struct wl_output_listener output_listener = {out_geometry, out_mode, out_done, out_scale, out_name, out_description};

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t version) {
  if (strcmp(iface, wl_compositor_interface.name) == 0)
    compositor = wl_registry_bind(r, name, &wl_compositor_interface, 4);
  else if (strcmp(iface, zwlr_layer_shell_v1_interface.name) == 0)
    layer_shell = wl_registry_bind(r, name, &zwlr_layer_shell_v1_interface, 1);
  else if (strcmp(iface, wp_viewporter_interface.name) == 0)
    viewporter = wl_registry_bind(r, name, &wp_viewporter_interface, 1);
  else if (strcmp(iface, wl_output_interface.name) == 0 && version >= 4)
    wl_output_add_listener(wl_registry_bind(r, name, &wl_output_interface, 4), &output_listener, NULL);
}
static void global_remove(void *d, struct wl_registry *r, uint32_t name) {}
static const struct wl_registry_listener registry_listener = {global, global_remove};

static struct wp_viewport *viewport;

static void layer_configure(void *d, struct zwlr_layer_surface_v1 *ls, uint32_t serial, uint32_t w, uint32_t h) {
  zwlr_layer_surface_v1_ack_configure(ls, serial);
  int bw = (int)lround(w * scale), bh = (int)lround(h * scale);
  if (bw < 1 || bh < 1) return;
  if (viewport) wp_viewport_set_destination(viewport, (int)w, (int)h);
  if (egl_window) wl_egl_window_resize(egl_window, bw, bh, 0, 0);
  width = bw, height = bh, configured = 1;
}
static void layer_closed(void *d, struct zwlr_layer_surface_v1 *ls) { closed = 1; }
static const struct zwlr_layer_surface_v1_listener layer_listener = {layer_configure, layer_closed};

static void frame_done(void *d, struct wl_callback *cb, uint32_t t) {
  wl_callback_destroy(cb);
  frame_pending = 0;
}
static const struct wl_callback_listener frame_listener = {frame_done};

static char *slurp(const char *path) {
  FILE *f = fopen(path, "rb");
  if (!f) die("cannot read the shader file");
  fseek(f, 0, SEEK_END);
  long n = ftell(f);
  fseek(f, 0, SEEK_SET);
  char *s = malloc(n + 1);
  if (fread(s, 1, n, f) != (size_t)n) die("short read of the shader file");
  s[n] = 0;
  fclose(f);
  return s;
}

static GLuint compile(GLenum type, const char *const *src, int n) {
  GLuint s = glCreateShader(type);
  glShaderSource(s, n, src, NULL);
  glCompileShader(s);
  GLint ok;
  glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
  if (!ok) {
    char log[4096];
    glGetShaderInfoLog(s, sizeof log, NULL, log);
    fprintf(stderr, "shader-host: %s", log);
    exit(2);
  }
  return s;
}

static const char *vertex =
    "#version 300 es\n"
    "void main() { vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2); gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0); }\n";
static const char *preamble =
    "#version 300 es\n"
    "precision highp float;\n"
    "uniform vec3 iResolution;\n"
    "uniform float iTime;\n"
    "uniform int iFrame;\n"
    "uniform vec3 iPalette[5];\n"
    "out vec4 shaderHostColour;\n"
    "#line 1\n";
static const char *epilogue =
    "\nvoid main() { mainImage(shaderHostColour, gl_FragCoord.xy); shaderHostColour.a = 1.0; }\n";

static void palette(const char *spec, GLfloat out[15]) {
  static const char *fallback = "FFB000,33FF00,F06FB6,33C7FF,B4A5D6";
  const char *p = spec && *spec ? spec : fallback;
  for (int i = 0; i < 5; i++) {
    while (*p == ',' || *p == '#') p++;
    unsigned v = 0;
    if (sscanf(p, "%6x", &v) != 1) v = 0xFFB000;
    out[i * 3] = ((v >> 16) & 255) / 255.0f, out[i * 3 + 1] = ((v >> 8) & 255) / 255.0f, out[i * 3 + 2] = (v & 255) / 255.0f;
    while (*p && *p != ',') p++;
  }
}

static void on_term(int s) { quit = 1; }

int main(int argc, char **argv) {
  if (argc < 5) {
    fprintf(stderr, "usage: shader-host OUTPUT FILE FPS SCALE [PALETTE]\n");
    return 64;
  }
  want = argv[1];
  double fps = atof(argv[3]);
  scale = atof(argv[4]);
  if (fps < 1) fps = 1;
  if (!(scale >= 0.25 && scale <= 1)) scale = 1;
  stats = getenv("SHADER_HOST_STATS") != NULL;
  // the shell that started it gone, nothing is left drawing under the next one
  prctl(PR_SET_PDEATHSIG, SIGTERM);
  signal(SIGTERM, on_term);
  signal(SIGINT, on_term);
  char *body = slurp(argv[2]);

  struct wl_display *display = wl_display_connect(NULL);
  if (!display) die("no Wayland display");
  struct wl_registry *registry = wl_display_get_registry(display);
  wl_registry_add_listener(registry, &registry_listener, NULL);
  wl_display_roundtrip(display);
  wl_display_roundtrip(display);
  if (!compositor || !layer_shell) die("the compositor has no layer shell");
  if (!output) die("no such output");

  struct wl_surface *surface = wl_compositor_create_surface(compositor);
  // clicks go through to whatever is under the backdrop
  struct wl_region *none = wl_compositor_create_region(compositor);
  wl_surface_set_input_region(surface, none);
  wl_region_destroy(none);
  if (viewporter) viewport = wp_viewporter_get_viewport(viewporter, surface);
  else scale = 1;
  struct zwlr_layer_surface_v1 *ls =
      zwlr_layer_shell_v1_get_layer_surface(layer_shell, surface, output, ZWLR_LAYER_SHELL_V1_LAYER_BACKGROUND, "shader-host");
  zwlr_layer_surface_v1_set_anchor(ls, ZWLR_LAYER_SURFACE_V1_ANCHOR_TOP | ZWLR_LAYER_SURFACE_V1_ANCHOR_BOTTOM |
                                           ZWLR_LAYER_SURFACE_V1_ANCHOR_LEFT | ZWLR_LAYER_SURFACE_V1_ANCHOR_RIGHT);
  zwlr_layer_surface_v1_set_exclusive_zone(ls, -1);
  zwlr_layer_surface_v1_add_listener(ls, &layer_listener, NULL);
  wl_surface_commit(surface);
  while (!configured && !closed && wl_display_dispatch(display) != -1) {}
  if (closed || !configured) die("the layer surface was refused");

  egl_display = eglGetDisplay((EGLNativeDisplayType)display);
  if (!eglInitialize(egl_display, NULL, NULL)) die("eglInitialize failed");
  eglBindAPI(EGL_OPENGL_ES_API);
  EGLint cattr[] = {EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT,
                    EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_NONE};
  EGLConfig config;
  EGLint n = 0;
  if (!eglChooseConfig(egl_display, cattr, &config, 1, &n) || n < 1) die("no EGL config for GLES 3");
  // a GPU reset loses the context instead of leaving it drawing garbage, so it can be seen and left
  const char *exts = eglQueryString(egl_display, EGL_EXTENSIONS);
  int robust = exts && strstr(exts, "EGL_EXT_create_context_robustness");
  EGLint xattr[] = {EGL_CONTEXT_MAJOR_VERSION, 3, EGL_CONTEXT_OPENGL_RESET_NOTIFICATION_STRATEGY_EXT,
                    EGL_LOSE_CONTEXT_ON_RESET_EXT, EGL_NONE};
  if (!robust) xattr[2] = EGL_NONE;
  EGLContext ctx = eglCreateContext(egl_display, config, EGL_NO_CONTEXT, xattr);
  if (ctx == EGL_NO_CONTEXT) die("eglCreateContext failed");
  egl_window = wl_egl_window_create(surface, width, height);
  egl_surface = eglCreateWindowSurface(egl_display, config, (EGLNativeWindowType)egl_window, NULL);
  if (egl_surface == EGL_NO_SURFACE) die("eglCreateWindowSurface failed");
  eglMakeCurrent(egl_display, egl_surface, egl_surface, ctx);
  // the frame callback paces it; a blocking swap would stall the loop on a hidden output
  eglSwapInterval(egl_display, 0);
  PFNGLGETGRAPHICSRESETSTATUSEXTPROC reset_status =
      robust ? (PFNGLGETGRAPHICSRESETSTATUSEXTPROC)eglGetProcAddress("glGetGraphicsResetStatusEXT") : NULL;

  const char *fsrc[] = {preamble, body, epilogue};
  GLuint prog = glCreateProgram();
  glAttachShader(prog, compile(GL_VERTEX_SHADER, &vertex, 1));
  glAttachShader(prog, compile(GL_FRAGMENT_SHADER, fsrc, 3));
  glLinkProgram(prog);
  GLint linked;
  glGetProgramiv(prog, GL_LINK_STATUS, &linked);
  if (!linked) die("the shader does not link");
  glUseProgram(prog);
  GLint u_res = glGetUniformLocation(prog, "iResolution"), u_time = glGetUniformLocation(prog, "iTime"),
        u_frame = glGetUniformLocation(prog, "iFrame");
  GLfloat pal[15];
  palette(argc > 5 ? argv[5] : NULL, pal);
  glUniform3fv(glGetUniformLocation(prog, "iPalette"), 5, pal);
  GLuint vao;
  glGenVertexArrays(1, &vao);
  glBindVertexArray(vao);

  int tfd = timerfd_create(CLOCK_MONOTONIC, TFD_CLOEXEC | TFD_NONBLOCK);
  long ns = (long)(1e9 / fps);
  struct itimerspec it = {{ns / 1000000000, ns % 1000000000}, {0, 1}};
  timerfd_settime(tfd, 0, &it, NULL);
  struct timespec t0, now;
  clock_gettime(CLOCK_MONOTONIC, &t0);
  int frame = 0, due = 1;

  while (!quit && !closed) {
    if (due && !frame_pending) {
      due = 0;
      clock_gettime(CLOCK_MONOTONIC, &now);
      glViewport(0, 0, width, height);
      glUniform3f(u_res, (GLfloat)width, (GLfloat)height, 1.0f);
      glUniform1f(u_time, (GLfloat)((now.tv_sec - t0.tv_sec) + (now.tv_nsec - t0.tv_nsec) / 1e9));
      glUniform1i(u_frame, frame++);
      glDrawArrays(GL_TRIANGLES, 0, 3);
      struct wl_callback *cb = wl_surface_frame(surface);
      wl_callback_add_listener(cb, &frame_listener, NULL);
      frame_pending = 1;
      if (!eglSwapBuffers(egl_display, egl_surface) || (reset_status && reset_status() != GL_NO_ERROR)) {
        fprintf(stderr, "shader-host: the GPU context is lost\n");
        return 3;
      }
      if (stats) fprintf(stderr, "shader-host: frame %d\n", frame);
    }
    while (wl_display_prepare_read(display) != 0) wl_display_dispatch_pending(display);
    wl_display_flush(display);
    struct pollfd fds[] = {{wl_display_get_fd(display), POLLIN, 0}, {tfd, POLLIN, 0}};
    if (poll(fds, 2, -1) < 0) {
      wl_display_cancel_read(display);
      if (errno == EINTR) continue;
      break;
    }
    if (fds[0].revents & POLLIN) wl_display_read_events(display);
    else wl_display_cancel_read(display);
    if (fds[0].revents & (POLLERR | POLLHUP)) break;
    wl_display_dispatch_pending(display);
    if (fds[1].revents & POLLIN) {
      uint64_t ticks;
      if (read(tfd, &ticks, sizeof ticks) > 0) due = 1;
    }
  }
  return 0;
}
