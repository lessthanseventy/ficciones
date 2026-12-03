import Gtk from "gi://Gtk?version=4.0"
import Tray from "gi://AstalTray"
import { For, createBinding } from "ags"
import { Panel } from "../lib/tui"
import { hoverPopover, useCard } from "../lib/hover"

/**
 * The system tray as one rail item (icon + how many), its card a row per app: the app's icon
 * and title, a click activates it (what a left click on the tray icon did), ≡ opens the app's
 * own menu. Absent when nothing sits in the tray.
 */
/** "discord_status_icon_1" → "discord": the SNI id is what some apps hand over as a title */
const pretty = (t: string) => t.replace(/[_-]?status[_-]?icon[_-]?\d*$/i, "").replace(/[_-]\d+$/, "").replace(/[_-]+/g, " ").trim() || t
export function SniItem() {
  const card = useCard("tray")
  const tray = Tray.get_default()
  const items = createBinding(tray, "items")
  const menu = (btn: Gtk.MenuButton, item: Tray.TrayItem) => {
    btn.menuModel = item.menuModel
    btn.insert_action_group("dbusmenu", item.actionGroup)
    item.connect("notify::action-group", () => btn.insert_action_group("dbusmenu", item.actionGroup))
  }
  return (
    <menubutton cssClasses={items((l) => ["item", "sni", ...(l.length ? ["live"] : [])])} direction={Gtk.ArrowType.RIGHT} hexpand tooltipText={items((l) => (l.length ? `${l.length} in the tray` : "tray: empty"))} $={(self) => card(hoverPopover(self, "rail"))}>
      {/* no count: the glyph is dim with nothing in the tray, amber with something */}
      <label cssClasses={["icon"]} label={"\u{f00a}"} halign={Gtk.Align.CENTER} xalign={0.5} />
      <popover cssClasses={["pop", "pop-tray"]}>
        <Panel title={"\u{f00a}  TRAY"} cssClasses={["card", "card-tray"]}>
          <box orientation={Gtk.Orientation.VERTICAL} spacing={2}>
            <For each={items} id={(it) => it.itemId}>
              {(item) => (
                <box cssClasses={["row", "tray-row"]} spacing={8}>
                  <button cssClasses={["tray-hit"]} hexpand onClicked={() => item.activate(0, 0)} tooltipText={createBinding(item, "tooltipMarkup")}>
                    <box spacing={8}>
                      <image gicon={createBinding(item, "gicon")} pixelSize={18} />
                      <label label={createBinding(item, "title")((t) => pretty(t || item.id))} xalign={0} hexpand ellipsize={3} maxWidthChars={28} />
                    </box>
                  </button>
                  <menubutton cssClasses={["act", "tray-menu"]} $={(self) => menu(self, item)} tooltipText="menu"><label label="≡" /></menubutton>
                </box>
              )}
            </For>
          </box>
        </Panel>
      </popover>
    </menubutton>
  )
}
