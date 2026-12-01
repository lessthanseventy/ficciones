#define _GNU_SOURCE
// Key events for a headless desktop, with the keycodes of the standard us layout. wtype builds a
// keymap of its own, so Hyprland reads its keys as other keys and no bind fires; this sends the
// evdev codes a keyboard would, with the real modifier keys held around them.
// usage: desktop-keys COMBO...   COMBO: super+shift+a, ctrl+Return, F5, or text:hello
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>
#include "virtual-keyboard-unstable-v1-client-protocol.h"

static struct wl_seat *seat;
static struct zwp_virtual_keyboard_manager_v1 *mgr;
static struct zwp_virtual_keyboard_v1 *kb;
static struct xkb_keymap *map;
static struct xkb_state *st;

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t v) {
	if (!seat && !strcmp(iface, "wl_seat")) seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
	else if (!strcmp(iface, "zwp_virtual_keyboard_manager_v1"))
		mgr = wl_registry_bind(r, name, &zwp_virtual_keyboard_manager_v1_interface, 1);
}
static void gone(void *d, struct wl_registry *r, uint32_t n) {}
static const struct wl_registry_listener rl = {global, gone};

static uint32_t now(void) {
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

static int find(xkb_keysym_t sym, int *shift) {
	for (int lvl = 0; lvl < 2; lvl++)
		for (xkb_keycode_t kc = xkb_keymap_min_keycode(map); kc <= xkb_keymap_max_keycode(map); kc++) {
			const xkb_keysym_t *s;
			if (xkb_keymap_key_get_syms_by_level(map, kc, 0, lvl, &s) == 1 && s[0] == sym) {
				*shift = lvl;
				return kc - 8;
			}
		}
	return -1;
}

static void send(int code, int down) {
	zwp_virtual_keyboard_v1_key(kb, now(), code, down);
	xkb_state_update_key(st, code + 8, down ? XKB_KEY_DOWN : XKB_KEY_UP);
	zwp_virtual_keyboard_v1_modifiers(kb, xkb_state_serialize_mods(st, XKB_STATE_MODS_DEPRESSED),
					  xkb_state_serialize_mods(st, XKB_STATE_MODS_LATCHED),
					  xkb_state_serialize_mods(st, XKB_STATE_MODS_LOCKED),
					  xkb_state_serialize_layout(st, XKB_STATE_LAYOUT_EFFECTIVE));
	wl_display_roundtrip(wl_proxy_get_display((struct wl_proxy *)kb));
	usleep(30000);
}

static int tap(const char *name, int shift_held) {
	xkb_keysym_t sym = xkb_keysym_from_name(name, XKB_KEYSYM_NO_FLAGS);
	if (sym == XKB_KEY_NoSymbol) sym = xkb_keysym_from_name(name, XKB_KEYSYM_CASE_INSENSITIVE);
	int sh = 0, code = find(sym, &sh);
	if (code < 0) { fprintf(stderr, "desktop-keys: no key %s\n", name); return 1; }
	int shift_code = find(XKB_KEY_Shift_L, &sh), extra = sh && !shift_held;
	if (code >= 0 && extra) send(shift_code, 1);
	send(code, 1);
	send(code, 0);
	if (extra) send(shift_code, 0);
	return 0;
}

int main(int argc, char **argv) {
	struct wl_display *dpy = wl_display_connect(NULL);
	if (!dpy) { fprintf(stderr, "desktop-keys: no wayland display\n"); return 1; }
	wl_registry_add_listener(wl_display_get_registry(dpy), &rl, NULL);
	wl_display_roundtrip(dpy);
	if (!seat || !mgr) { fprintf(stderr, "desktop-keys: no seat or virtual keyboard\n"); return 1; }
	struct xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
	struct xkb_rule_names names = {.layout = "us"};
	map = xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
	st = xkb_state_new(map);
	char *str = xkb_keymap_get_as_string(map, XKB_KEYMAP_FORMAT_TEXT_V1);
	size_t len = strlen(str) + 1;
	int fd = memfd_create("keymap", 0);
	ftruncate(fd, len);
	memcpy(mmap(NULL, len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0), str, len);
	kb = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(mgr, seat);
	zwp_virtual_keyboard_v1_keymap(kb, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, len);
	wl_display_roundtrip(dpy);
	usleep(250000);
	for (int i = 1; i < argc; i++) {
		char *arg = argv[i];
		if (!strncmp(arg, "text:", 5)) {
			for (char *c = arg + 5; *c; c++) {
				char n[8] = {*c, 0};
				if (*c == ' ') strcpy(n, "space");
				if (tap(n, 0)) return 1;
			}
			continue;
		}
		int mods[8], nm = 0, shift = 0;
		char *save, *part, *parts[10];
		int np = 0;
		for (part = strtok_r(arg, "+", &save); part && np < 10; part = strtok_r(NULL, "+", &save)) parts[np++] = part;
		for (int p = 0; p < np - 1; p++) {
			const char *m = parts[p];
			xkb_keysym_t ms = !strcasecmp(m, "super") || !strcasecmp(m, "logo") ? XKB_KEY_Super_L
					: !strcasecmp(m, "ctrl") || !strcasecmp(m, "control") ? XKB_KEY_Control_L
					: !strcasecmp(m, "alt") ? XKB_KEY_Alt_L
					: !strcasecmp(m, "shift") ? XKB_KEY_Shift_L : XKB_KEY_NoSymbol;
			int sh, code = ms == XKB_KEY_NoSymbol ? -1 : find(ms, &sh);
			if (code < 0) { fprintf(stderr, "desktop-keys: unknown modifier %s\n", m); return 1; }
			if (ms == XKB_KEY_Shift_L) shift = 1;
			mods[nm++] = code;
			send(code, 1);
		}
		int rc = np ? tap(parts[np - 1], shift) : 0;
		for (int k = nm - 1; k >= 0; k--) send(mods[k], 0);
		if (rc) return rc;
		usleep(120000);
	}
	usleep(150000);
	zwp_virtual_keyboard_v1_destroy(kb);
	wl_display_roundtrip(dpy);
	return 0;
}
