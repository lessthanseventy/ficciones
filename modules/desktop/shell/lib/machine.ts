// Runs a machine action (lib/machine-core): one run per action at a time, its output kept for the
// dashboard's MACHINE card, and a notice at the end, ok or failed with its last lines.
import { createState } from "ags"
import Gio from "gi://Gio?version=2.0"
import GLib from "gi://GLib?version=2.0"

import { logEvent } from "./log"
import { type MachineAction, lastLines, parseList, runArgv } from "./machine-core"

const LIST = `${GLib.get_user_data_dir()}/ficciones/machine-actions.json`
const COMMAND = `${GLib.get_home_dir()}/.local/bin/machine-action`

const load = (): MachineAction[] => {
  try {
    return parseList(new TextDecoder().decode(GLib.file_get_contents(LIST)[1]))
  } catch (e) {
    logEvent("shell", `machine: no action list at ${LIST}: ${e}`, "warn")
    return []
  }
}

/** The installed list, read once at start: a switch that changes it shows here when the shell next restarts
 * (nothing triggers that restart); until then an id the list dropped fails in `machine-action run` with a word. */
export const MACHINE_ACTIONS = load()

export const [running, setRunning] = createState<Set<string>>(new Set())
/** the last run's output, newest lines last */
export const [output, setOutput] = createState<{ id: string; lines: string[]; ok: boolean | null }>({ id: "", lines: [], ok: null })

// Two actions may run together; the panel follows the one started last.
let latest = ""
const show = (id: string, lines: string[], ok: boolean | null) => { if (latest === id) setOutput({ id, lines, ok }) }

export async function runMachine(id: string) {
  const a = MACHINE_ACTIONS.find((x) => x.id === id)
  if (!a || running.peek().has(id)) return
  setRunning((s) => new Set(s).add(id))
  latest = id
  setOutput({ id, lines: [`$ ${a.label}`], ok: null })
  logEvent("shell", `machine: ${a.label}`)
  const lines: string[] = []
  let ok = false
  try {
    const p = new Gio.Subprocess({ argv: runArgv(a, COMMAND), flags: Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_MERGE })
    p.init(null)
    const pipe = p.get_stdout_pipe()
    if (!pipe) throw new Error("no output pipe")
    const out = new Gio.DataInputStream({ base_stream: pipe })
    for (;;) {
      const [line] = await new Promise<[string | null]>((res, rej) =>
        out.read_line_async(GLib.PRIORITY_DEFAULT, null, (_s, r) => { try { res([out.read_line_finish_utf8(r)[0]]) } catch (e) { rej(e) } }))
      if (line === null) break
      lines.push(line)
      show(id, [`$ ${a.label}`, ...lastLines(lines, 7)], null)
    }
    await new Promise<void>((res) => p.wait_async(null, () => res()))
    ok = p.get_successful()
  } catch (e) {
    lines.push(String(e))
  } finally {
    setRunning((s) => { const n = new Set(s); n.delete(id); return n })
  }
  show(id, [`$ ${a.label} ${ok ? "ok" : "failed"}`, ...lastLines(lines, 7)], ok)
  logEvent("shell", `machine: ${a.label} ${ok ? "ok" : "failed"}`, ok ? "normal" : "warn")
}
