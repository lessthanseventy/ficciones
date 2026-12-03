// The pure half of the desktop's needs-you notices: one notice per item id in shell.json's needs_you whose tier is now.
import type { Item } from "./board-core"

/** The items that raise a notice, and so the N of "▲ N need you": tier now, or none, as before tiers existed; later and system never, nor a status-only one (it asks nothing of the human). */
export const noticed = (all: Item[]) => all.filter((i) => !i.status && (i.tier === null || i.tier === "now"))

/** New ids are raised unless arena is in front, where they are only marked seen; ids that left are closed. */
export function plan(raised: ReadonlySet<string>, all: Item[], arenaInFront: boolean) {
  const now = noticed(all)
  const ids = new Set(now.map((i) => i.id))
  return {
    raise: arenaInFront ? [] : now.filter((i) => !raised.has(i.id)),
    seen: now.map((i) => i.id).filter((id) => !raised.has(id)),
    close: [...raised].filter((id) => !ids.has(id)),
  }
}

/** The ids saved in needs-raised.json; anything corrupt or not a list of strings yields only what is valid. */
export function parseRaised(text: string): string[] {
  try {
    const ids: unknown = JSON.parse(text)
    return Array.isArray(ids) ? ids.filter((id): id is string => typeof id === "string") : []
  } catch { return [] }
}

export const HINT = "x-needs-you"


/** What the notice can run as it stands: an argv, and nothing asked of the human first. */
const runnable = (i: Item) => i.actions.filter((a) => a.argv && !a.needs)

/** notify-send, blocking until an action is chosen: `default` is the click on the body, `aN` the Nth runnable action. */
export function noticeArgv(i: Item, n: number): string[] {
  const acts = runnable(i)
  return [
    "notify-send", "-a", "arena", ...(i.tier === "now" ? ["-u", "critical"] : []), "-h", `string:${HINT}:${i.id}`, "-A", "default=open",
    ...acts.flatMap((a, k) => ["-A", `a${k}=${a.label}`]),
    `▲ ${n} need you`, i.text,
  ]
}

/** A ticket in try has its checks page on babylon's own port, which answers whether or not the web proxy is on; with web names on it is the project's own address: its try list when several of the project's tickets wait, that ticket's page when one does. */
export const tryUrl = (i: Item, all: Item[], web: boolean): string | null => {
  if (i.kind !== "try" || i.ticket === null) return null
  if (!web || i.repo === "") return `http://localhost:4050/try/${i.ticket}`
  const waiting = all.filter((o) => o.kind === "try" && o.repo === i.repo).length
  return `https://${i.repo}.localhost/try${waiting > 1 ? "" : `/${i.ticket}`}`
}

/** The argv an action name printed by notify-send stands for; null for `default` (open) or none. */
export const chosen = (i: Item, name: string): string[] | null => {
  const k = /^a(\d+)$/.exec(name.trim())
  return k ? (runnable(i)[Number(k[1])]?.argv ?? null) : null
}
