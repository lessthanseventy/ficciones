// The deck: the bottom of the screen. A one-line row on every monitor — pinned attention
// (critical notices, an agent waiting on you) on the left, the command log's tail through the
// middle, now-playing (transport, a marquee title, the media card in a popover) / the timer
// (its popover) on the right — and, pulled up over it (Super+C,
// a click on the activity segment), a wide drawer: the full log with source filters.
// A monitor showing a fullscreen window has no row.
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import { moveToFocusedMonitor } from "../lib/monitors"
import { For, createComputed, createState, onCleanup, type Accessor } from "ags"
import { capturing } from "../lib/capture"
import { Panel } from "../lib/tui"
import { closeKeys } from "../lib/keys"
import { VList } from "../lib/vlist"
import { log, logEvent, type Entry, type Src } from "../lib/log"
import { hhmm, duration } from "../lib/format"
import { execAsync } from "ags/process"
import { timer, left, stopTimer, startCountdown, startPomodoro, parseSpec } from "../lib/timer"
import { groups, dismissGroup, urgencyOf, needsYou, type Group } from "./Notifications"
import { fullscreenMonitors } from "../lib/hypr"
import { NowPlaying } from "../panes/NowPlaying"

import { armClickaway, disarmClickaway, closeOnPress, closeAny, clickawayField } from "./Clickaway"
import { focus, setFocus, focused, cursor, cursorOf, cycleFocus, move, jump } from "../lib/nav"
import { hoverPopover } from "../lib/hover"

const TAIL = 2 // the activity segment: the last couple of events; the drawer has the rest
const SRCS: Src[] = ["shell", "notice", "agent", "hypr", "journal", "sys"]

// ── shared derived state ──────────────────────────────────────────────────────────────────
// lazily: Notifications imports Hub imports Deck, so `groups` is not bound at our load time
let _critical: Accessor<Group[]> | null = null
const critical = () => (_critical ??= groups((gs) => gs.filter((g) => urgencyOf(g.head) === "critical" && !needsYou(g.head))))

// ── the log line, shared by row and drawer ────────────────────────────────────────────────
function Line({ e, wide = false }: { e: Entry; wide?: boolean }) {
  // the whole line on hover — the row and the drawer both ellipsize
  const full = `${hhmm(e.t)}  ${e.src}  ${e.text}${e.count > 1 ? `  ×${e.count}` : ""}`
  return (
    <box spacing={6} cssClasses={["logline", e.level]} tooltipText={full} hasTooltip>
      <label cssClasses={["lvl"]} label={e.level === "crit" ? "!" : e.level === "warn" ? "▲" : e.level === "dim" ? "·" : ""} widthChars={1} />
      <label cssClasses={["dim", "sm"]} label={hhmm(e.t)} />
      <label cssClasses={["src", `src-${e.src}`]} label={e.src} widthChars={wide ? 7 : 0} xalign={0} />
      <label cssClasses={["text"]} label={e.text} ellipsize={3} maxWidthChars={wide ? 120 : 56} xalign={0} hexpand={wide} />
      <label cssClasses={["dim", "sm"]} label={`×${e.count}`} visible={e.count > 1} />
    </box>
  )
}

