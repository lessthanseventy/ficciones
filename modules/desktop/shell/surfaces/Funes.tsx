// Funes, the rail companion: a terminal at the top of the hub attached to its tmux session
// (`tmux -L funes`, kept up by the funes unit). It attaches on the hub's first open and stays
// attached while the shell runs; a client that exits is attached again on the next open. A gjs
// without VTE for GTK4 gets a button there that opens a ghostty attached to the session instead.
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import GLib from "gi://GLib?version=2.0"
import type Gio from "gi://Gio?version=2.0"
import Pango from "gi://Pango?version=1.0"
import { Panel } from "../lib/tui"
import { outside } from "../lib/launch"
import { ROLE } from "../lib/palette"

const ATTACH = ["tmux", "-L", "funes", "attach-session", "-t", "funes"]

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
    try { vte = (await import(VTE)).default as Vte } catch (e) { console.error("funes: no VTE, falling back to ghostty:", String(e)); vte = null }
  }
  return vte
}

let slot: Gtk.Box | null = null
let term: Terminal | null = null
let fallback: Gtk.Button | null = null
let attached = false

const rgba = (hex: string) => { const c = new Gdk.RGBA(); c.parse(hex); return c }
const say = (line: string) => term?.feed(new TextEncoder().encode(`\r\n\x1b[2m${line}\x1b[0m\r\n`))

function attach(v: Vte) {
  if (!term || attached) return
  attached = true
  term.reset(true, true)
  term.set_colors(rgba(ROLE.body), rgba(ROLE.ground), null)
  term.spawn_async(v.PtyFlags.DEFAULT, GLib.get_home_dir(), ATTACH, null, GLib.SpawnFlags.SEARCH_PATH, null, -1, null, (_t, _p, err) => {
    if (err) { attached = false; say(`funes: ${err.message}`) }
  })
}

function build(v: Vte | null) {
  if (!slot) return
  if (!v) {
    fallback = new Gtk.Button({ label: "no VTE here: open Funes in ghostty", valign: Gtk.Align.START })
    fallback.connect("clicked", () => void outside(["ghostty", "--class=ficciones.funes", "-e", ...ATTACH]).catch((e) => console.error("funes:", String(e))))
    slot.append(fallback)
    return
  }
  const t = new v.Terminal()
  t.hexpand = t.vexpand = true
  t.set_font(Pango.FontDescription.from_string("ComicShannsMono Nerd Font Mono 11"))
  t.connect("child-exited", () => {
    attached = false
    say("funes: not attached. Is its unit up? systemctl --user status funes")
  })
  term = t
  slot.append(t)
}

/** On every open of the hub: attach the terminal if it is not attached, and give it the focus. */
export async function openFunes() {
  const v = await loadVte()
  if (!term && !fallback) build(v)
  if (v) attach(v)
  ;(term ?? fallback)?.grab_focus()
}

/** True while the companion's terminal is the hub's focus: every key is then its own. */
export const funesFocused = () => term?.is_focus() ?? false

/** The companion's card, the top and tallest part of the hub. */
export function FunesPane() {
  return (
    <Panel title={"\u{f075}  FUNES"} cssClasses={["card", "card-funes"]} vexpand>
      <box hexpand vexpand $={(self) => (slot = self)} />
    </Panel>
  )
}
