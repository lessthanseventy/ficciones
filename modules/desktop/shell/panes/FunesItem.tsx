import Gtk from "gi://Gtk?version=4.0"
import { hubOpen, openFunes } from "../surfaces/Hub"

/** The companion's rail cell: a click opens his home with the chat focused. */
export function FunesItem() {
  return (
    // keep-open: the rail's click-away would close the pane and this click reopen it
    <button cssClasses={hubOpen((o) => ["item", "funes", "keep-open", ...(o ? ["live"] : [])])} tooltipText="Funes · Super+M" onClicked={openFunes}>
      <box orientation={Gtk.Orientation.VERTICAL}>
        <label cssClasses={["icon"]} label={"\u{f075}"} />
        <label cssClasses={["sm"]} label="funes" />
      </box>
    </button>
  )
}