// ── the row ───────────────────────────────────────────────────────────────────────────────
export function DeckRow({ gdkmonitor }: { gdkmonitor: Gdk.Monitor }) {
  const tail = log((l) => l.slice(-TAIL))
  const crit = critical()
  // the one toggle for the drawer: closeOnPress leaves the log alone (see Clickaway), so a
  // press here closes an open drawer, or closes any other panel and opens the drawer
  const click = new Gtk.GestureClick({ button: 1 })
  click.connect("pressed", () => { if (deckVisible()) hideDeck(); else showDeck(gdkmonitor) })
  let win: Astal.Window
  onCleanup(() => win.destroy())
  return (
    <window
      $={(self) => (win = self)}
      visible={fullscreenMonitors((fs) => !fs.has(gdkmonitor.connector ?? ""))}
      cssClasses={["deck"]}
      namespace="astal-shell-deck"
      name={`deck-${gdkmonitor.connector}`}
      gdkmonitor={gdkmonitor}
      exclusivity={Astal.Exclusivity.EXCLUSIVE}
      anchor={Astal.WindowAnchor.BOTTOM | Astal.WindowAnchor.LEFT | Astal.WindowAnchor.RIGHT}
      application={app}
    >
      {/* like the rail and bar: a press here closes whatever panel is open (the drawer, the hub) */}
      <box cssClasses={["deck-row"]} spacing={0} $={(self) => closeOnPress(self)}>
        {/* pinned: critical notices (up to 3, then +N), then an agent waiting — in their own
            box, since a For appends to whatever holds it */}
        <box cssClasses={["deck-pinned"]} spacing={0}>
        <For each={crit((gs) => gs.slice(0, 3))} id={(g: Group) => g.key}>
          {(g: Group) => (
            <button cssClasses={["seg", "crit"]} onClicked={() => dismissGroup(g)} tooltipText={`${g.head.body ?? ""}\n\nclick to clear`}>
              <box spacing={6}>
                <label cssClasses={["seg-app"]} label={g.head.appName || "notice"} />
                <label label={g.head.summary} ellipsize={3} maxWidthChars={36} />
                <label label={`×${g.count}`} visible={g.count > 1} />
                <label cssClasses={["seg-x"]} label={"\u{f0156}"} />
              </box>
            </button>
          )}
        </For>
        <button cssClasses={["seg", "crit"]} visible={crit((gs) => gs.length > 3)} onClicked={() => crit.peek().forEach(dismissGroup)} tooltipText="clear all">
          <label label={crit((gs) => `+${gs.length - 3}  clear all`)} />
        </button>
        </box>
        {/* the log's tail, newest on the right */}
        <box cssClasses={["deck-log", "keep-open"]} spacing={14} hexpand $={(self) => self.add_controller(click)}>
          <For each={tail} id={(e) => e.id}>{(e) => <Line e={e} />}</For>
        </box>
        {/* ambient cells */}
        <NowPlaying />
        {/* the timer is always here: idle it reads "timer" and opens the presets, running it counts */}
        <menubutton cssClasses={["cell", "deck-timer", "clickable"]} direction={Gtk.ArrowType.UP} $={(self) => hoverPopover(self, "deck")}>
          <box spacing={6}>
            <label cssClasses={timer((t) => (t ? ["cyan"] : ["dim"]))} label={timer((t) => (t?.kind === "pomodoro" ? (t.phase === "work" ? "\u{f0a3d}" : "\u{f0a3b}") : t?.kind === "alarm" ? "\u{f0021}" : "\u{f051b}"))} />
            <label cssClasses={timer((t) => (t ? ["cyan"] : ["dim"]))} label={createComputed(() => { const t = timer(), s = left(); return t ? `${duration(s)}${t.kind === "pomodoro" ? ` ${t.phase} ${t.round}` : ""}` : "timer" })} />
          </box>
          <popover cssClasses={["pop", "pop-timer", "timerpop"]}>
            <Panel title={"\u{f051b}  TIMER"} cssClasses={["card", "card-timer"]}><TimerPane /></Panel>
          </popover>
        </menubutton>
      </box>
    </window>
  )
}

// ── the drawer ────────────────────────────────────────────────────────────────────────────
let deckWin: Astal.Window | null = null
export const [deckOpen, setDeckOpen] = createState(false)

export function showDeck(on?: Gdk.Monitor) {
  if (!deckWin) return
  // one panel at a time: the clickaway holds a single closer
  closeAny()
  moveToFocusedMonitor(deckWin, on)
  deckWin.keymode = Astal.Keymode.EXCLUSIVE
  deckWin.visible = true
  armClickaway(() => hideDeck())
}
export function hideDeck() {
  if (deckWin) { deckWin.visible = false; deckWin.keymode = Astal.Keymode.NONE }
  disarmClickaway()
}
capturing.subscribe(() => { if (deckWin?.visible) deckWin.keymode = capturing.peek() ? Astal.Keymode.NONE : Astal.Keymode.EXCLUSIVE })
export function toggleDeck(on?: Gdk.Monitor) {
  if (deckWin?.visible) hideDeck()
  else showDeck(on)
}
export const deckVisible = () => !!deckWin?.visible
export const deckMonitor = () => deckWin?.gdkmonitor?.connector

