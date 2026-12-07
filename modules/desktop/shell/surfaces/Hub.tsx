// Funes's home: a column beside the right edge — his face, what waits on you, his chat (his transcript
// as text blocks with an entry into his tmux session, `tmux -L funes`, kept up by the funes unit; Ctrl+T
// swaps in a terminal attached to it) and the last few notices from apps. Opens when the pointer parks
// on the right edge (a 2px hot strip), on Super+N, or `astal-shell toggle hub`; Super+M / `toggle funes`
// opens it with the entry focused. Closes on Esc / q outside the chat, or a click outside; closing
// detaches the terminal client and the session runs on.
// A gjs without VTE for GTK4 gets a kitty attached to the session instead.
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import GLib from "gi://GLib?version=2.0"
import type Gio from "gi://Gio?version=2.0"
import Pango from "gi://Pango?version=1.0"
import Hyprland from "gi://AstalHyprland"
import { moveToFocusedMonitor } from "../lib/monitors"
import { For, createComputed, createRoot, createState } from "ags"
import { capturing } from "../lib/capture"
import { timeout } from "ags/time"
import { queryAsync } from "../lib/hyprsock"
import { Panel } from "../lib/tui"
import { NoticeCard, groups, needsYou } from "./Notifications"
import { isFullscreen } from "../lib/hypr"
import { deckVisible } from "./Deck"
import { armClickaway, closeAny, disarmClickaway, clickawayField } from "./Clickaway"
import { setting } from "../lib/settings"
import { closeKeys } from "../lib/keys"
import { outside } from "../lib/launch"
import { ROLE } from "../lib/palette"
import { board } from "../lib/board"
import { rows } from "../lib/orchestrator-core"
import { run as runAction } from "../lib/needs"
import { goToArena } from "../lib/sessions"
import { itemArgs } from "../lib/sessions-core"
import { turns, sendToFunes, startFunesChat } from "../lib/funes-chat"
import type { Turn } from "../lib/funes-chat-core"
import FunesFace from "../panes/FunesFace"

const ATTACH = ["tmux", "-L", "funes", "attach-session", "-t", "funes"]
const FROM_APPS = 5

// The typelib is imported by a name tsc cannot follow: the gate's `ags types` reads the installed
// ags, which has no VTE until a switch has put this package's in place.
const VTE = "gi://Vte?version=3.91"
type Terminal = Gtk.Widget & {
  spawn_async(pty: number, cwd: string, argv: string[], env: string[] | null, flags: GLib.SpawnFlags, setup: null, timeout: number,
    cancel: Gio.Cancellable | null, done: (t: unknown, pid: number, err: GLib.Error | null) => void): void
  feed(data: Uint8Array): void
  reset(clearTabstops: boolean, clearHistory: boolean): void
  set_font(font: Pango.FontDescription): void
  set_colors(fg: Gdk.RGBA, bg: Gdk.RGBA, palette: Gdk.RGBA[] | null): void
  connect(signal: "child-exited", done: () => void): number
}
type Vte = { Terminal: new () => Terminal; PtyFlags: { DEFAULT: number } }
let vte: Vte | null | undefined

async function loadVte(): Promise<Vte | null> {
  if (vte === undefined) {
    try { vte = (await import(VTE)).default as Vte } catch (e) { console.error("funes: no VTE, falling back to kitty:", String(e)); vte = null }
  }
  return vte
}

let hubWin: Astal.Window | null = null
let chatStack: Gtk.Stack | null = null
let blocks: Gtk.Widget | null = null
let entry: Gtk.Entry | null = null
let scroller: Gtk.ScrolledWindow | null = null

let term: Terminal | null = null
let pid = 0
let attached = false
let onTerm = false
/** True while the home is up — the toast window hides itself so the two never overlap. */
export const [hubOpen, setHubOpen] = createState(false)

const rgba = (hex: string) => { const c = new Gdk.RGBA(); c.parse(hex); return c }
const say = (line: string) => term?.feed(new TextEncoder().encode(`\r\n\x1b[2m${line}\x1b[0m\r\n`))

