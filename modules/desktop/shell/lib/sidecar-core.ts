// The pure half of lib/sidecar.ts: the column's geometry, its saved widths and the resize keys.

export const GAP = 12 // general:gaps_out
const MIN = 0.18, MAX = 0.65
// the sidecar's border: thicker than general:border_size (2), set per window; the surface sits
// inside the gap by this much, so the border's outer edge lines up with the tiled windows'
export const border = 3

// the column is `col` wide from the monitor's left edge; the window's box (border included)
// fills it past the gap, as a tiled column's would: surface = box less the border on each side
export const surfW = (col: number) => col - GAP - 2 * border
export const colOf = (surfaceWidth: number) => surfaceWidth + GAP + 2 * border

/** The column a surface of `width` asks for on a monitor `monitorWidth` wide, held between 18% and 65% of it. */
export const clampCol = (monitorWidth: number, width: number) =>
  Math.max(Math.round(monitorWidth * MIN), Math.min(Math.round(monitorWidth * MAX), colOf(width)))

/** The saved widths: a line per monitor, `name fraction`; a line that is not one is skipped. */
export function parseWidths(text: string): Map<string, number> {
  const widths = new Map<string, number>()
  for (const l of text.split("\n")) { const [n, f] = l.split(" "); if (n && Number(f) > 0) widths.set(n, Number(f)) }
  return widths
}
export const dumpWidths = (widths: Map<string, number>) => [...widths].map(([n, f]) => `${n} ${f.toFixed(3)}`).join("\n")

/** A resize key's argument as a fraction of the monitor: words, since `ags request` reads "-0.05" as a flag. */
export const resizeDelta = (arg: string) => (arg === "narrower" ? -0.05 : arg === "wider" ? 0.05 : Number(arg) || 0)
