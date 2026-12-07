import Gtk from "gi://Gtk?version=4.0"
import { Panel } from "../lib/tui"
import { hoverPopover, useCard } from "../lib/hover"
import { Toggles } from "./Toggles"

export function QuickItem() {
  const card = useCard("quick")
  return (
    <menubutton cssClasses={["item", "quick"]} direction={Gtk.ArrowType.RIGHT} $={(self) => card(hoverPopover(self, "rail"))}>
      <box orientation={Gtk.Orientation.VERTICAL}>
        <label cssClasses={["icon"]} label={"\u{f0493}"} />
        <label cssClasses={["sm"]} label="quick" />
      </box>
      <popover cssClasses={["pop", "pop-quick"]}>
        <Panel title={"\u{f0493}  QUICK SETTINGS"} cssClasses={["card", "card-toggles"]}>
          <Toggles perRow={5} only={["wifi", "bt", "dnd", "awake", "night"]} />
        </Panel>
      </popover>
    </menubutton>
  )
}
