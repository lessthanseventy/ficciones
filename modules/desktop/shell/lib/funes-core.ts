// The pure half of lib/funes.ts: the memory file as read, and frecency = count decayed by age.

export type Memory = { key: string; mode: string; title: string; sub?: string; count: number; last: number }

const HALF_LIFE_MS = 4 * 86_400_000
export const FORGET_MS = 90 * 86_400_000

/** A memory's count, halved for every four days since it was last used; 0 for one never made. */
export function score(mem: Record<string, Memory>, mode: string, key: string, now: number): number {
  const m = mem[`${mode}:${key}`]
  if (!m) return 0
  return m.count * 0.5 ** ((now - m.last) / HALF_LIFE_MS)
}

/** The memories with `m` used once more at `now`, and what was last used over ninety days ago let go. */
export function remembered(mem: Record<string, Memory>, m: Omit<Memory, "count" | "last">, now: number): Record<string, Memory> {
  const id = `${m.mode}:${m.key}`
  const next = { ...mem, [id]: { ...m, count: (mem[id]?.count ?? 0) + 1, last: now } }
  for (const k of Object.keys(next)) if (next[k].last < now - FORGET_MS) delete next[k]
  return next
}

/** The `n` most-reached-for, across `modes` when given. */
export function topMemories(mem: Record<string, Memory>, n: number, now: number, modes?: string[]): Memory[] {
  return Object.values(mem)
    .filter((m) => !modes || modes.includes(m.mode))
    .sort((a, b) => score(mem, b.mode, b.key, now) - score(mem, a.mode, a.key, now))
    .slice(0, n)
}

/** The memories a file's text holds: an entry that is not one is dropped, and text that is no JSON object holds none. */
export function load(text: string): Record<string, Memory> {
  let raw: unknown
  try { raw = JSON.parse(text) } catch { return {} }
  if (typeof raw !== "object" || raw === null || Array.isArray(raw)) return {}
  return Object.fromEntries(Object.entries(raw).filter(([, m]) =>
    typeof m?.key === "string" && typeof m?.mode === "string" && typeof m?.title === "string" && typeof m?.count === "number" && typeof m?.last === "number"))
}
