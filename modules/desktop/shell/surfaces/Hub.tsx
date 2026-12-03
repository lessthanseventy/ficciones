// The right-hand hub: a column of cards beside the right edge — notification history grouped
// by app. Opens when the pointer parks on the right edge (a 2px hot
// strip), on Super+N, or `astal-shell toggle hub`; closes on Esc / q or a click outside.
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import Hyprland from "gi://AstalHyprland"
import { moveToFocusedMonitor } from "../lib/monitors"
import { createComputed, createRoot, createState } from "ags"
import { capturing } from "../lib/capture"
import { timeout } from "ags/time"
import { queryAsync } from "../lib/hyprsock"
import { Panel } from "../lib/tui"
import { NoticeCard, groups, clearAll } from "./Notifications"
import { VList } from "../lib/vlist"
import { Toggles } from "../panes/Toggles"
import { isFullscreen } from "../lib/hypr"
import { deckVisible } from "./Deck"
import { armClickaway, closeAny, disarmClickaway, clickawayField } from "./Clickaway"
import { setting } from "../lib/settings"
import { closeKeys } from "../lib/keys"
import { MACHINE_ACTIONS, runMachine, running, output } from "../lib/machine"


// The history is a virtualised list (lib/vlist): only the cards on screen exist as widgets,
// however long the backlog — ags's For built one per notice and detached/reattached them all
// on every change, which was the lag at a few thousand.
function History() {
  const head = groups((gs) => {
    const n = gs.reduce((a, g) => a + g.count, 0)
    return `${n} ${n === 1 ? "notice" : "notices"}${gs.length < n ? ` · ${gs.length} distinct` : ""}`
  })
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={0}>
      <box spacing={8} cssClasses={["hub-head"]}>
        <label cssClasses={["k"]} label={head} hexpand xalign={0} />
        <button cssClasses={["act"]} onClicked={clearAll}><label label="clear all" /></button>
      </box>
      <scrolledwindow cssClasses={["history"]} hscrollbarPolicy={Gtk.PolicyType.NEVER} vscrollbarPolicy={Gtk.PolicyType.AUTOMATIC} overlayScrolling={false} propagateNaturalHeight>
        <VList
          items={groups}
          id={(g) => g.key}
          equal={(a, b) => a.count === b.count && a.head.id === b.head.id}
          render={(g) => (<NoticeCard g={g} />) as Gtk.Widget}
        />
      </scrolledwindow>
      <label cssClasses={["dim"]} label="all quiet" visible={groups((gs) => gs.length === 0)} xalign={0} />
    </box>
  )
}

const [machineSel, setMachineSel] = createState(0)

let hubWin: Astal.Window | null = null
/** True while the hub is up — the toast window hides itself so the two never overlap. */
export const [hubOpen, setHubOpen] = createState(false)
export function showHub(on?: Gdk.Monitor) {
  // built on first open, in a root of its own: a keybind runs outside main()'s scope
  if (!hubWin) createRoot(() => Hub())
  if (!hubWin) return
  // one panel at a time: the clickaway holds a single closer
  closeAny()
  setMachineSel(0)
  moveToFocusedMonitor(hubWin, on)
  hubWin.keymode = Astal.Keymode.EXCLUSIVE
  hubWin.visible = true
  armClickaway(() => hideHub())
}
export function hideHub() {
  if (hubWin) { hubWin.visible = false; hubWin.keymode = Astal.Keymode.NONE }
  disarmClickaway()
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

export default function Hub() {
  const keys = closeKeys({
    close: hideHub,
    q: true,
    onKey: (kv) => {
      const n = MACHINE_ACTIONS.length
      if (n === 0) return false
      if (kv === Gdk.KEY_j || kv === Gdk.KEY_Down) {
        setMachineSel((s) => (s + 1) % n)
        return true
      }
      if (kv === Gdk.KEY_k || kv === Gdk.KEY_Up) {
        setMachineSel((s) => (s + n - 1) % n)
        return true
      }
      if (kv === Gdk.KEY_Return || kv === Gdk.KEY_KP_Enter) {
        void runMachine(MACHINE_ACTIONS[machineSel.peek()].id)
        return true
      }
      return false
    },
  })
  return (
    <window
      $={(self) => {
        hubWin = self
        self.add_controller(keys)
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
      <box cssClasses={["sheet", "right"]} orientation={Gtk.Orientation.VERTICAL} widthRequest={420} hexpand={false} halign={Gtk.Align.END}>
        <Panel title={"\u{f009a}  NOTIFICATIONS"} cssClasses={["card", "card-notices"]}><History /></Panel>
        <Panel title={"\u{f0493}  MACHINE"} cssClasses={["card", "card-machine"]} spacing={2}>
          {MACHINE_ACTIONS.map((a, i) => (
            <button
              cssClasses={createComputed(() => ["toggle", ...(running().has(a.id) ? ["chip"] : []), ...(machineSel() === i ? ["sel"] : [])])}
              sensitive={running((r) => !r.has(a.id))}
              tooltipText={a.does}
              onClicked={() => void runMachine(a.id)}
            >
              <box spacing={8}>
                <label label={running((r) => (r.has(a.id) ? "…" : "▸"))} />
                <label label={a.label} xalign={0} hexpand />
                <label cssClasses={["dim", "sm"]} label={a.does.split(";")[0]} />
              </box>
            </button>
          ))}
          <label
            cssClasses={output((o) => ["sm", "machine-out", ...(o.ok === false ? ["failed"] : [])])}
            label={output((o) => o.lines.join("\n"))}
            visible={output((o) => o.lines.length > 0)}
            xalign={0}
            wrap
            maxWidthChars={48}
          />
        </Panel>
        <box vexpand />
        <label cssClasses={["dim", "sm"]} label="j/k pick a machine action · Enter runs · Esc closes" xalign={0} />
        {/* the quick five, pinned to the bottom; the full set is the dashboard's */}
        <Panel title={"\u{f0493}  TOGGLES"} cssClasses={["card", "card-toggles"]}><Toggles perRow={5} only={["wifi", "bt", "dnd", "awake", "night"]} /></Panel>
      </box>
      </box>
    </window>
  )
}