function attach(v: Vte) {
  if (!term) return
  term.reset(true, true)
  term.set_colors(rgba(ROLE.body), rgba(ROLE.ground), null)
  term.spawn_async(v.PtyFlags.DEFAULT, GLib.get_home_dir(), ATTACH, null, GLib.SpawnFlags.SEARCH_PATH, null, -1, null, (_t, p, err) => {
    if (err) say(`funes: ${err.message}`)
    else pid = p
  })
}

function chatTerminal(v: Vte): Terminal {
  if (term) return term
  const t = new v.Terminal()
  term = t
  t.hexpand = t.vexpand = true
  t.set_font(Pango.FontDescription.from_string("ComicShannsMono Nerd Font Mono 11"))
  t.connect("child-exited", () => {
    pid = 0
    if (hubWin?.visible) say("funes: not attached. Is its unit up? systemctl --user status funes")
  })
  chatStack?.add_child(t)
  return t
}

function showBlocks(focus: boolean) {
  if (blocks) chatStack?.set_visible_child(blocks)
  onTerm = false
  if (focus) entry?.grab_focus()
}

/** The raw terminal, attached on first use after the home opens: a prompt or a long tool output is seen here. */
async function showTerm() {
  const v = await loadVte()
  if (!hubWin?.visible) return
  if (!v) return void outside(["kitty", "--class=ficciones.funes", ...ATTACH]).catch((e) => console.error("funes:", String(e)))
  const t = chatTerminal(v)
  if (!attached) { attached = true; attach(v) }
  chatStack?.set_visible_child(t)
  onTerm = true
  t.grab_focus()
}

/** Start reading the transcript once the home is up, and give the entry (or the terminal) the keys when asked. */
function startChat(focus: boolean) {
  startFunesChat()
  if (!focus) return
  if (onTerm) term?.grab_focus()
  else entry?.grab_focus()
}

const scrollToEnd = () => timeout(50, () => { const a = scroller?.vadjustment; if (a) a.value = a.upper - a.page_size })

export function showHub(on?: Gdk.Monitor, chat = false) {
  // built on first open, in a root of its own: a keybind runs outside main()'s scope
  if (!hubWin) createRoot(() => Hub())
  if (!hubWin) return
  // one panel at a time: the clickaway holds a single closer
  closeAny()
  moveToFocusedMonitor(hubWin, on)
  hubWin.keymode = Astal.Keymode.EXCLUSIVE
  hubWin.visible = true
  armClickaway(() => hideHub())
  startChat(chat)
}
export function hideHub() {
  if (hubWin) { hubWin.visible = false; hubWin.keymode = Astal.Keymode.NONE }
  disarmClickaway()
  // SIGHUP is a detach to a tmux client: the session keeps running
  if (pid) GLib.spawn_command_line_async(`kill -HUP ${pid}`)
  pid = 0
  attached = false
  showBlocks(false)
}
/** Super+M: open the home with the chat entry focused, or focus it when the home is already up. */
export function openFunes() {
  if (hubWin?.visible) startChat(true)
  else showHub(undefined, true)
}
// a screenshot tool above the panel needs the keys (Esc is its cancel); the panel stays up to be shot
capturing.subscribe(() => { if (hubWin?.visible) hubWin.keymode = capturing.peek() ? Astal.Keymode.NONE : Astal.Keymode.EXCLUSIVE })
export function toggleHub() {
  if (hubWin?.visible) hideHub()
  else showHub()
}

/**
 * The hot edge: the pointer parked within 2px of a monitor's right edge for feel.hotEdgeMs opens the
 * hub on that monitor. Polled from Hyprland's socket at 2 Hz — a layer surface for the strip
 * would not shrink below 200px and swallowed clicks. No faster: Hyprland logs every connection,
 * and at 5 Hz these were most of a log that grew by 75 MB a day.
 *
 * The BARS are excluded: the bar's own right end holds the gauges, battery and agents, whose
 * popovers you reach by parking the pointer there — exactly the gesture that armed the edge.
 * The edge is the MAIN area between them.
 */
