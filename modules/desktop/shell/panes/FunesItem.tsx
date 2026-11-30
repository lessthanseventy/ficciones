import Gtk from "gi://Gtk?version=4.0"
import { funesOpen, toggleFunes } from "../surfaces/Funes"

/** The companion's rail cell: a click opens its pane, or closes it when it is up. */
export function FunesItem() {
  return (
    // keep-open: the rail's click-away would close the pane and this click reopen it
    <button cssClasses={funesOpen((o) => ["item", "funes", "keep-open", ...(o ? ["live"] : [])])} tooltipText="Funes · Super+M" onClicked={toggleFunes}>
      <box orientation={Gtk.Orientation.VERTICAL}>
        <label cssClasses={["icon"]} label={"\u{f075}"} />
        <label cssClasses={["sm"]} label="funes" />
      </box>
    </button>
  )
}
