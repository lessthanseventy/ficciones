import type { Accessor } from "ags"
import { setting, setSetting } from "../lib/settings"

/** An outlined toggle, amber when on — the dashboard's shape, a word wide. */
export function Chip({ label, on, onClicked }: { label: string | Accessor<string>; on: Accessor<boolean>; onClicked: () => void }) {
  return (
    <button cssClasses={on((o) => ["toggle", "set-chip", ...(o ? ["chip"] : [])])} onClicked={onClicked}>
      <label cssClasses={["sm"]} label={label} />
    </button>
  )
}

export const toggleIn = (key: "backdrop.ambientsOff" | "backdrop.hacksOff", name: string) => {
  const off = setting(key).peek()
  setSetting(key, off.includes(name) ? off.filter((x) => x !== name) : [...off, name])
}
