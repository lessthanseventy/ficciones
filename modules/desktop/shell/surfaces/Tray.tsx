// The rail's foot: network and bluetooth as text items with detail popovers, then the
// StatusNotifier tray (Steam, Slack, wgtray…) as an icon grid. Popovers are the "detail on
// demand" surface — click opens, Escape or click-away closes.
import Gtk from "gi://Gtk?version=4.0"
import { NetItem } from "../panes/NetItem"
import { BtItem } from "../panes/BtItem"
import { VolItem } from "../panes/VolItem"
import { SniItem } from "../panes/SniItem"
import { ClipItem } from "../panes/ClipItem"
import { CaptureItem } from "../panes/CaptureItem"
import { VpnItem } from "../panes/VpnItem"
import { FunesItem } from "../panes/FunesItem"

export default function TrayPane() {
  return (
    <box cssClasses={["sys"]} orientation={Gtk.Orientation.VERTICAL} spacing={2}>
      <FunesItem />
      <CaptureItem />
      <ClipItem />
      <NetItem />
      <VpnItem />
      <BtItem />
      <VolItem />
      {/* the foot: the tray in a square that mirrors the corner at the top */}
      <box cssClasses={["foot"]} halign={Gtk.Align.FILL}><SniItem /></box>
    </box>
  )
}