// $bar-height in style/_tokens.scss — the top bar and the deck's bottom row are both one bar tall.
const BAR_H = 36

export function startHotEdge() {
  let since = 0
  let armedFor: string | null = null
  // Hyprland has no pointer-motion event, so the cursor is read: 2/s within NEAR px of a monitor
  // edge, 1/s elsewhere.
  const NEAR = 50
  const step = async (): Promise<number> => {
    let x = 0, y = 0
    try { [x, y] = (await queryAsync("cursorpos")).split(",").map((v) => Number(v.trim())) } catch { return 1000 }
    const mons = Hyprland.get_default().get_monitors()
    const near = mons.some((m) => {
      const w = m.width / m.scale, h = m.height / m.scale
      return x >= m.x - NEAR && x < m.x + w + NEAR && y >= m.y - NEAR && y < m.y + h + NEAR
        && (x < m.x + NEAR || x >= m.x + w - NEAR || y < m.y + NEAR || y >= m.y + h - NEAR)
    })
    const next = near ? 500 : 1000
    // open: nothing here — the hub and the deck close on Esc or a click outside, not on the
    // pointer leaving.
    // spent while open, as after a dwell: closed with the pointer still parked on the edge, it stays closed
    if (hubWin?.visible || deckVisible()) { since = Date.now() + 1e9; return next }
    // the right edge only: the deck opens on a click (Andrew, 2026-09-07: no hover for it)
    // cursorpos is in layout coordinates, a monitor's size in pixels of its mode
    const mon = mons.find((m) => {
      const w = m.width / m.scale, h = m.height / m.scale
      return x >= m.x + w - 2 && x < m.x + w && y >= m.y + BAR_H && y < m.y + h - BAR_H
    })
    // no hot edge on a monitor showing a film
    if (!mon || isFullscreen(mon.name)) { since = 0; armedFor = null; return next }
    if (armedFor !== mon.name) { armedFor = mon.name; since = Date.now(); return next }
    if (Date.now() - since >= setting("feel.hotEdgeMs").peek()) {
      since = Date.now() + 1e9   // once per visit
      showHub(app.get_monitors().find((m) => m.connector === mon.name))
    }
    return next
  }
  const loop = () => {
    step().catch((e) => { console.error("hot edge:", e); return 1000 }).then((ms) => timeout(ms, loop))
  }
  loop()
}

const turnLabel = (t: Turn) => t.kind === "you" ? `> ${t.text}` : t.kind === "tool" ? `· ${t.text}` : t.text

function Blocks() {
  turns.subscribe(scrollToEnd)
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={6} $={(self) => (blocks = self)}>
      <Gtk.ScrolledWindow vexpand hscrollbarPolicy={Gtk.PolicyType.NEVER} $={(self) => (scroller = self)}>
        <box orientation={Gtk.Orientation.VERTICAL} spacing={6} cssClasses={["funes-turns"]} valign={Gtk.Align.END}>
          <For each={turns}>
            {(t) => <label cssClasses={["turn", t.kind]} label={turnLabel(t)} xalign={0} wrap wrapMode={Pango.WrapMode.WORD_CHAR} selectable />}
          </For>
        </box>
      </Gtk.ScrolledWindow>
      <entry
        placeholderText="tell Funes · Ctrl+T terminal"
        $={(self) => (entry = self)}
        onActivate={(self) => {
          const text = self.text.trim()
          if (text === "") return
          sendToFunes(text)
          self.text = ""
        }}
      />
    </box>
  )
}

