import { capture, hypr } from "../lib/hypr"
import { hoverPopover, cards, useCard, type HoverPop } from "../lib/hover"
import { OrchestratorCard } from "../panes/OrchestratorCard"
import { nextUp, untilText } from "../lib/nextup"
import { kbd, layoutShort } from "../lib/kbd"
import { awake } from "../lib/awake"
import { pending } from "../lib/pending"
import Notifd from "gi://AstalNotifd"
import app from "ags/gtk4/app"
import { closeOnPress } from "./Clickaway"
import Astal from "gi://Astal?version=4.0"
import GLib from "gi://GLib"
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import Battery from "gi://AstalBattery"
import { createBinding, createComputed, createState, onCleanup } from "ags"
import { interval, type Timer } from "ags/time"
import PowerProfiles from "gi://AstalPowerProfiles"
import { external, brightness, setBrightness, stepBrightness } from "../lib/brightness"
import { Windows } from "../panes/Windows"
import { PerfCells } from "../panes/PerfCells"
import { Panel, LazyPopover } from "../lib/tui"
import { RuleV, RuleH } from "../lib/tui"
import { pct, hhmm } from "../lib/format"
import { orchestratorCell } from "../lib/orchestrator"
import { quietOsd } from "./Osd"

/** The brightness slider (lib/brightness.ts picks the backend). */
function Backlight() {
  const label = external((ext) => (ext ? "\u{f0335}  brightness · software, all screens" : "\u{f00e0}  brightness · backlight"))
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={2}>
      <box spacing={8}>
        <label cssClasses={["k", "sm"]} label={label} hexpand xalign={0} />
        <label cssClasses={["sm"]} label={brightness(pct)} />
      </box>
      <slider cssClasses={["vol"]} hexpand min={external((e) => (e ? 0.3 : 0))} value={brightness} onChangeValue={({ value: v }) => { quietOsd(); setBrightness(v) }} />
    </box>
  )
}

/** The kernel's charge limit as a fraction; 1 where the battery has none. */
function chargeLimit(): number {
  for (const b of ["BAT0", "BAT1"]) {
    try {
      const [ok, bytes] = GLib.file_get_contents(`/sys/class/power_supply/${b}/charge_control_end_threshold`)
      const n = Number(new TextDecoder().decode(bytes))
      if (ok && n > 0) return n / 100
    } catch { /* no limit on this one */ }
  }
  return 1
}

function BatteryCell() {
  const card = useCard("battery")
  const bat = Battery.get_default()
  if (!bat.isPresent) return <box />
  const profiles = PowerProfiles.get_default()
  // The bar shows charge as a share of the charge limit: at an 80% limit, 80% reads 100%.
  const CAP = chargeLimit()
  const pctA = createBinding(bat, "percentage")((p) => Math.min(1, p / CAP))
  const chg = createBinding(bat, "charging")
  // Same traffic light as the perf cells: green from 50, warn to 20, red below; charging
  // always reads green.
  const cls = createComputed(() => { const p = pctA(), c = chg(); return [c || p >= 0.5 ? "idle" : p >= 0.2 ? "busy" : "hot"] })
  const toEmpty = createBinding(bat, "timeToEmpty"), toFull = createBinding(bat, "timeToFull"), energyRate = createBinding(bat, "energyRate")
  const state = createBinding(bat, "state")
  const eta = createComputed(() => {
    const e = toEmpty(), f = toFull(), c = chg(), rate = energyRate()
    const s = c ? f : e
    // no estimate yet, as just after the plug is pulled
    if (rate < 0.5 || s <= 0 || s > 48 * 3600) return c ? "charging" : state() === Battery.State.DISCHARGING ? "on battery" : "on mains"
    return `${c ? "full in" : "empty in"} ${Math.floor(s / 3600)}h ${Math.floor((s % 3600) / 60)}m`
  })
  const active = createBinding(profiles, "activeProfile")
  // click opens (not hover — Andrew, 2026-09-05); the wheel over the cell is brightness, 5 % a notch
  const scroll = new Gtk.EventControllerScroll({ flags: Gtk.EventControllerScrollFlags.VERTICAL })
  scroll.connect("scroll", (_, __, dy) => { stepBrightness(dy > 0 ? -0.05 : 0.05); return true })
  return (
    <menubutton cssClasses={cls((c) => ["cell", "clickable", "perf", ...c])} direction={Gtk.ArrowType.DOWN} $={(self) => { card(hoverPopover(self, "bar")); self.add_controller(scroll) }}>
      <box spacing={4}>
        <label
          cssClasses={["icon"]}
          label={createComputed(() => { const p = pctA(), c = chg(); return c ? "\u{f0084}" : p >= 0.95 ? "\u{f0079}" : p >= 0.5 ? "\u{f0080}" : p >= 0.2 ? "\u{f007c}" : "\u{f008e}" })}
        />
        <label cssClasses={["num"]} label={pctA(pct)} widthChars={4} xalign={1} />
      </box>
      <LazyPopover cssClasses={["pop", "pop-power"]}>
        {() => <Panel title={"\u{f0079}  POWER"} cssClasses={["card", "card-power"]} spacing={4}>
          <box cssClasses={["row"]} spacing={12}>
            <label label={createBinding(bat, "energyRate")((r) => `${r.toFixed(1)} W`)} />
            <label cssClasses={["dim"]} label={eta} hexpand xalign={0} />
          </box>
          <RuleH />
          <Backlight />
          <RuleH />
          {profiles.get_profiles().map(({ profile }) => (
            <button
              cssClasses={active((a) => ["row", ...(a === profile ? ["chip"] : [])])}
              onClicked={() => profiles.set_active_profile(profile)}
            >
              <label label={profile} xalign={0} hexpand />
            </button>
          ))}
        </Panel>}
      </LazyPopover>
    </menubutton>
  )
}

