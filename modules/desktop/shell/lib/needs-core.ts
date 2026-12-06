// The pure half of the desktop's needs-you notices: one notice per item id in shell.json's needs_you whose tier is now.
import type { Item } from "./board-core"

/** The items that raise a notice, and so the N of "▲ N need you": tier now, or none, as before tiers existed; later and system never, nor a status-only one (it asks nothing of the human). */
export const noticed = (all: Item[]) => all.filter((i) => !i.status && (i.tier === null || i.tier === "now"))

/** New ids are raised, ids that left are closed. `seen` is the new ids, which the caller records as raised. */
export function plan(raised: ReadonlySet<string>, all: Item[]) {
  const now = noticed(all)
  const ids = new Set(now.map((i) => i.id))
  return {
    raise: now.filter((i) => !raised.has(i.id)),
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


const LINE = 90

/** The first line of an item's text, without a trailing "(…)" aside (the pass-on why), cut to one notice line; the options and the why stay on the card. */
export const oneLine = (text: string): string => {
  const line = (text.split("\n")[0] ?? "").replace(/\s*\([^()]*\)\s*$/, "").trim()
  return line.length > LINE ? `${line.slice(0, LINE - 1).trimEnd()}…` : line
}

/** notify-send, blocking until the body is clicked, which opens the card. */
export function noticeArgv(i: Item, n: number): string[] {
  return [
    "notify-send", "-a", "arena", ...(i.tier === "now" ? ["-u", "critical"] : []), "-h", `string:${HINT}:${i.id}`, "-A", "default=open",
    `▲ ${n} need you`, oneLine(i.text),
  ]
}

/** A try item opens the link babylon put in it (the project's own address, which only babylon can name); without one, its checks page on babylon's own port, which answers whether or not the web proxy is on. */
export const tryUrl = (i: Item): string | null => i.kind !== "try" || i.ticket === null ? null : i.link ?? `http://localhost:4050/try/${i.ticket}`

