import Gtk from "gi://Gtk?version=4.0"
import { createState, createComputed, createRoot } from "ags"
import { setting, setSetting } from "../lib/settings"
import { hackNames, startPreview, stopPreview } from "../lib/xscreensaver"
import { Chip, toggleIn } from "./SettingsControls"

let hackList: Gtk.Box | null = null
let shot: Gtk.Picture | null = null
let search: Gtk.Entry | null = null
const [hacks, setHacks] = createState<string[]>([])
const [picked, setPicked] = createState<string | null>(null)
const PREVIEW_W = 440, PREVIEW_H = 330

/** The picked hack runs in the preview while it can be seen (`shown`), and nothing runs while it cannot. */
export function syncPreview(shown: boolean) {
  const name = picked.peek()
  if (!shown || !name) return stopPreview()
  startPreview(name, PREVIEW_W, PREVIEW_H, (t) => shot?.set_paintable(t))
}

export const focusSearch = () => search?.grab_focus()

/** The hack rows, built once the list has loaded (it comes after startup, from xss-host); in a
 * root of their own, as they are made outside the surface's render. A row is its mark (in the
 * rotation or not) and its name, which picks it for the preview; `sync` re-evaluates the preview. */
export function fillHacks(sync: () => void) {
  if (!hackList || hackList.get_first_child() || !hackNames().length) return
  const list = hackList, off = setting("backdrop.hacksOff")
  const pick = (name: string) => {
    if (picked.peek() === name) return
    shot?.set_paintable(null)
    setPicked(name)
    sync()
  }
  setHacks(hackNames())
  createRoot(() => {
    for (const name of hackNames())
      list.append(
        <box spacing={4} name={name}>
          <button
            cssClasses={off((o) => ["toggle", "set-mark", ...(o.includes(name) ? [] : ["chip"])])}
            tooltipText="in the rotation"
            onClicked={() => toggleIn("backdrop.hacksOff", name)}
          >
            <label cssClasses={["sm"]} label={off((o) => (o.includes(name) ? " " : "✓"))} />
          </button>
          <button hexpand cssClasses={picked((p) => ["toggle", "set-hack", ...(p === name ? ["tab"] : [])])} onClicked={() => pick(name)}>
            <label cssClasses={["sm"]} label={name} xalign={0} />
          </button>
        </box> as Gtk.Widget,
      )
  })
}

function filterHacks(q: string) {
  q = q.trim().toLowerCase()
  for (let row = hackList?.get_first_child(); row; row = row.get_next_sibling()) row.visible = !q || row.name.includes(q)
}

/** The hacks row's control: a filter, the rotation marks, the list and the preview of the picked hack. */
export function HackPicker() {
  const hacksOff = setting("backdrop.hacksOff")
  return (
  <box orientation={Gtk.Orientation.VERTICAL} spacing={6} hexpand>
    <box spacing={8} cssClasses={["prompt", "set-search"]}>
      <label cssClasses={["ps"]} label="/" />
      <entry
        hexpand
        placeholderText="filter"
        $={(self) => { search = self; self.connect("changed", () => filterHacks(self.text)) }}
      />
      <label cssClasses={["dim", "sm"]} label={createComputed(() => `${hacks().filter((x) => !hacksOff().includes(x)).length} of ${hacks().length} on`)} />
      <button cssClasses={["toggle", "set-step"]} onClicked={() => setSetting("backdrop.hacksOff", [])}><label cssClasses={["sm"]} label="all" /></button>
      <button cssClasses={["toggle", "set-step"]} onClicked={() => setSetting("backdrop.hacksOff", [...hackNames()])}><label cssClasses={["sm"]} label="none" /></button>
    </box>
    <box spacing={12} cssClasses={["set-hacks"]}>
      <Gtk.ScrolledWindow hexpand hscrollbarPolicy={Gtk.PolicyType.NEVER} minContentHeight={PREVIEW_H + 40} maxContentHeight={PREVIEW_H + 40}>
        <box orientation={Gtk.Orientation.VERTICAL} spacing={2} valign={Gtk.Align.START} $={(self) => { hackList = self }} />
      </Gtk.ScrolledWindow>
      <box orientation={Gtk.Orientation.VERTICAL} spacing={6} valign={Gtk.Align.START}>
        <overlay cssClasses={["set-preview"]}>
          <Gtk.Picture widthRequest={PREVIEW_W} heightRequest={PREVIEW_H} canShrink contentFit={Gtk.ContentFit.FILL} $={(self) => { shot = self }} />
          <label $type="overlay" cssClasses={["dim", "sm"]} label="pick a hack to watch it" visible={picked((p) => !p)} />
        </overlay>
        <box spacing={8} visible={picked((p) => !!p)}>
          <label cssClasses={["k"]} hexpand xalign={0} label={picked((p) => p ?? "")} />
          <Chip
            label={createComputed(() => (hacksOff().includes(picked() ?? "") ? "not in the rotation" : "in the rotation"))}
            on={createComputed(() => !hacksOff().includes(picked() ?? ""))}
            onClicked={() => { const p = picked.peek(); if (p) toggleIn("backdrop.hacksOff", p) }}
          />
        </box>
      </box>
    </box>
  </box>
  )
}
