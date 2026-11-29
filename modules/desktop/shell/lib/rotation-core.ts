// The backdrop rotation's pile: ambients, xscreensaver hacks and shaders together, so an ambient
// and a hack of one name (maze, pipes, flow) stay two entries.
export type Kind = "ambient" | "hack" | "shader"
export type Turn = { kind: Kind; name: string }

/** backdrop.source: what joins the ambients in the pile */
export const SOURCES = ["none", "hacks", "shaders", "both"] as const
export type Source = (typeof SOURCES)[number]
/** a hand-edited value that is none of SOURCES reads as the default */
export const source = (s: string): Source => ((SOURCES as readonly string[]).includes(s) ? (s as Source) : "hacks")

/** A random entry of the pile not in `showing`; with nothing else left, any entry; null when the
 * pile is empty. */
export function pickTurn(ambients: string[], hacks: string[], shaders: string[], showing: Turn[], random = Math.random): Turn | null {
  const of = (kind: Kind, names: string[]) => names.map((name) => ({ kind, name }))
  const pile = [...of("ambient", ambients), ...of("hack", hacks), ...of("shader", shaders)]
  const fresh = pile.filter((t) => !showing.some((s) => s.kind === t.kind && s.name === t.name))
  const from = fresh.length ? fresh : pile
  return from[Math.floor(random() * from.length)] ?? null
}
