// Settings: every preference the shell has, over lib/settings.ts (~/.config/ficciones/shell.json).
// Super+Comma, Super+Shift+click on the Aleph in the corner, or `astal-shell toggle settings [SECTION]`;
// Esc closes. Each control writes its setting and the shell follows at once.
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import { moveToFocusedMonitor } from "../lib/monitors"
import { createState, createRoot } from "ags"
import { Panel } from "../lib/tui"
import { duration } from "../lib/format"
import { closeKeys } from "../lib/keys"
import { clickawayField } from "./Clickaway"
import { setting, setSetting, PATH, type NumberKey, type BoolKey } from "../lib/settings"
import { Chip, toggleIn } from "../panes/SettingsControls"
import { HackPicker, fillHacks, focusSearch, syncPreview } from "../panes/HackPicker"
import { MODE_NAMES, backdropMode, setBackdrop } from "./Backdrop"
import { SOURCES, source } from "../lib/rotation-core"
import { theme, setTheme, THEMES } from "../lib/theme"
import { PREVIEWS } from "../lib/themes"
import { previewMarkup } from "../lib/themePreview"
import { crt, setCrt, MODES as CRT_MODES } from "../lib/crt"

let win: Astal.Window | null = null
const SECTIONS = ["backdrop", "look", "notifications", "feel"] as const
const [section, setSection] = createState<(typeof SECTIONS)[number]>("backdrop")
const [advanced, setAdvanced] = createState(false)

const syncPreviewNow = () => syncPreview(!!win?.visible && section.peek() === "backdrop" && advanced.peek())
section.subscribe(syncPreviewNow)
advanced.subscribe(syncPreviewNow)

/** Open (on `sec` when named) or close the surface. */
export function toggleSettings(sec?: string) {
  // built on first open, in a root of its own: a keybind runs outside main()'s scope
  if (!win) createRoot(() => Settings())
  if (!win) return
  if ((SECTIONS as readonly string[]).includes(sec ?? "")) setSection(sec as (typeof SECTIONS)[number])
  if (win.visible && !sec) return void (win.visible = false)
  moveToFocusedMonitor(win)
  fillHacks(syncPreviewNow)
  win.visible = true
  focusSearch()
}

/** A setting's row: what it is on the left, its control on the right. */
function Row({ label, hint, children }: { label: string; hint?: string; children: JSX.Element | JSX.Element[] }) {
  return (
    <box cssClasses={["set-row"]} spacing={16}>
      <box orientation={Gtk.Orientation.VERTICAL} cssClasses={["set-label"]} valign={Gtk.Align.START}>
        <label cssClasses={["k"]} label={label} xalign={0} />
        {hint ? <label cssClasses={["dim", "sm"]} label={hint} xalign={0} wrap maxWidthChars={22} /> : <box />}
      </box>
      <box hexpand>{children}</box>
    </box>
  )
}

/** A section's fine-grained rows, behind one chip: one level for every section, closed at first. */
function Advanced({ children }: { children: JSX.Element | JSX.Element[] }) {
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={10}>
      <box>
        <Chip label={advanced((a) => (a ? "▾ advanced" : "▸ advanced"))} on={advanced} onClicked={() => setAdvanced(!advanced.peek())} />
      </box>
      <box orientation={Gtk.Orientation.VERTICAL} spacing={10} visible={advanced}>{children}</box>
    </box>
  )
}

const flow = (children: JSX.Element[], perLine = 7) => (
  <Gtk.FlowBox selectionMode={Gtk.SelectionMode.NONE} maxChildrenPerLine={perLine} minChildrenPerLine={1} columnSpacing={4} rowSpacing={4} homogeneous hexpand>
    {children}
  </Gtk.FlowBox>
)

