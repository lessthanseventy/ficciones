import Gtk from "gi://Gtk?version=4.0"
import { hoverPopover, useCard } from "../lib/hover"
import { METRICS, MetricDetail } from "./Perf"
import { Panel, LazyPopover, RuleV } from "../lib/tui"
import { spark } from "../lib/format"
import { tier } from "../lib/perf"

// A perf cell: icon coloured by load tier, KEY, number, a braille sparkline SPARK_CELLS wide;
// hover drops the metric's detail pane straight off the cell.
const SPARK_CELLS = 10
function PerfCell({ m, icon }: { m: (typeof METRICS)[number]; icon: string }) {
  const card = useCard(`perf-${m.key.toLowerCase()}`)
  const cls = m.frac((f) => ["cell", "perf", tier(f, m.breaks)])
  return (
    <menubutton cssClasses={cls} direction={Gtk.ArrowType.DOWN} visible={m.ok ?? true} $={(self) => card(hoverPopover(self, "bar"))}>
      {/* icon + spark only; the number is the tooltip and the popover */}
      <box spacing={3} tooltipText={m.num((n) => `${m.key.toLowerCase()} ${n.trim()}`)}>
        <label cssClasses={["icon"]} label={icon} xalign={0.5} />
        <label cssClasses={["spark"]} label={m.hist((h) => spark(m.toSpark ? h.map(m.toSpark) : h, SPARK_CELLS))} widthChars={SPARK_CELLS} maxWidthChars={SPARK_CELLS} xalign={0} />
      </box>
      <LazyPopover cssClasses={["pop", "pop-perf"]}>
        {() => <Panel title={`\u{f0e4a}  ${m.key.toUpperCase()}`} cssClasses={["card", "card-perf"]}><MetricDetail m={m} /></Panel>}
      </LazyPopover>
    </menubutton>
  )
}

export function PerfCells() {
  const icons = ["\u{f0ee0}", "\u{f035b}", "\u{f0379}", "\u{f06f3}", "\u{f02ca}", "\u{f050f}"]
  return (
    <box cssClasses={["perfs"]}>
      {METRICS.map((m, i) => (
        <box>
          <RuleV visible={m.ok ?? undefined} />
          <PerfCell m={m} icon={icons[i]} />
        </box>
      ))}
    </box>
  )
}
