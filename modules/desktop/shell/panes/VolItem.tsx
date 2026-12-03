import Gtk from "gi://Gtk?version=4.0"
import Wp from "gi://AstalWp"
import Audio from "../surfaces/Audio"
import { createBinding, createComputed } from "ags"
import { meter, pct } from "../lib/format"
import { hoverPopover, useCard } from "../lib/hover"
import { volumeGlyph } from "../lib/icons"
import { volumeWheel } from "../lib/sound"

/** Volume as a rail item: icon over percent, the audio switcher off it. */
export function VolItem() {
  const card = useCard("vol")
  const wp = Wp.get_default()
  const speaker = wp?.defaultSpeaker
  if (!speaker) return <box />
  const vol = createBinding(speaker, "volume")
  const mute = createBinding(speaker, "mute")
  const icon = createComputed(() => { const v = vol(), m = mute(); return volumeGlyph(v, m) })
  const cls = mute((m) => ["item", "vol", ...(m ? ["dim"] : [])])
  return (
    <menubutton cssClasses={cls} direction={Gtk.ArrowType.RIGHT} tooltipText={createComputed(() => { const v = vol(), m = mute(); return (m ? "muted" : pct(v)) })} $={(self) => { card(hoverPopover(self, "rail")); self.add_controller(volumeWheel()) }}>
      <box orientation={Gtk.Orientation.VERTICAL}>
        <label cssClasses={["icon"]} label={icon} />
        {/* a five-block meter like the wifi item's; the percentage is the tooltip and the OSD */}
        <label cssClasses={["sm"]} label={createComputed(() => { const v = vol(), m = mute(); return (m ? "mute" : meter(v, 5)) })} />
      </box>
      <popover cssClasses={["pop", "pop-audio"]}><Audio /></popover>
    </menubutton>
  )
}
