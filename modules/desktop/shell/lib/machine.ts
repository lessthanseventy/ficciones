// Runs a machine action (lib/machine-core): one run per action at a time, its output kept for the
// Hub's panel, and a notice at the end, ok or failed with its last lines.
import { createState } from "ags"
import Gio from "gi://Gio?version=2.0"
import GLib from "gi://GLib?version=2.0"
import { execAsync } from "ags/process"
import { logEvent } from "./log"
import { MACHINE_ACTIONS, lastLines, runArgv } from "./machine-core"

const REPO = `${GLib.get_home_dir()}/projects/ficciones`

export const [running, setRunning] = createState<Set<string>>(new Set())
/** the last run's output, newest lines last */
export const [output, setOutput] = createState<{ id: string; lines: string[]; ok: boolean | null }>({ id: "", lines: [], ok: null })

const notify = (summary: string, body: string) => execAsync(["notify-send", "-a", "machine", summary, body]).catch(() => {})

export async function runMachine(id: string) {
  const a = MACHINE_ACTIONS.find((x) => x.id === id)
  if (!a || running.peek().has(id)) return
  setRunning((s) => new Set(s).add(id))
  setOutput({ id, lines: [`$ ${a.label}`], ok: null })
  logEvent("shell", `machine: ${a.label}`)
  const lines: string[] = []
  let ok = false
  try {
    const p = new Gio.Subprocess({ argv: runArgv(a, REPO), flags: Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_MERGE })
    p.init(null)
    const pipe = p.get_stdout_pipe()
    if (!pipe) throw new Error("no output pipe")
    const out = new Gio.DataInputStream({ base_stream: pipe })
    for (;;) {
      const [line] = await new Promise<[string | null]>((res, rej) =>
        out.read_line_async(GLib.PRIORITY_DEFAULT, null, (_s, r) => { try { res([out.read_line_finish_utf8(r)[0]]) } catch (e) { rej(e) } }))
      if (line === null) break
      lines.push(line)
      setOutput({ id, lines: lastLines(lines, 8), ok: null })
    }
    await new Promise<void>((res) => p.wait_async(null, () => res()))
    ok = p.get_successful()
  } catch (e) {
    lines.push(String(e))
  } finally {
    setRunning((s) => { const n = new Set(s); n.delete(id); return n })
  }
  setOutput({ id, lines: lastLines(lines, 8), ok })
  logEvent("shell", `machine: ${a.label} ${ok ? "ok" : "failed"}`, ok ? "normal" : "warn")
  void notify(ok ? `${a.label}: ok` : `${a.label}: failed`, ok ? "" : lastLines(lines, 4).join("\n"))
}
