import Gdk from "gi://Gdk?version=4.0"
import GdkPixbuf from "gi://GdkPixbuf?version=2.0"
import Gtk from "gi://Gtk?version=4.0"
import { For, onCleanup } from "ags"
import { Panel } from "../lib/tui"
import { hoverPopover, cards, type HoverPop } from "../lib/hover"
import { toggleLauncher } from "../surfaces/Launcher"
import { recentClips, newestKind, refreshClips, copyClip } from "../lib/clip"

/**
 * The clipboard: the last few clips cliphist holds — an image clip is a thumbnail (decoded once
 * into the cache), a text clip its first line with its length — click one to copy it back to
 * the top, with a line to the full picker (the launcher in clip mode). The bar cell names the
 * newest clip's kind: cliphist's count sits at its cap and says nothing. The list is read at
 * startup and each time the card opens.
 */
const THUMB_H = 48
// scaled at load: a Gtk.Picture grows to the row's width otherwise (GTK4 CSS has no max-height)
const thumb = (file: string): Gdk.Texture | null => {
  try { return Gdk.Texture.new_for_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(file, 160, THUMB_H, true)) } catch { return null }
}
export function ClipItem() {
  let pop: HoverPop | null = null
  onCleanup(() => { if (cards.get("clipboard") === pop) cards.delete("clipboard") })
  return (
    <menubutton cssClasses={["item", "clip"]} direction={Gtk.ArrowType.RIGHT} $={(self) => { pop = hoverPopover(self, "rail", undefined, { onShow: refreshClips }); cards.set("clipboard", pop) }}>
      <box orientation={Gtk.Orientation.VERTICAL}>
        <label cssClasses={["icon"]} label={"\u{f0ea}"} />
        <label cssClasses={["sm"]} label={newestKind} />
      </box>
      <popover cssClasses={["pop", "pop-clip"]}>
        <Panel title={"\u{f0ea}  CLIPBOARD"} cssClasses={["card", "card-clip"]}>
          <box orientation={Gtk.Orientation.VERTICAL} spacing={2}>
            {/* the list in its own box: For appends as clips arrive, and the history button must stay last */}
            <box orientation={Gtk.Orientation.VERTICAL} spacing={2}>
            <For each={recentClips} id={(c) => c.id}>
              {(c, i) => (
                <button cssClasses={i((n) => ["row", "clip-row", ...(n === 0 ? ["top"] : [])])} onClicked={() => { copyClip(c); pop?.close() }} tooltipText={c.kind === "text" ? c.text.slice(0, 400) : c.meta}>
                  <box spacing={8}>
                    <label cssClasses={["clip-kind", c.kind === "image" ? "green" : "prose"]} label={c.kind === "image" ? "\u{f02e9}" : "\u{f09a8}"} widthChars={2} />
                    {c.kind === "image"
                      ? <box hexpand spacing={0}><Gtk.Picture cssClasses={["clip-thumb"]} paintable={thumb(c.file!)} halign={Gtk.Align.START} valign={Gtk.Align.CENTER} canShrink={false} /><box hexpand /></box>
                      : <label label={c.text} xalign={0} hexpand ellipsize={3} maxWidthChars={40} />}
                    <label cssClasses={["dim", "sm", "clip-meta"]} label={c.meta} xalign={1} />
                  </box>
                </button>
              )}
            </For>
            </box>
            <label cssClasses={["dim"]} label="empty" visible={recentClips((l) => l.length === 0)} xalign={0} />
            <button cssClasses={["act"]} onClicked={() => { pop?.close(); toggleLauncher("clip") }}><label label={"\u{f0349}  history …"} /></button>
          </box>
        </Panel>
      </popover>
    </menubutton>
  )
}
