// The pure half of lib/sessions.ts: the records Claude Code's session hook keeps in
// $XDG_RUNTIME_DIR/sessions (arena's plugin), read for the deck.
import type { Sfx } from "./sfx-core"
import type { Card } from "./board-core"

export type State = "idle" | "working" | "done" | "waiting" | "stalled"
export type Session = {
  id: string
  state: State
  since: number
  at: number
  cwd: string
  repo: string
  socket: string
  pane: string
  said: string | null
  doing: string | null
  /** from the statusline's meter, `<id>.meter` beside the record */
  ctx?: number
  model?: string | null
}

const ORDER: Record<State, number> = { stalled: 0, waiting: 1, done: 2, working: 3, idle: 4 }
const STATES = Object.keys(ORDER)
/** a turn this long that lands is worth a chime: you have likely looked away */
const LONG_TURN_S = 120

/** the record shape's major version this reader knows; a newer record is left out */
const VERSION = 1

export function parse(text: string): Session | null {
  try {
    const r = JSON.parse(text)
    if (r?.v > VERSION) return null
    return typeof r?.id === "string" && STATES.includes(r.state) ? (r as Session) : null
  } catch { return null }
}

export function metered(s: Session, text: string | null): Session {
  try {
    const m = text ? JSON.parse(text) : null
    return typeof m?.ctx === "number" ? { ...s, ctx: m.ctx, model: m.model ?? null } : s
  } catch { return s }
}

/** a session outside tmux has no pane to ask after: one silent this long, or whose cwd is gone, has likely crashed */
const SILENT_S = 24 * 3600

/** `live` holds "<socket> <pane>" for every pane the tmux servers have; a crash leaves a record behind */
export const alive = (s: Session, live: Set<string>, now: number, cwdExists: (cwd: string) => boolean) =>
  s.pane ? live.has(`${s.socket} ${s.pane}`) : now - s.at < SILENT_S && cwdExists(s.cwd)

export const mine = (all: Session[]) =>
  [...all].sort((a, b) => ORDER[a.state] - ORDER[b.state] || a.repo.localeCompare(b.repo))

export const nextUp = (all: Session[]) => mine(all)[0] ?? null

/** what waits on you, in words: babylon's open asks (`asks`), then the sessions whose turn died, then those waiting on an answer */
export const waiting = (all: Session[], asks: Card[]): string[] => [
  ...asks.flatMap((t) => (t.ask ? [`#${t.id} asks: ${t.ask.question}`] : [])),
  ...mine(all).flatMap((s) =>
    s.state === "stalled" ? [`${s.repo} stalled`] : s.state === "waiting" ? [`${s.repo} waits${s.doing ? `: ${s.doing}` : ""}`] : []),
]

/** the sounds a change from `before` to `after` earns */
export function chimes(before: Map<string, Session>, after: Session[], now: number): Sfx[] {
  const out: Sfx[] = []
  for (const s of after) {
    const was = before.get(s.id)
    if (!was || was.state === s.state) continue
    if (s.state === "waiting") out.push("decision")
    else if (s.state === "done" && was.state === "working" && now - was.since >= LONG_TURN_S) out.push("landing")
  }
  return out
}

/** the `-L` that reaches the session's tmux server */
export const arenaTarget = (s: { socket: string }) => ["-L", s.socket.split("/").pop() || "default"]

/** what `arena` takes to open its inbox (Your move); `socket` is the board's tmux server, null for the default one */
export const inboxArgs = (socket: string | null) => [...(socket ? arenaTarget({ socket }) : []), "inbox"]

/** arena's window in a client list: the kitty started with the class `arena`, or one started by hand, which has kitty's own class and the title `arena` */
export const findArena = <C extends { class: string; title: string }>(clients: C[]): C | undefined =>
  clients.find((c) => c.class === "arena" || (c.class === "kitty" && c.title === "arena"))

/** what `arena` takes to open on a needs-you item: its ticket's card, or the inbox when it has no ticket */
export const itemArgs = (ticket: number | null, socket: string | null) =>
  ticket === null ? inboxArgs(socket) : [...(socket ? arenaTarget({ socket }) : []), "board", String(ticket)]

/** what a fresh arena launches with: `show` and `inbox` only tell a running arena (and exit 3 when none runs), so they are dropped; `board N` opens on its card itself */
export function launchArgs(args: string[]): string[] {
  const out: string[] = []
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "show") i++
    else if (args[i] !== "inbox") out.push(args[i])
  }
  return out
}

/** whether `args` tell a running arena (show/inbox) rather than open one on something */
export const tellsOnly = (args: string[]) => args.includes("show") || args.includes("inbox")

/** what `arena` takes to open the plan on a ticket */
export const planArgs = (ticket: number, socket: string | null) => [...(socket ? arenaTarget({ socket }) : []), "plan", String(ticket)]
