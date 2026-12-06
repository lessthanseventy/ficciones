import Gtk from "gi://Gtk?version=4.0"
import Pango from "gi://Pango?version=1.0"
import { For, createBinding, createComputed, createState, onCleanup, type Accessor } from "ags"
import { timeout } from "ags/time"
import { Panel, RuleH } from "../lib/tui"
import { hoverPopover, cards, type HoverPop } from "../lib/hover"
import { iconFor } from "../lib/icons"
import { hypr, focusedWorkspace } from "../lib/hypr"
import { screenshot, annotate, startRecording, stopRecording, recording, lastRegion, type Target } from "../lib/capture"

/** Screenshots and recordings: the card closes first, so slurp's overlay is not under it. */
export function CaptureItem() {
  let pop: HoverPop | null = null
  onCleanup(() => { if (cards.get("capture") === pop) cards.delete("capture") })
  // the card fades out as a layer (hyprland.lua's layersOut: 150 ms, linear) after GTK unmaps it: a
  // shot taken inside that took the half-faded card into the picture, so it waits the fade out and more
  const go = (fn: () => void) => { pop?.close(); timeout(400, fn) }
  const Row = ({ glyph, label, on }: { glyph: string; label: string; on: () => void }) => (
    <button cssClasses={["row", "cap-row"]} onClicked={() => go(on)}>
      <box spacing={8}><label cssClasses={["cap-glyph"]} label={glyph} widthChars={2} /><label label={label} xalign={0} hexpand /></box>
    </button>
  )
  const Head = ({ label }: { label: string }) => <label cssClasses={["cap-head"]} label={label} xalign={0} />
  // help lines sit with their section: a key column, then the value
  const Help = ({ rows }: { rows: string[][] }) => (
    <box orientation={Gtk.Orientation.VERTICAL} cssClasses={["cap-help"]}>
      {rows.map(([k, v]) => (
        <box spacing={8}><label cssClasses={["dim", "sm"]} label={k} widthChars={9} xalign={0} /><label cssClasses={["sm"]} label={v} xalign={0} hexpand /></box>
      ))}
    </box>
  )
  // a shot row: the target, then where it goes — disk or clipboard
  const Shot = ({ glyph, label, what, visible }: { glyph: string; label: string; what: Target; visible?: Accessor<boolean> }) => (
    <box cssClasses={["cap-row", "cap-shot"]} spacing={8} visible={visible ?? true}>
      <label cssClasses={["cap-glyph"]} label={glyph} widthChars={2} />
      <label label={label} xalign={0} hexpand />
      <button cssClasses={["act"]} tooltipText="save to ~/pictures/screenshots" onClicked={() => go(() => screenshot(what, "file"))}><label label={"\u{f0193}  disk"} /></button>
      <button cssClasses={["act"]} tooltipText="copy to the clipboard" onClicked={() => go(() => screenshot(what, "clip"))}><label label={"\u{f018f}  copy"} /></button>
    </box>
  )
  // any window, not just the focused one: a fold-out list of the workspace's windows, each with
  // the two sinks (Andrew, 2026-09-07: "screenshot a window easily")
  const [listOpen, setListOpen] = createState(false)
  // every window on every workspace, this workspace's first (Andrew, 2026-09-07: "like all
  // windows"); a background window is shot on its own workspace — grim's -g is in
  // screen coordinates, so the workspace is switched to first (capture.ts)
  // the focused window first (Andrew, 2026-09-08: the "window" row went; pick it from the list)
  const hyprClients = createBinding(hypr, "clients"), hyprFocused = createBinding(hypr, "focusedClient")
  const wins = createComputed(() => {
    const ws = focusedWorkspace(), cs = hyprClients(), fc = hyprFocused()
    return cs.filter((c) => c.mapped && (c.workspace?.id ?? 0) > 0)
      .sort((a, b) => ((a === fc ? 0 : 1) - (b === fc ? 0 : 1)) || ((a.workspace?.id === ws?.id ? 0 : 1) - (b.workspace?.id === ws?.id ? 0 : 1)) || (a.workspace?.id ?? 0) - (b.workspace?.id ?? 0) || a.x - b.x)
  })
  const Windows = () => (
    <box orientation={Gtk.Orientation.VERTICAL}>
      <button cssClasses={["row", "cap-row"]} onClicked={() => setListOpen(!listOpen.peek())}>
        <box spacing={8}><label cssClasses={["cap-glyph"]} label={listOpen((o) => (o ? "\u{f0d7}" : "\u{f0da}"))} widthChars={2} /><label label="a window…" xalign={0} hexpand /></box>
      </button>
      <revealer revealChild={listOpen} transitionType={Gtk.RevealerTransitionType.SLIDE_DOWN}>
        <box orientation={Gtk.Orientation.VERTICAL} cssClasses={["cap-wins"]}>
          <For each={wins}>
            {(c) => (
              <box cssClasses={["cap-row", "cap-shot"]} spacing={8}>
                <label cssClasses={["dim", "sm"]} label={createBinding(c, "workspace")((w) => String(w?.id ?? ""))} widthChars={2} xalign={1} />
                <image iconName={iconFor(c)} pixelSize={16} />
                <label label={createBinding(c, "title")} xalign={0} hexpand ellipsize={Pango.EllipsizeMode.END} maxWidthChars={26} />
                <button cssClasses={["act"]} tooltipText="save to ~/pictures/screenshots" onClicked={() => go(() => screenshot("window", "file", c.address))}><label label={"\u{f0193}"} /></button>
                <button cssClasses={["act"]} tooltipText="copy to the clipboard" onClicked={() => go(() => screenshot("window", "clip", c.address))}><label label={"\u{f018f}"} /></button>
              </box>
            )}
          </For>
        </box>
      </revealer>
    </box>
  )
  return (
    <menubutton cssClasses={recording((r) => ["item", "cap", ...(r ? ["live"] : [])])} direction={Gtk.ArrowType.RIGHT} $={(self) => { pop = hoverPopover(self, "rail"); cards.set("capture", pop) }}>
      <box orientation={Gtk.Orientation.VERTICAL}>
        <label cssClasses={["icon"]} label={recording((r) => (r ? "\u{f03d}" : "\u{f030}"))} />
        <label cssClasses={["sm"]} label={recording((r) => (r ? "rec" : "shot"))} />
      </box>
      <popover cssClasses={["pop", "pop-capture"]} onClosed={() => setListOpen(false)}>
        <Panel title={"\u{f030}  CAPTURE"} cssClasses={["card", "card-capture"]}>
          <box orientation={Gtk.Orientation.VERTICAL} spacing={2}>
            <Head label="SCREENSHOT" />
            <Shot glyph={"\u{f065}"} label="region" what="region" />
            <Shot glyph={"\u{f0e2}"} label="last region" what="last" visible={lastRegion((r) => r !== null)} />
            <Row glyph={"\u{f040}"} label="annotate region (arrows, boxes, text)" on={() => annotate("region")} />
            <Shot glyph={"\u{f108}"} label="monitor" what="monitor" />
            <Windows />
            <Help rows={[["saved to", "~/pictures/screenshots"], ["region", "slurp picks it"]]} />
            <RuleH />
            <Head label="RECORD" />
            <box orientation={Gtk.Orientation.VERTICAL} spacing={2} visible={recording((r) => !r)}>
              <Row glyph={"\u{f03d}"} label="record region" on={() => startRecording("region")} />
              <Row glyph={"\u{f03d}"} label="record monitor" on={() => startRecording("monitor")} />
            </box>
            <button cssClasses={["row", "cap-row", "stop"]} visible={recording((r) => !!r)} onClicked={() => { stopRecording(); pop?.close() }}>
              <box spacing={8}><label cssClasses={["cap-glyph", "red"]} label="■" widthChars={2} /><label label={recording((r) => `stop recording (${r ?? ""})`)} xalign={0} hexpand /></box>
            </button>
            <Help rows={[["saved to", "~/videos/recordings"]]} />
            <RuleH />
            <Help rows={[["keys", "Super+Shift+S annotate a region · Ctrl+Super+S same again"]]} />
          </box>
        </Panel>
      </popover>
    </menubutton>
  )
}
