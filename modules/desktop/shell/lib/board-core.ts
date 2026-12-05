// The pure half of lib/board.ts: babylon's board file, read for the office rail.

/** `argv` is the command that does it; `needs` is what a surface must ask for first ("words", "pick", "surface"), null when the argv runs as it is */
export type Action = { key: string; label: string; argv: string[] | null; needs: string | null }
export type Item = { id: string; kind: string; tier: string | null; status: boolean; ticket: number | null; repo: string; link: string | null; text: string; actions: Action[] }

/** Items with an id and a text, one per such entry, so the count is the board's; an entry with no action list has no actions. The rest of `needs_you` is not ours to guess at. */
export function items(raw: unknown): Item[] {
  if (!Array.isArray(raw)) return []
  return raw.filter(
    (i) => typeof i?.id === "string" && typeof i?.text === "string",
  ).map((i) => ({
    id: i.id, kind: String(i.kind), tier: typeof i.tier === "string" ? i.tier : null, status: i.status === true, ticket: typeof i.ticket === "number" ? i.ticket : null, repo: String(i.repo ?? ""), link: typeof i.link === "string" ? i.link : null, text: i.text,
    actions: (Array.isArray(i.actions) ? i.actions : []).filter((a: Action) => typeof a?.label === "string").map((a: Action) => ({
      key: String(a.key), label: a.label, argv: Array.isArray(a.argv) ? a.argv.map(String) : null, needs: typeof a.needs === "string" ? a.needs : null,
    })),
  }))
}

export type Ask = { id: number; question: string; options: string[] }
export type Card = { id: number; status: string; title: string; repo: string; claimed_by: string | null; ask: Ask | null; stage?: string | null; blocked_by?: number[] }
/** `socket` is the tmux server every `claimed_by` is a pane of; null when the board does not say.
 * `gating`: a repo's gate is running (false from a babylon that does not say) */
export type Idle = { slots: number; why: string }
export type Goal = { epic: number; title: string; landed: number; total: number }
/** `driving` is the epic auto is driven towards, if any */
export type Plan = { driving: number | null; goals: Goal[] }
/** a role's context marks in tokens, as babylon's `context` has them */
export type ContextMark = { window: number; stop: number; checkpoints: number[] }
export type Session = { pane: string; started_at: string }
export type Found = { id: number; title: string; status: string; repo: string }
/** `find` is every ticket, slim, for the launcher's `#`; empty from a babylon that does not write it */
export type Board = { tickets: Card[]; find: Found[]; auto: { on: boolean; cap: number; working: number; repo_caps?: Record<string, number>; idle?: Idle }; hold: boolean; gating: boolean; socket: string | null; needsYou: Item[]; orchestrator: { on: boolean; running: boolean } | null; suggestions: Item[]; plan: Plan | null; context: Record<string, ContextMark>; sessions: Session[] }

const num = (v: unknown): v is number => typeof v === "number" && Number.isFinite(v)

/** `auto.idle` when it is `{slots, why}`; absent otherwise */
export function idle(raw: unknown): Idle | null {
  const i = raw as Idle | null
  return num(i?.slots) && typeof i?.why === "string" ? { slots: i.slots, why: i.why } : null
}

/** null unless `raw` is an object; goals that are not whole are dropped one by one */
export function plan(raw: unknown): Plan | null {
  const p = raw as { driving?: unknown; goals?: unknown } | null
  if (typeof p !== "object" || p === null) return null
  const goals = Array.isArray(p.goals) ? p.goals.filter((g) => num(g?.epic) && typeof g?.title === "string" && num(g?.landed) && num(g?.total)).map((g) => ({ epic: g.epic, title: g.title, landed: g.landed, total: g.total })) : []
  return { driving: num(p.driving) ? p.driving : null, goals }
}

/** the roles whose marks are all numbers */
export function context(raw: unknown): Record<string, ContextMark> {
  if (typeof raw !== "object" || raw === null) return {}
  return Object.fromEntries(Object.entries(raw).flatMap(([role, m]) => {
    const c = m as ContextMark | null
    return num(c?.window) && num(c?.stop) ? [[role, { window: c.window, stop: c.stop, checkpoints: Array.isArray(c.checkpoints) ? c.checkpoints.filter(num) : [] }]] : []
  }))
}

export function sessions(raw: unknown): Session[] {
  return Array.isArray(raw) ? raw.filter((s) => typeof s?.pane === "string" && typeof s?.started_at === "string").map((s) => ({ pane: s.pane, started_at: s.started_at })) : []
}

const found = (raw: unknown): Found[] =>
  Array.isArray(raw) ? raw.filter((t) => typeof t?.id === "number" && typeof t?.title === "string").map((t) => ({ id: t.id, title: t.title, status: String(t.status), repo: String(t.repo ?? "") })) : []

/** the shape's major version this reader knows; a newer file is left unread, so the last good board stays */
const VERSION = 4

function withIdle(auto: Board["auto"] & { idle?: unknown }): Board["auto"] {
  const { idle: raw, ...rest } = auto
  const i = idle(raw)
  return i ? { ...rest, idle: i } : rest
}

export function parse(text: string): Board | null {
  try {
    const b = JSON.parse(text)
    if (b?.v > VERSION) return null
    return Array.isArray(b?.tickets) && typeof b?.auto?.on === "boolean"
      ? { tickets: b.tickets, find: found(b.find), auto: withIdle(b.auto), hold: b.hold === true, gating: b.gating === true, socket: typeof b.socket === "string" ? b.socket : null, needsYou: items(b.needs_you), orchestrator: typeof b.orchestrator?.running === "boolean" ? { on: b.orchestrator.on !== false, running: b.orchestrator.running } : null, suggestions: items(b.suggestions), plan: plan(b.plan), context: context(b.context), sessions: sessions(b.sessions) }
      : null
  } catch { return null }
}

/** the cards with a question open for you */
export const asking = (b: Board | null): Card[] => (b?.tickets ?? []).filter((t) => t.ask)