export default function Hub() {
  // built here, not at load: Notifications and this module import each other
  const fromApps = groups((gs) => gs.filter((g) => !needsYou(g.head)).slice(0, FROM_APPS))
  const waits = createComputed(() => rows(board()?.needsYou ?? []))
  const keys = closeKeys({
    close: hideHub,
    q: true,
  })
  return (
    <window
      $={(self) => {
        hubWin = self
        self.add_controller(keys)
        const swap = new Gtk.EventControllerKey({ propagationPhase: Gtk.PropagationPhase.CAPTURE })
        swap.connect("key-pressed", (_, kv, __, mods) => {
          if (kv !== Gdk.KEY_t || !(mods & Gdk.ModifierType.CONTROL_MASK)) return false
          if (onTerm) showBlocks(true)
          else void showTerm()
          return true
        })
        self.add_controller(swap)
        self.connect("notify::visible", () => setHubOpen(self.visible))
      }}
      visible={false}
      cssClasses={["hub"]}
      namespace="astal-shell-hub"
      name="hub"
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.NONE}
      exclusivity={Astal.Exclusivity.IGNORE}
      anchor={Astal.WindowAnchor.TOP | Astal.WindowAnchor.RIGHT | Astal.WindowAnchor.BOTTOM | Astal.WindowAnchor.LEFT}
      marginTop={36}
      marginLeft={48}
      application={app}
    >
      <box>
      <box
        cssClasses={["clickaway-field"]}
        hexpand
        vexpand
        $={(self) => clickawayField(self, hideHub)}
      />
      <box cssClasses={["sheet", "right", "funes-home"]} orientation={Gtk.Orientation.VERTICAL} widthRequest={560} hexpand={false} halign={Gtk.Align.END}>
        <box cssClasses={["hub-head", "funes-face"]} spacing={8}>
          <FunesFace open={hubOpen} waits={waits((r) => r.filter((w) => !w.dim).length)} />
          <label cssClasses={["k"]} label="FUNES" xalign={0} valign={Gtk.Align.END} hexpand />
        </box>
        <Panel title="WAITS ON YOU" cssClasses={["card", "card-waits"]} spacing={4}>
          <label cssClasses={["dim"]} label="nothing waits on you" xalign={0} visible={waits((r) => r.length === 0)} />
          <box cssClasses={["funes-waits"]} orientation={Gtk.Orientation.VERTICAL} spacing={6}>
            <For each={waits} id={(r) => r.id}>
              {(r) => (
                <box orientation={Gtk.Orientation.VERTICAL} spacing={2} cssClasses={r.dim ? ["need", "dim"] : ["need"]}>
                  <label label={r.text} xalign={0} wrap maxWidthChars={60} />
                  <Gtk.FlowBox selectionMode={Gtk.SelectionMode.NONE} maxChildrenPerLine={4} columnSpacing={6} rowSpacing={4} halign={Gtk.Align.END}>
                    {r.buttons.map((b) => (
                      <button cssClasses={["act", "clickable"]} tooltipText={b.label} onClicked={() => runAction(b.argv)}>
                        <label label={b.label} ellipsize={3} maxWidthChars={28} />
                      </button>
                    ))}
                    <button cssClasses={["act", "clickable"]} onClicked={() => { goToArena(itemArgs(r.ticket, board.peek()?.socket ?? null)); hideHub() }}>
                      <label label="arena" />
                    </button>
                  </Gtk.FlowBox>
                </box>
              )}
            </For>
          </box>
        </Panel>
        <Panel title="CHAT" cssClasses={["card", "card-chat"]} vexpand>
          <Gtk.Stack cssClasses={["funes-chat"]} hexpand vexpand $={(self) => (chatStack = self)}>
            <Blocks />
          </Gtk.Stack>
        </Panel>
        <Panel title={"\u{f009a}  FROM APPS"} cssClasses={["card", "card-notices"]} visible={fromApps((l) => l.length > 0)}>
          <box orientation={Gtk.Orientation.VERTICAL}>
            {/* the count and head in the id: a card holds its group as built, so a repeat rebuilds it (its ×N, and a dismiss of every id) */}
            <For each={fromApps} id={(g) => `${g.key}\u0000${g.count}\u0000${g.head.id}`}>{(g) => <NoticeCard g={g} />}</For>
          </box>
        </Panel>
      </box>
      </box>
    </window>
  )
}