/** − value +, stepping a number setting through `stops` (a value between two stops goes to the next) */
function Stepper({ k, stops, fmt }: { k: NumberKey; stops: number[]; fmt: (n: number) => string }) {
  const step = (dir: 1 | -1) => {
    const now = setting(k).peek()
    const next = dir > 0 ? stops.find((t) => t > now + 1e-9) : [...stops].reverse().find((t) => t < now - 1e-9)
    if (next !== undefined) setSetting(k, next)
  }
  return (
    <box spacing={8} valign={Gtk.Align.START}>
      <button cssClasses={["toggle", "set-step"]} onClicked={() => step(-1)}><label label="−" /></button>
      <label cssClasses={["set-value"]} label={setting(k)(fmt)} widthChars={9} />
      <button cssClasses={["toggle", "set-step"]} onClicked={() => step(1)}><label label="+" /></button>
    </box>
  )
}
const range = (from: number, to: number, by: number) => Array.from({ length: Math.round((to - from) / by) + 1 }, (_, i) => +(from + i * by).toFixed(4))
const OnOff = ({ k }: { k: BoolKey }) => (
  <box valign={Gtk.Align.START}>
    <Chip label={setting(k)((v) => (v ? "on" : "off"))} on={setting(k)} onClicked={() => setSetting(k, !setting(k).peek())} />
  </box>
)

function Backdrop() {
  const startup = setting("backdrop.startup")
  const ambientsOff = setting("backdrop.ambientsOff")
  const live = backdropMode((m) => m !== "photo")
  const choose = (m: "photo" | "random") => { setSetting("backdrop.startup", m); setBackdrop(m) }
  const startChips = ["photo", "random", ...MODE_NAMES].map((m) => (
    <Chip label={m} on={startup((s) => s === m)} onClicked={() => setSetting("backdrop.startup", m)} />
  ))
  const ambientChips = MODE_NAMES.map((m) => (
    <Chip label={m} on={ambientsOff((o) => !o.includes(m))} onClicked={() => toggleIn("backdrop.ambientsOff", m)} />
  ))
  return (
    <Panel title="BACKDROP" cssClasses={["set-section"]} spacing={10} visible={section((s) => s === "backdrop")}>
      <Row label="backdrop" hint="now and at login; live is the ambients and screensaver hacks, in turn">
        {flow([
          <Chip label="photo" on={live((l) => !l)} onClicked={() => choose("photo")} />,
          <Chip label="live" on={live} onClicked={() => choose("random")} />,
        ])}
      </Row>
      <Row label="changes every" hint="then the next photo, or the next ambient or hack">
        <box visible={live((l) => !l)}>
          <Stepper k="wallpaper.rotateMinutes" stops={[1, 2, 5, 10, 15, 30, 60, 120, 240]} fmt={(n) => (n < 60 ? `${n} min` : `${n / 60} h`)} />
        </box>
        <box visible={live}>
          <Stepper k="backdrop.rotateSeconds" stops={[10, 30, 60, 90, 120, 300, 600, 1800]} fmt={(n) => duration(n, "words")} />
        </box>
      </Row>
      <Advanced>
        <Row label="at login" hint="photo, the rotation, or one ambient held">{flow(startChips)}</Row>
        <Row label="ambients" hint="in the rotation; off ones can still be held">{flow(ambientChips)}</Row>
        <Row label="source" hint="what rotates beside the ambients: xscreensaver hacks (software GL through an X server: about half a core, the whole monitor repainted every frame), GLSL shaders (on the GPU, no X server), or both">
          {flow(SOURCES.map((s) => (
            <Chip label={s} on={setting("backdrop.source")((v) => source(v) === s)} onClicked={() => setSetting("backdrop.source", s)} />
          )))}
        </Row>
        <Row label="every hack" hint="Live rotates only the hacks measured light and off the GPU (xss-safe.tsv); on, all of them">
          <OnOff k="backdrop.everyHack" />
        </Row>
        <Row label="frame rate" hint="frames a second at most for a hack or a shader, from the next one; fewer is fewer repaints, and a slower hack">
          <Stepper k="backdrop.hackHz" stops={[5, 10, 15, 20, 30, 60]} fmt={(n) => `${n} Hz`} />
        </Row>
        <Row label="sharpness" hint="a hack or a shader drawn at this size, stretched; smaller is smoother, softer">
          <Stepper k="backdrop.hackScale" stops={[0.25, 0.33, 0.5, 0.67, 0.75, 1]} fmt={(n) => `${Math.round(n * 100)} %`} />
        </Row>
        <Row label="ambient smoothness" hint="how often the smooth ambients step; costs CPU">
          <Stepper k="backdrop.smoothHz" stops={[10, 15, 20, 25, 30]} fmt={(n) => `${n} Hz`} />
        </Row>
        <Row label="spectrum" hint="the sound as bars along the foot, over whatever the backdrop shows">
          <OnOff k="backdrop.spectrum" />
        </Row>
        <Row label="spectrum height" hint="the tallest bar, as a share of the monitor">
          <Stepper k="backdrop.spectrumHeight" stops={[0.1, 0.15, 0.25, 0.33, 0.5]} fmt={(n) => `${Math.round(n * 100)} %`} />
        </Row>
        <Row label="spectrum strength" hint="how solid the bars are over the backdrop">
          <Stepper k="backdrop.spectrumOpacity" stops={[0.15, 0.25, 0.35, 0.45, 0.6, 0.8, 1]} fmt={(n) => `${Math.round(n * 100)} %`} />
        </Row>
        <Row label="hacks" hint="pick one to watch it; ✓ puts it in the rotation">
          <HackPicker />
        </Row>
      </Advanced>
    </Panel>
  )
}

