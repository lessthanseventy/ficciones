// The pure half of lib/timer.ts: what a timer line means and what a saved timer holds.

export type Kind = "countdown" | "alarm" | "pomodoro"
export type Timer = {
  kind: Kind
  label: string
  endsAt: number
  /** pomodoro only */
  phase?: "work" | "break"
  round?: number
  work?: number // minutes
  rest?: number
}

/** "25m" "1h10" "1h 10m" "90s" → seconds; null if it is not a duration ("1:30" is a clock time) */
export function parseDuration(s: string): number | null {
  s = s.trim().toLowerCase()
  let m = s.match(/^(\d+)\s*h(?:\s*(\d+)\s*m?)?$/)
  if (m) return Number(m[1]) * 3600 + Number(m[2] ?? 0) * 60
  m = s.match(/^(\d+)\s*m(?:in)?$/); if (m) return Number(m[1]) * 60
  m = s.match(/^(\d+)\s*s(?:ec)?$/); if (m) return Number(m[1])
  return null
}

/** "14:30" "2:30pm" "9pm" → the next such clock time after `now`, ms since epoch; null if not a clock time */
export function parseClock(s: string, now = Date.now()): number | null {
  const m = s.trim().toLowerCase().match(/^(\d{1,2})(?::(\d\d))?\s*(am|pm)?$/)
  if (!m || (!m[2] && !m[3])) return null
  let h = Number(m[1]); const min = Number(m[2] ?? 0)
  if (m[3] === "pm" && h < 12) h += 12
  if (m[3] === "am" && h === 12) h = 0
  if (h > 23 || min > 59) return null
  const d = new Date(now); d.setHours(h, min, 0, 0)
  if (d.getTime() <= now) d.setDate(d.getDate() + 1)
  return d.getTime()
}

/** The timer a state file holds, or null for text that is no timer (a hand-edited or half-written file). */
export function loadTimer(text: string): Timer | null {
  let t: Partial<Timer> | null
  try { t = JSON.parse(text) } catch { return null }
  if (typeof t !== "object" || t === null) return null
  if (t.kind !== "countdown" && t.kind !== "alarm" && t.kind !== "pomodoro") return null
  if (typeof t.label !== "string" || typeof t.endsAt !== "number") return null
  if (t.kind === "pomodoro" && !(typeof t.work === "number" && typeof t.rest === "number" && typeof t.round === "number" && (t.phase === "work" || t.phase === "break"))) return null
  return t as Timer
}
