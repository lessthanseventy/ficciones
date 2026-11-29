// The backdrop: a background-layer surface per monitor. Underneath, the photo wallpaper
// (lib/wallpaper.ts — the shell IS the wallpaper daemon, no hyprpaper); on top, when zen is on,
// an ambient (MODE_NAMES) or a hack in braille with phosphor decay. `astal-shell backdrop` takes
// zen, photo, toggle, cycle, random or an ambient's name (setBackdrop).
// It earns its place purely by looking incredible (design §6).
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"
import { createComputed, createState, onCleanup, type Accessor } from "ags"
import Gdk from "gi://Gdk?version=4.0"
import { interval } from "ags/time"
import { setFastHz } from "../lib/ambient"
import { wallpaper } from "../lib/wallpaper"
import Gio from "gi://Gio"
import { showText } from "./Osd"
import { closeAny } from "./Clickaway"
import { loadHacks, rotationHacks } from "../lib/xscreensaver"
import { loadShaders } from "../lib/shaders"
import { source, type Turn } from "../lib/rotation-core"
import { Canvas, DotField, COLS, ROWS, canvases, tickMs } from "../lib/canvas"
import { fullscreenMonitors } from "../lib/hypr"
import { board } from "../lib/board"

import { setting } from "../lib/settings"

setFastHz(setting("backdrop.smoothHz").peek())

export const [zen, setZen] = createState(false)
/** What the backdrop shows: a named ambient held, "random" (the modes rotate), or the photo. */
export const MODE_NAMES = ["lorenz", "babel", "life", "boids", "rule 30", "pipes", "bonsai", "maze", "stars", "flow", "ant", "rain"] as const
export type BackdropMode = (typeof MODE_NAMES)[number] | "random" | "photo"
export const [backdropMode, setBackdropMode] = createState<BackdropMode>("photo")

const nexts: (() => void)[] = []
/** Skip every monitor to its next photo (the dashboard's "next wp"). */
export const nextWallpaper = () => nexts.forEach((n) => n())
// the lists come after the first frames: every rotating monitor picks again, from the whole pile
void Promise.all([loadHacks(), loadShaders()]).then(() => { for (const c of canvases.values()) if (c.timer && !c.hold) c.ticks = 0 })
// a hack, a shader or an ambient switched off while it is up ends its turn now, not at the next
// rotation (a held ambient stays: holding it was the explicit ask)
const offNow = () => {
  const s = source(setting("backdrop.source").peek()), hacksOff = setting("backdrop.hacksOff").peek()
  const ambientsOff = setting("backdrop.ambientsOff").peek()
  const off = (t: Turn) =>
    t.kind === "shader" ? s !== "shaders" && s !== "both" : (s !== "hacks" && s !== "both") || hacksOff.includes(t.name) || !rotationHacks().includes(t.name)
  for (const c of canvases.values()) {
    if (!c.timer) continue
    if (c.hack ? off(c.hack) : !c.hold && ambientsOff.includes(c.modes[c.idx].name)) c.wake()
  }
}
// the new rate re-times every running canvas; the step counter carries on. One asleep through a
// hack keeps its timeout: an interval in its place would end the hack on the next tick
setting("backdrop.smoothHz").subscribe(() => {
  setFastHz(setting("backdrop.smoothHz").peek())
  for (const c of canvases.values()) if (c.timer && !c.asleep) { c.timer.cancel(); c.timer = interval(tickMs(), c.step) }
})
for (const k of ["backdrop.source", "backdrop.hacksOff", "backdrop.everyHack", "backdrop.ambientsOff"] as const) setting(k).subscribe(offNow)

const ORDER: BackdropMode[] = [...MODE_NAMES, "random", "photo"]
/**
 * `zen` = random rotation on, `photo` off, `toggle` between those, `cycle` (Super+Shift+Z) steps
 * through every ambient by name, then random, then the photo; a mode name holds that one.
 */