function Look() {
  return (
    <Panel title="LOOK" cssClasses={["set-section"]} spacing={10} visible={section((s) => s === "look")}>
      <Row label="screens" hint="mirror starts at the next login; Ctrl+Super+Shift+O breaks it and sends a window over">
        {flow([true, false].map((m) => (
          <Chip label={m ? "mirror" : "separate"} on={setting("display.mirror")((v) => v === m)} onClicked={() => setSetting("display.mirror", m)} />
        )))}
      </Row>
      <Row label="theme" hint="every app follows; Super+Shift+P flips light and dark">
        {flow(THEMES.map((t) => (
          <button cssClasses={theme((c) => ["toggle", "set-chip", ...(c === t ? ["chip"] : [])])} onClicked={() => setTheme(t)}>
            <label useMarkup label={previewMarkup(t, PREVIEWS[t])} />
          </button>
        )), 2)}
      </Row>
      <Row label="glass" hint="see-through windows; a playing video makes them opaque"><OnOff k="look.glass" /></Row>
      <Row label="crt" hint="scanlines over the whole screen; costs GPU">
        {flow(CRT_MODES.map((m) => <Chip label={m} on={crt((c) => c === m)} onClicked={() => setCrt(m)} />))}
      </Row>
      <Row label="night light" hint="warmer screen at sunset, back at sunrise"><OnOff k="look.nightFollowsSun" /></Row>
      <Advanced>
        <Row label="border keeps turning" hint="off, the focus gradient turns once when a window takes focus; on, every frame is redrawn for ever: about a fifth of a core, more on battery or a weak GPU">
          <OnOff k="look.borderLoop" />
        </Row>
        <Row label="glass opacity" hint="how solid a glass window is">
          <Stepper k="look.glassOpacity" stops={range(0.5, 1, 0.05)} fmt={(n) => `${Math.round(n * 100)} %`} />
        </Row>
        <Row label="night warmth" hint="lower is warmer">
          <Stepper k="look.nightKelvin" stops={range(2500, 6500, 250)} fmt={(n) => `${n} K`} />
        </Row>
      </Advanced>
    </Panel>
  )
}

const ms = (n: number) => (n >= 1000 ? `${+(n / 1000).toFixed(2)} s` : `${n} ms`)

function Notifications() {
  return (
    <Panel title="NOTIFICATIONS" cssClasses={["set-section"]} spacing={10} visible={section((s) => s === "notifications")}>
      <Row label="do not disturb" hint="no toasts; notices still land in the hub"><OnOff k="notify.dnd" /></Row>
      <Advanced>
        <Row label="toast time" hint="unless the sender sets one; critical stays until clicked">
          <Stepper k="notify.toastSeconds" stops={[2, 3, 4, 5, 6, 8, 10, 15, 20, 30, 60]} fmt={(n) => `${n} s`} />
        </Row>
        <Row label="toasts at once" hint="more wait in the hub">
          <Stepper k="notify.maxToasts" stops={range(1, 10, 1)} fmt={(n) => `${n}`} />
        </Row>
      </Advanced>
    </Panel>
  )
}

