// Tell the house (Super+Shift+U): a one-line entry at the top of the screen. Enter runs
// `asterion -- --tell "<line>"` and closes; a refusal stays open with its reason; Esc sends nothing.
// (Super+U opened the bar's orchestrator card; the bar draws none for now, idea #3452.)
// "This is wrong" (Super+Shift+B) grabs the screen first, then asks for the sentence, and files both as a want.
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import Gio from "gi://Gio?version=2.0"
import { moveToFocusedMonitor } from "../lib/monitors"
import { createState } from "ags"
import { closeKeys } from "../lib/keys"
import { clickawayField } from "./Clickaway"
import { Panel } from "../lib/tui"
import { noteTold } from "../lib/orchestrator"
import { sendTell, type Dest, type Run } from "../lib/tell-core"
import { grab } from "../lib/capture"

let win: Astal.Window | null = null
let entry: Gtk.Entry | null = null
const [refusal, setRefusal] = createState("")
let sending = false
const [dest, setDest] = createState<Dest>("work")
let shot: string | undefined
const TITLE: Record<Dest, string> = { work: "TELL", house: "TELL HOUSE", wrong: "THIS IS WRONG" }
const PS: Record<Dest, string> = { work: "tell the orchestrator ❯", house: "tell the house ❯", wrong: "what is wrong ❯" }

export const run: Run = (argv) =>
  new Promise((resolve, reject) => {
    try {
      const p = Gio.Subprocess.new(argv, Gio.SubprocessFlags.STDERR_PIPE)
      p.communicate_utf8_async(null, null, (_, r) => {
        try { const [, , err] = p.communicate_utf8_finish(r); resolve({ code: p.get_exit_status(), err: err ?? "" }) } catch (e) { reject(e) }
      })
    } catch (e) { reject(e) }
  })

function hide() { if (win) win.visible = false }

async function send() {
  const line = entry?.text.trim() ?? ""
  if (!line || sending) return
  sending = true
  const at = Math.floor(Date.now() / 1000)
  const sent = await sendTell(line, run, dest.peek(), shot)
  sending = false
  if (!sent.ok) return setRefusal(sent.reason)
  if (dest.peek() === "work") noteTold(at)
  hide()
}

export function showTell(to: Dest = "work", withShot?: string) {
  if (!win) return
  moveToFocusedMonitor(win)
  setRefusal("")
  setDest(to)
  shot = withShot
  win.visible = true
  if (entry) { entry.text = ""; entry.grab_focus() }
}
export function toggleTell(to: Dest = "work") { if (win?.visible) hide(); else showTell(to) }
/** The screen is taken before the entry shows, so the entry is not in it. */
export async function tellWrong() {
  if (win?.visible) return hide()
  showTell("wrong", (await grab()) ?? undefined)
}

export default function Tell() {
  const onKey = (kv: number) => {
    if (kv !== Gdk.KEY_Return && kv !== Gdk.KEY_KP_Enter) return false
    void send()
    return true
  }
  return (
    <window
      $={(self) => {
        win = self
        self.add_controller(closeKeys({ close: hide, capture: true, onKey }))
      }}
      visible={false}
      cssClasses={["launcher", "tell"]}
      namespace="astal-shell-tell"
      name="tell"
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.EXCLUSIVE}
      exclusivity={Astal.Exclusivity.IGNORE}
      anchor={Astal.WindowAnchor.TOP | Astal.WindowAnchor.RIGHT | Astal.WindowAnchor.BOTTOM | Astal.WindowAnchor.LEFT}
      application={app}
    >
      <overlay>
        <box cssClasses={["clickaway-field"]} hexpand vexpand $={(self) => clickawayField(self, hide)} />
        <box $type="overlay" halign={Gtk.Align.CENTER} valign={Gtk.Align.START} marginTop={60}>
          <Panel title={dest((d) => TITLE[d])} cssClasses={["launch-pane", "focused"]} spacing={4}>
            <box cssClasses={["prompt"]} spacing={8}>
              <label cssClasses={["ps"]} label={dest((d) => PS[d])} />
              <entry $={(self) => (entry = self)} hexpand onNotifyText={() => setRefusal("")} placeholderText="" />
              <label cssClasses={["hint"]} label="Enter sends · Esc closes" />
            </box>
            <label cssClasses={["refusal"]} label={refusal} xalign={0} wrap visible={refusal((r) => r.length > 0)} />
          </Panel>
        </box>
      </overlay>
    </window>
  )
}