// the log's filter state and shown rows live at module level so the drawer's keys reach them:
// digits 1–6 pick a source, 0 or a = all; Enter copies the line under the cursor
// the chips are tabs — one source at a time, or all (Andrew, 2026-09-07: not opt-in filters)
const [logSel, setLogSel] = createState<Src | null>(null)
const logShown = createComputed(() => { const o = logSel(); return [...log()].reverse().filter((e) => o === null || e.src === o) })
const pickSrc = (src: Src | null) => setLogSel(src)
/** the dashboard's j/k: the log's cursor, whichever pane the drawer last left focused */
export function stepLog(delta: number) {
  setFocus("LOG")
  move(delta, logShown.peek().length)
}
export function LogPane() {
  const sel = logSel, shown = logShown
  // tracked reads for the chip producers: the FILTERS pane has focus and its cursor is on chip i
  const onChip = (i: number) => focus() === "FILTERS" && cursor().FILTERS === i
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={4}>
      <box spacing={6} cssClasses={focused("FILTERS")((f) => ["deck-filters", ...(f ? ["focused"] : [])])}>
        <button cssClasses={createComputed(() => ["filter", "src-all", ...(sel() === null ? ["chip"] : ["off"]), ...(onChip(0) ? ["cursor"] : [])])} onClicked={() => pickSrc(null)}>
          <label label="all" />
        </button>
        {SRCS.map((s, i) => (
          <button cssClasses={createComputed(() => ["filter", `src-${s}`, ...(sel() === s ? ["chip"] : ["off"]), ...(onChip(i + 1) ? ["cursor"] : [])])} onClicked={() => pickSrc(s)}>
            <label label={s} />
          </button>
        ))}
        <label cssClasses={["dim", "sm"]} label={shown((l) => `${l.length}`)} hexpand xalign={1} />
      </box>
      {/* a real scrollbar with its own column, not the overlay one that fades in over the counts */}
      <scrolledwindow cssClasses={["history"]} hscrollbarPolicy={Gtk.PolicyType.NEVER} vscrollbarPolicy={Gtk.PolicyType.ALWAYS} overlayScrolling={false} vexpand>
        <VList items={shown} id={(e) => String(e.id)} equal={(a, b) => a.count === b.count} render={(e) => (<Line e={e} wide />) as Gtk.Widget} cursor={cursorOf("LOG")} />
      </scrolledwindow>
    </box>
  )
}

function TimerPane() {
  let entry: Gtk.Entry
  const go = () => { const spec = parseSpec(entry.text); if (spec) { spec.start(); entry.text = "" } }
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={6}>
      <box spacing={8} visible={timer((t) => !!t)}>
        <label cssClasses={["big", "cyan"]} label={left((s) => duration(s))} widthChars={7} xalign={0} />
        <box orientation={Gtk.Orientation.VERTICAL} hexpand>
          <label cssClasses={["prose"]} label={timer((t) => (t ? (t.kind === "pomodoro" ? `${t.phase} · round ${t.round}` : t.kind) : ""))} xalign={0} />
          <label cssClasses={["dim", "sm"]} label={timer((t) => t?.label ?? "")} xalign={0} />
        </box>
        <button cssClasses={["act", "red"]} onClicked={() => stopTimer()}><label label="stop" /></button>
      </box>
      <label cssClasses={["dim"]} label="no timer" visible={timer((t) => !t)} xalign={0} />
      <box spacing={6}>
        <button cssClasses={["act"]} onClicked={() => startCountdown(5 * 60)}><label label="5m" /></button>
        <button cssClasses={["act"]} onClicked={() => startCountdown(25 * 60)}><label label="25m" /></button>
        <button cssClasses={["act"]} onClicked={() => startCountdown(60 * 60)}><label label="1h" /></button>
        <button cssClasses={["act"]} onClicked={() => startPomodoro()}><label label="pomodoro" /></button>
      </box>
      <entry
        cssClasses={["deck-entry"]}
        placeholderText="25m · 1h10 · 14:30 · 9pm · pomo 50/10"
        $={(self) => { entry = self; self.connect("activate", go) }}
      />
    </box>
  )
}