export function setBackdrop(mode: "zen" | "photo" | "toggle" | "cycle" | BackdropMode) {
  let next: BackdropMode
  if (mode === "zen") next = "random"
  else if (mode === "toggle") next = zen.peek() ? "photo" : "random"
  else if (mode === "cycle") next = ORDER[(ORDER.indexOf(backdropMode.peek()) + 1) % ORDER.length]
  else next = mode
  const on = next !== "photo"
  for (const [, c] of canvases) {
    if (!zen.peek() || !on) c.run(on)
    c.hold = on && next !== "random"
    if (c.hold) c.jump(next)
  }
  setZen(on)
  setBackdropMode(next)
  if (mode === "cycle") showText("\u{f0e2a}  BACKDROP", next === "random" ? "random — ambients and hacks, one pile" : next === "photo" ? "photo" : next)
}

export default function Backdrop({ gdkmonitor }: { gdkmonitor: Gdk.Monitor }) {
  const canvas = new Canvas()
  const { file, next, dispose } = wallpaper()
  nexts.push(next)
  onCleanup(() => { dispose(); nexts.splice(nexts.indexOf(next), 1); for (const [w, c] of canvases) if (c === canvas) { c.run(false); canvases.delete(w); w.destroy() } })
  canvas.monitor = gdkmonitor
  // still while a fullscreen window covers the monitor, and while a gate runs
  const covered = () => canvas.setPaused(fullscreenMonitors.peek().has(gdkmonitor.connector ?? "") || board.peek()?.gating === true)
  covered()
  onCleanup(fullscreenMonitors.subscribe(covered))
  onCleanup(board.subscribe(covered))
  return (
    <window
      // layer/anchor BEFORE visible: gtk4-layer-shell fixes the level at map time, and a
      // `visible` prop that comes first maps the window on the default (TOP) level for good.
      cssClasses={["backdrop"]}
      namespace="astal-shell-backdrop"
      name={`backdrop-${gdkmonitor.connector}`}
      gdkmonitor={gdkmonitor}
      layer={Astal.Layer.BACKGROUND}
      exclusivity={Astal.Exclusivity.IGNORE}
      anchor={Astal.WindowAnchor.TOP | Astal.WindowAnchor.LEFT | Astal.WindowAnchor.RIGHT | Astal.WindowAnchor.BOTTOM}
      application={app}
      $={(self) => {
        canvases.set(self, canvas); canvas.win = self; canvas.run(zen.peek())
        // a monitor plugged in while an ambient is held holds it too
        const mode = backdropMode.peek()
        if (mode !== "photo" && mode !== "random") { canvas.hold = true; canvas.jump(mode) }
        self.visible = true
      }}
    >
      <overlay>
        <Gtk.Picture
          contentFit={Gtk.ContentFit.COVER}
          // no file while the dot field covers it: a hidden picture still decodes and holds its texture
          file={createComputed(() => { const f = file(); return !zen() && f ? Gio.File.new_for_path(f) : null }) as unknown as Accessor<Gio.File>}
          visible={zen((z) => !z)}
        />
        <box
          $type="overlay"
          orientation={Gtk.Orientation.VERTICAL}
          cssClasses={["grid"]}
          halign={Gtk.Align.CENTER}
          valign={Gtk.Align.CENTER}
          visible={zen}
          $={(self) => {
            // clicks on the bare desktop reach the backdrop: close what's open, poke whatever is running
            // any button, deliberately: every other gesture is primary-only
            const g = new Gtk.GestureClick({ button: 0 })
            g.connect("pressed", (_, __, x, y) => { closeAny(); canvas.poke(x, y, self.get_width(), self.get_height()) })
            self.add_controller(g)
          }}
        >
          <box orientation={Gtk.Orientation.VERTICAL} visible={canvas.textMode[0]}>
            {canvas.rows.map(([line]) => <label cssClasses={["gl"]} useMarkup label={line} xalign={0} />)}
          </box>
          <DotField
            visible={canvas.textMode[0]((t) => !t)}
            widthRequest={COLS * 9}
            heightRequest={ROWS * 18}
            $={(self) => { canvas.area = self; self.paint = canvas.paint }}
          />
        </box>

        <box
          $type="overlay"
          visible={zen((z) => !z)}
          $={(self) => {
            // a click on the photo closes what's open, and skips to the next one
            const g = new Gtk.GestureClick({ button: 0 })
            g.connect("pressed", () => { closeAny(); next() })
            self.add_controller(g)
          }}
        />
      </overlay>
    </window>
  )
}