function Feel() {
  return (
    <Panel title="FEEL" cssClasses={["set-section"]} spacing={10} visible={section((s) => s === "feel")}>
      <Row label="stay awake" hint="no idle lock, screen-off or suspend"><OnOff k="power.awake" /></Row>
      <Row label="sound effects" hint="a short sound for a session that waits, a landing, a timer's end; do not disturb mutes it"><OnOff k="sound.sfx" /></Row>
      <Advanced>
        <Row label="hover to open" hint="resting on a bar item before its card opens">
          <Stepper k="feel.hoverDwellMs" stops={range(0, 1500, 100)} fmt={ms} />
        </Row>
        <Row label="Super+hover" hint="resting on a rail workspace with Super held before its windows show">
          <Stepper k="feel.superHoverMs" stops={range(0, 1500, 50)} fmt={ms} />
        </Row>
        <Row label="card grace" hint="a card stays this long after the pointer leaves">
          <Stepper k="feel.hoverGraceMs" stops={range(0, 1500, 50)} fmt={ms} />
        </Row>
        <Row label="hot edge" hint="parked on the right edge this long opens the hub">
          <Stepper k="feel.hotEdgeMs" stops={range(100, 2000, 100)} fmt={ms} />
        </Row>
        <Row label="osd" hint="how long volume and brightness stay on screen">
          <Stepper k="feel.osdHoldMs" stops={range(400, 4000, 200)} fmt={ms} />
        </Row>
        <Row label="audio bars" hint="the rail's visualiser while sound plays; its whole CPU cost">
          <Stepper k="sound.vizFps" stops={[5, 10, 15, 20, 30, 45, 60]} fmt={(n) => `${n} fps`} />
        </Row>
        <Row label="bar count" hint="bars per channel in the visualiser">
          <Stepper k="sound.vizBars" stops={[8, 12, 16, 24, 32, 48]} fmt={(n) => `${n}`} />
        </Row>
      </Advanced>
    </Panel>
  )
}

export default function Settings() {
  return (
    <window
      $={(self) => {
        win = self
        self.connect("notify::visible", syncPreviewNow)
        // capture: Esc closes before the focused filter can take it
        // j/k step the sections unless the focus is a text field (the hack search takes them as letters)
        self.add_controller(closeKeys({
          close: () => (self.visible = false),
          capture: true,
          onKey: (kv, mods) => {
            if (mods & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.ALT_MASK | Gdk.ModifierType.SUPER_MASK)) return false
            if (kv !== Gdk.KEY_j && kv !== Gdk.KEY_k) return false
            if (self.get_focus() instanceof Gtk.Editable) return false
            const i = SECTIONS.indexOf(section.peek())
            setSection(SECTIONS[(i + (kv === Gdk.KEY_j ? 1 : SECTIONS.length - 1)) % SECTIONS.length])
            return true
          },
        }))
      }}
      visible={false}
      cssClasses={["settings"]}
      namespace="astal-shell-settings"
      name="settings"
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.EXCLUSIVE}
      exclusivity={Astal.Exclusivity.IGNORE}
      anchor={Astal.WindowAnchor.TOP | Astal.WindowAnchor.LEFT | Astal.WindowAnchor.BOTTOM | Astal.WindowAnchor.RIGHT}
      application={app}
    >
      <overlay>
        <box cssClasses={["clickaway-field"]} hexpand vexpand $={(self) => clickawayField(self, () => (win!.visible = false))} />
        <box $type="overlay" halign={Gtk.Align.CENTER} valign={Gtk.Align.START} marginTop={60} marginBottom={60}>
      <Panel title={`SETTINGS · ${PATH.replace(/^\/home\/[^/]+/, "~")} · j/k section · Esc close`} cssClasses={["settings-pane", "focused"]}>
        <box spacing={16}>
          <box orientation={Gtk.Orientation.VERTICAL} spacing={4} cssClasses={["set-nav"]} valign={Gtk.Align.START}>
            {SECTIONS.map((s) => <Chip label={s} on={section((c) => c === s)} onClicked={() => setSection(s)} />)}
          </box>
          {/* the overlay gives the pane the monitor's height at most; past that the rows scroll */}
          <scrolledwindow hexpand hscrollbarPolicy={Gtk.PolicyType.NEVER} overlayScrolling={false} propagateNaturalHeight propagateNaturalWidth>
            <box orientation={Gtk.Orientation.VERTICAL}>
              <Backdrop />
              <Look />
              <Notifications />
              <Feel />
            </box>
          </scrolledwindow>
        </box>
      </Panel>
        </box>
      </overlay>
    </window>
  )
}
