// Funes on the launcher: it remembers everything run — apps, shell lines, files, sums — and
// ranks by recency and frequency, so what you reach for is on top and an empty prompt shows
// what you reached for last. One JSON file in the state dir; frecency = count decayed by age
// (halves every four days). Funes, of course, forgot nothing, which was his trouble: entries
// unused for ninety days are let go.
import GLib from "gi://GLib?version=2.0"
import { load, score as scoreAt, remembered, topMemories, type Memory } from "./funes-core"

export type { Memory }

const FILE = `${GLib.get_user_state_dir()}/astal-shell/funes.json`
let mem: Record<string, Memory> = {}

try {
  const [ok, bytes] = GLib.file_get_contents(FILE)
  if (ok) mem = load(new TextDecoder().decode(bytes))
} catch { /* first run */ }

function save() {
  try {
    GLib.mkdir_with_parents(GLib.path_get_dirname(FILE), 0o755)
    GLib.file_set_contents(FILE, JSON.stringify(mem))
  } catch (e) { console.error("funes:", String(e)) }
}

export function remember(m: Omit<Memory, "count" | "last">) {
  mem = remembered(mem, m, Date.now())
  save()
}

export const score = (mode: string, key: string): number => scoreAt(mem, mode, key, Date.now())

/** The most-reached-for, across modes, for the empty prompt. */
export function recent(n: number, modes?: string[]): Memory[] {
  return topMemories(mem, n, Date.now(), modes)
}

export const times = (mode: string, key: string) => mem[`${mode}:${key}`]?.count ?? 0
