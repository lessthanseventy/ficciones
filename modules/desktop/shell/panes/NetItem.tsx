import Gtk from "gi://Gtk?version=4.0"
import Network from "gi://AstalNetwork"
import { For, With, createBinding, createComputed } from "ags"
import { execAsync } from "ags/process"
import { meter } from "../lib/format"
import { Panel, RuleH } from "../lib/tui"
import { hoverPopover, useCard } from "../lib/hover"

export function NetItem() {
  const card = useCard("net")
  const net = Network.get_default()
  const wifi = createBinding(net, "wifi")
  const primary = createBinding(net, "primary")

  const icon = createComputed(() => { const p = primary(), w = wifi(); return p === Network.Primary.WIRED ? "\u{f0200}" : w?.ssid ? "\u{f05a9}" : "\u{f092d}" })
  const label = createComputed(() => { const p = primary(), w = wifi(); return p === Network.Primary.WIRED ? "eth" : w?.ssid ? meter((w.strength ?? 0) / 100) : "down" })
  const cls = createComputed(() => { const p = primary(), w = wifi(); return [
    "item", "net",
    ...(p === Network.Primary.WIRED || w?.ssid ? [] : ["dim"]),
  ] })

  const sorted = (aps: Network.AccessPoint[]) => {
    const seen = new Set<string>()
    return aps
      .filter((a) => a.ssid && !seen.has(a.ssid) && seen.add(a.ssid))
      .sort((a, b) => b.strength - a.strength)
      .slice(0, 12)
  }

  return (
    <menubutton cssClasses={cls} direction={Gtk.ArrowType.RIGHT} $={(self) => card(hoverPopover(self, "rail"))}>
      <box orientation={Gtk.Orientation.VERTICAL}>
        <label cssClasses={["icon"]} label={icon} />
        <label cssClasses={["sm"]} label={label} />
      </box>
      <popover cssClasses={["pop", "pop-net"]}>
        <With value={wifi}>
          {(w) =>
            w ? (
              <Panel title={"\u{f05a9}  WIFI"} cssClasses={["card", "card-net"]} spacing={2}>
                <box cssClasses={["row", "head"]} spacing={8}>
                  <label label={createBinding(w, "ssid")((s) => s || "not connected")} hexpand xalign={0} />
                  <button cssClasses={["act"]} onClicked={() => w.scan()}><label label="scan" /></button>
                </box>
                <RuleH />
                <For each={createBinding(w, "accessPoints")(sorted)}>
                  {(ap: Network.AccessPoint) => {
                    const active = createBinding(w, "activeAccessPoint")((a) => a?.ssid === ap.ssid)
                    return (
                      <button
                        cssClasses={active((a) => ["row", ...(a ? ["chip"] : [])])}
                        onClicked={() =>
                          execAsync(["nmcli", "device", "wifi", "connect", ap.ssid!]).catch(console.error)
                        }
                      >
                        <box spacing={8}>
                          {/* signal in tiers (green strong / warn fair / red weak), the band as a cyan tag */}
                          <label cssClasses={["sig", ap.strength >= 60 ? "strong" : ap.strength >= 35 ? "fair" : "weak"]} label={meter(ap.strength / 100)} />
                          <label label={ap.ssid!} hexpand xalign={0} />
                          <label cssClasses={["k", "sm"]} label={ap.frequency > 5000 ? "5G" : "2.4"} />
                          <label cssClasses={["k", "sm"]} label={ap.flags || ap.wpaFlags || ap.rsnFlags ? "\u{f033e}" : "\u{f0fc6}"} />
                        </box>
                      </button>
                    )
                  }}
                </For>
              </Panel>
            ) : (
              <Panel title={"\u{f05a9}  NET"} cssClasses={["card", "card-net"]}><label label="no wifi device" /></Panel>
            )
          }
        </With>
      </popover>
    </menubutton>
  )
}
