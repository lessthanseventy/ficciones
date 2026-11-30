// The pure half of lib/log.ts: how a line joins the log, and how journal and pacman lines read.

export type Src = "shell" | "notice" | "agent" | "hypr" | "journal" | "sys"
export type Level = "dim" | "normal" | "warn" | "crit"
export type Entry = { id: number; t: number; src: Src; text: string; level: Level; count: number }

export const CAP = 400

/** journal identifiers can be paths (/usr/lib/xdg-desktop-portal-…): the last segment */
export const unitName = (u: string) => u.replace(/\.service$/, "").split("/").pop() || u

/**
 * The log with a line added, in time order. The same line again right after (same source, same
 * text) is one entry, ×N. The log is cut to its newest `CAP`. `id` is what a new entry is called.
 */
export function insertEntry(l: Entry[], id: number, t: number, src: Src, text: string, level: Level): Entry[] {
  text = text.replace(/\s+/g, " ").trim()
  let i = l.length
  while (i > 0 && l[i - 1].t > t) i--
  const prev = l[i - 1]
  if (prev && prev.src === src && prev.text === text) {
    const n = [...l]; n[i - 1] = { ...prev, t, count: prev.count + 1 }
    return n
  }
  const e: Entry = { id, t, src, text, level, count: 1 }
  const n = [...l.slice(0, i), e, ...l.slice(i)]
  return n.length > CAP ? n.slice(n.length - CAP) : n
}

/** One line of `journalctl -o json` as a log line, or null for a line that is no JSON. */
export function parseJournalLine(l: string): { t: number; text: string; level: Level } | null {
  try {
    const j = JSON.parse(l)
    const msg = typeof j.MESSAGE === "string" ? j.MESSAGE : "(binary)"
    const unit = unitName(String(j.SYSLOG_IDENTIFIER ?? j._SYSTEMD_UNIT ?? "?"))
    return { t: Number(j.__REALTIME_TIMESTAMP ?? 0) / 1000, text: `${unit}: ${msg}`, level: Number(j.PRIORITY ?? 4) <= 3 ? "crit" : "dim" }
  } catch { return null }
}

/** The last `n` package changes of a pacman.log tail, as log lines. */
export function parsePacman(out: string, n: number, now = Date.now()): { t: number; text: string }[] {
  const res: { t: number; text: string }[] = []
  for (const l of out.split("\n").filter((l) => /\[ALPM\] (upgraded|installed|removed) /.test(l)).slice(-n)) {
    const m = l.match(/^\[([^\]]+)\] \[ALPM\] (.*)$/)
    // pacman writes the offset as -0500, which only the colon form parses everywhere
    if (m) res.push({ t: Date.parse(m[1].replace(/([+-]\d\d)(\d\d)$/, "$1:$2")) || now, text: `pacman: ${m[2]}` })
  }
  return res
}