/** Something is capturing the screen (a share, a recording): red, present only while it is. */
function RecCell() {
  // a clock for the elapsed time, ticking only while a capture runs
  const [now, setNow] = createState(Date.now())
  let t: Timer | null = null
  const tick = () => {
    if (capture.peek().count && !t) t = interval(1000, () => setNow(Date.now()))
    if (!capture.peek().count && t) { t.cancel(); t = null }
  }
  // now too: a bar built mid-recording (a monitor plugged in) hears no change
  tick()
  const off = capture.subscribe(tick)
  onCleanup(() => { off(); t?.cancel() })
  const elapsed = createComputed(() => {
    const c = capture(), n = now()
    if (!c.since) return ""
    const s = Math.floor((n - c.since) / 1000)
    return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`
  })
  return (
    <box cssClasses={["cell", "rec"]} spacing={6} visible={capture((c) => c.count > 0)} tooltipText={capture((c) => (c.who ? `the screen is being captured by ${c.who}` : "the screen is being captured"))}>
      <label cssClasses={["rec-dot"]} label="●" />
      <label cssClasses={["rec-text"]} label={capture((c) => (c.count > 1 ? `REC ×${c.count}` : "REC"))} />
      <label cssClasses={["rec-text"]} label={elapsed} widthChars={5} xalign={0} />
      <label cssClasses={["rec-who"]} label={capture((c) => c.who)} visible={capture((c) => !!c.who)} ellipsize={3} maxWidthChars={18} />
    </box>
  )
}

const orchPops = new Map<string, { pop: HoverPop; entry: () => Gtk.Entry | null }>()

/** Super+U: the focused monitor's card, its tell line focused. */
export function toggleOrchestratorCard() {
  card(false)
}

/** A needs-you notice's click: the card open on the focused monitor's bar; false when no bar has one. */
export function showOrchestratorCard(): boolean {
  return card(true)
}

function card(only: boolean): boolean {
  const o = orchPops.get(hypr.focusedMonitor?.name ?? "") ?? [...orchPops.values()][0]
  if (!o) return false
  if (!(only && o.pop.open())) o.pop.toggle()
  if (o.pop.open()) GLib.idle_add(GLib.PRIORITY_DEFAULT, () => { o.entry()?.grab_focus(); return GLib.SOURCE_REMOVE })
  return true
}

/** What waits on you and what the orchestrator is doing, in one cell; working/cap, held and paused repos beside them; a click opens its card. */
function OrchestratorCell({ connector, win }: { connector: string; win: () => Astal.Window }) {
  let pop: HoverPop
  let entry: Gtk.Entry | null = null
  return (
    <menubutton
      cssClasses={orchestratorCell((c) => ["cell", "orch", "clickable", ...(c.dim ? ["dim"] : []), ...(c.attention ? ["await"] : [])])}
      direction={Gtk.ArrowType.DOWN}
      $={(self) => {
        // the bar takes no keys, so the tell line could not be typed in without this while the card is up
        pop = hoverPopover(self, "bar", undefined, { onShow: () => { win().keymode = Astal.Keymode.EXCLUSIVE } })
        ;(self.popover as Gtk.Popover).connect("closed", () => { win().keymode = Astal.Keymode.NONE; win().set_focus(null); entry = null })
        orchPops.set(connector, { pop, entry: () => entry })
        cards.set("orchestrator", pop)
      }}
    >
      <box>
        <label label={orchestratorCell((c) => c.text)} widthChars={42} xalign={0} />
        <label cssClasses={["held"]} label={orchestratorCell((c) => c.held)} visible={orchestratorCell((c) => c.held !== "")} />
        <label label={orchestratorCell((c) => c.paused)} visible={orchestratorCell((c) => c.paused !== "")} />
      </box>
      <LazyPopover cssClasses={["pop", "pop-orch"]}>
        {() => <OrchestratorCard close={() => pop.close()} entryRef={(e) => (entry = e)} />}
      </LazyPopover>
    </menubutton>
  )
}

/** The next calendar event and the time to it — the bar's centre; pink inside ten minutes. */
function NextUpCell() {
  const [now, setNow] = createState(Date.now())
  const tick = interval(15_000, () => setNow(Date.now()))
  onCleanup(() => tick.cancel())
  const text = createComputed(() => { const n = nextUp(), t = now(); return (n ? `${n.title}  ·  ${untilText(n.at, t)}` : "") })
  const cls = createComputed(() => { const n = nextUp(), t = now(); return ["cell", "nextup", ...(n && n.at - t < 10 * 60_000 ? ["soon"] : [])] })
  return (
    <box cssClasses={cls} spacing={6} visible={nextUp((n) => !!n)} tooltipText={nextUp((n) => (n ? hhmm(n.at) : ""))}>
      <label cssClasses={["nextup-glyph"]} label={"\u{f00ed}"} />
      <label cssClasses={["nextup-text"]} label={text} ellipsize={3} widthChars={40} maxWidthChars={40} xalign={0} />
    </box>
  )
}

/** State glyphs, only when notable: caps lock, a non-default layout, dnd, the idle inhibitor. */
function StateCells() {
  const notifd = Notifd.get_default()
  const dnd = createBinding(notifd, "dontDisturb")
  const caps = kbd((k) => k.caps)
  const layout = kbd((k) => !!k.layout && layoutShort(k.layout) !== "us")
  const any = createComputed(() => { const a = caps(), b = layout(), c = dnd(), d = awake(), e = pending().length > 0; return a || b || c || d || e })
  return (
    <box cssClasses={["states"]} spacing={0}>
      <RuleV visible={any} />
      <box cssClasses={["cell", "statecell"]} spacing={3} visible={any}>
        <label cssClasses={["state", "red"]} label={"\u{f0a9b} CAPS"} visible={caps} tooltipText="caps lock is on" />
        <label cssClasses={["state", "cyan"]} label={kbd((k) => layoutShort(k.layout))} visible={layout} tooltipText={kbd((k) => k.layout)} />
        <label cssClasses={["state", "dim"]} label={"\u{f009b}"} visible={dnd} tooltipText="do not disturb" />
        <label cssClasses={["state", "amber"]} label={"\u{f0176}"} visible={awake} tooltipText="awake: idle inhibited" />
        <label cssClasses={["state", "dim"]} label={"\u{f0450}"} visible={pending((p) => p.length > 0)} tooltipText={pending((p) => `a newer build waits to move in: ${p.join(", ")}`)} />
      </box>
    </box>
  )
}

function Status() {
  return (
    <box cssClasses={["status"]} halign={Gtk.Align.END}>
      <BatteryCell />
    </box>
  )
}

export default function Bar({ gdkmonitor }: { gdkmonitor: Gdk.Monitor }) {
  let win: Astal.Window
  const { TOP, LEFT, RIGHT } = Astal.WindowAnchor

  onCleanup(() => {
    win.destroy()
    const mine = orchPops.get(gdkmonitor.connector ?? "")?.pop
    if (mine && cards.get("orchestrator") === mine) cards.delete("orchestrator")
    orchPops.delete(gdkmonitor.connector ?? "")
  })

  return (
    <window
      $={(self) => { win = self; closeOnPress(self) }}
      visible
      cssClasses={["bar"]}
      namespace="astal-shell-bar"
      name={`bar-${gdkmonitor.connector}`}
      gdkmonitor={gdkmonitor}
      exclusivity={Astal.Exclusivity.EXCLUSIVE}
      anchor={TOP | LEFT | RIGHT}
      application={app}
    >
      <box>
        <Windows connector={gdkmonitor.connector ?? ""} />
        <box hexpand />
        <OrchestratorCell connector={gdkmonitor.connector ?? ""} win={() => win} />
        <NextUpCell />
        <box hexpand />
        <StateCells />
        <RecCell />
        <PerfCells />
        <Status />
      </box>
    </window>
  )
}
