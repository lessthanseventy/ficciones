import Gtk from "gi://Gtk?version=4.0"
import { hubOpen, toggleHub } from "../surfaces/Hub"

/** The companion's rail cell: a click opens the hub, its terminal on top, or closes it when it is up. */
export function FunesItem() {
  return (
    // keep-open: the rail's click-away would close the hub and this click reopen it
    <button cssClasses={hubOpen((o) => ["item", "funes", "keep-open", ...(o ? ["live"] : [])])} tooltipText="Funes · Super+N" onClicked={toggleHub}>
      <box orientation={Gtk.Orientation.VERTICAL}>
        <label cssClasses={["icon"]} label={"\u{f075}"} />
        <label cssClasses={["sm"]} label="funes" />
      </box>
    </button>
  )
}
