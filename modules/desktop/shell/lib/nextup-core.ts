// The pure half of lib/nextup.ts: khal's rows as the next event, and the time to it.

export type NextUp = { title: string; at: number } | null

// an all-day event's start is a date alone: local midnight, as format.ts's localDay reads it (a core imports no sibling's values, so node can load it)
const startOf = (s: string) => Date.parse(/^\d{4}-\d\d-\d\d$/.test(s) ? `${s}T00:00` : s)

/** The soonest event from `khal list --json start --json title`, one JSON list or one object per line; one that began over five minutes ago is past. */
export function nextEvent(out: string, now = Date.now()): NextUp {
  out = out.trim()
  if (!out) return null
  const rows: { start?: string; title?: string }[] = JSON.parse(out.startsWith("[") ? out : `[${out.split("\n").join(",")}]`).flat()
  const soon = rows
    .map((r) => ({ title: r.title ?? "", at: startOf(r.start ?? "") }))
    .filter((r) => r.title && !Number.isNaN(r.at) && r.at > now - 5 * 60_000)
    .sort((a, b) => a.at - b.at)[0]
  return soon ?? null
}

/** "in 12m" / "in 2h05" / "now" / "3m ago" */
export const untilText = (at: number, now = Date.now()) => {
  const m = Math.round((at - now) / 60_000)
  if (m <= 0 && m > -5) return "now"
  if (m < 0) return `${-m}m ago`
  if (m < 60) return `in ${m}m`
  return `in ${Math.floor(m / 60)}h${String(m % 60).padStart(2, "0")}`
}