export default function Deck() {
  // closes on Esc / q or a click outside — not on the pointer leaving. The rest is lazygit:
  // Tab / Shift+Tab cycle the pane, j/k or the arrows move its cursor, g/G jump, Enter acts
  // (LOG: copy the line), 1–6 pick a log source, 0 or a = all.
  // CAPTURE: the list widget under the pointer owns GTK focus and would swallow Tab, the
  // arrows and Enter before a bubble-phase handler on the window ever saw them
  const K = Gdk
  // FILTERS is the chip row (all + the sources): h/l along it, Enter picks the chip
  const count = () => (focus.peek() === "FILTERS" ? SRCS.length + 1 : logShown.peek().length)
  const horizontal = () => focus.peek() === "FILTERS"
  const keys = closeKeys({ close: hideDeck, q: true, capture: true, onKey: (kv, mods) => {
    const shift = !!(mods & Gdk.ModifierType.SHIFT_MASK)
    if (kv === K.KEY_Tab || kv === K.KEY_ISO_Left_Tab) { cycleFocus(kv === K.KEY_ISO_Left_Tab || shift ? -1 : 1); return true }
    const fwd = horizontal() ? [K.KEY_l, K.KEY_Right] : [K.KEY_j, K.KEY_Down]
    const back = horizontal() ? [K.KEY_h, K.KEY_Left] : [K.KEY_k, K.KEY_Up]
    if (fwd.includes(kv)) { move(1, count()); return true }
    if (back.includes(kv)) { move(-1, count()); return true }
    if (kv === K.KEY_g) { jump(0, count()); return true }
    if (kv === K.KEY_G) { jump(count() - 1, count()); return true }
    if (kv === K.KEY_Page_Down) { move(10, count()); return true }
    if (kv === K.KEY_Page_Up) { move(-10, count()); return true }
    if (kv === K.KEY_0 || kv === K.KEY_a) { pickSrc(null); return true }
    if (kv >= K.KEY_1 && kv <= K.KEY_6) { pickSrc(SRCS[kv - K.KEY_1]); return true }
    if (kv === K.KEY_Return || kv === K.KEY_KP_Enter || kv === K.KEY_space) {
      const f = focus.peek()
      if (f === "FILTERS") { const i = cursor.peek().FILTERS; pickSrc(i === 0 ? null : SRCS[i - 1]) }
      else {
        const e = logShown.peek()[cursor.peek().LOG]
        if (e) { execAsync(["wl-copy", `${hhmm(e.t)}  ${e.src}  ${e.text}`]).catch(() => {}); logEvent("shell", "log line copied", "dim") }
      }
      return true
    }
    return false
  } })
  return (
    <window
      $={(self) => {
        deckWin = self
        self.add_controller(keys)
        self.connect("notify::visible", () => setDeckOpen(self.visible))
      }}
      visible={false}
      cssClasses={["deck-drawer"]}
      namespace="astal-shell-deck-drawer"
      name="deck"
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.NONE}
      exclusivity={Astal.Exclusivity.IGNORE}
      // no bottom margin: while the drawer is up Hyprland routes no pointer input to the other
      // layers, so the window reaches down over the row and its clickaway field takes the
      // press there — a second click on the row closes
      anchor={Astal.WindowAnchor.BOTTOM | Astal.WindowAnchor.LEFT | Astal.WindowAnchor.RIGHT | Astal.WindowAnchor.TOP}
      marginTop={36}
      marginLeft={48}
      application={app}
    >
      <box orientation={Gtk.Orientation.VERTICAL}>
        <box
          cssClasses={["clickaway-field"]}
          hexpand
          vexpand
          $={(self) => clickawayField(self, hideDeck)}
        />
        <box cssClasses={["sheet", "bottom"]} spacing={12} heightRequest={400} vexpand={false} valign={Gtk.Align.END}>
          <Panel title={"\u{f0a0d}  LOG"} cssClasses={focused("LOG")((f) => ["card", "card-log", ...(f ? ["focused"] : [])])} hexpand><LogPane /></Panel>

        </box>
        <box cssClasses={["keys", "deck-keys"]} spacing={12}>
          <label label="Tab pane" /><label label="j/k move · h/l along the chips" /><label label="Enter act" /><label label="Esc close" />
        </box>
        <box cssClasses={["clickaway-field", "deck-rowfield"]} heightRequest={36} $={(self) => clickawayField(self, hideDeck)} />
      </box>
    </window>
  )
}
