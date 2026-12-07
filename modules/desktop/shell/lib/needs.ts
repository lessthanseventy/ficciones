// Runs the argv of a needs-you row's button (surfaces/Hub.tsx); a failure is logged.
import Gio from "gi://Gio?version=2.0"
import { logEvent } from "./log"

export function run(argv: string[]) {
  try {
    const p = Gio.Subprocess.new(argv, Gio.SubprocessFlags.STDERR_SILENCE)
    p.wait_async(null, (_, r) => {
      try { p.wait_finish(r) } catch { /* reported below */ }
      if (!p.get_successful()) logEvent("agent", `${argv.join(" ")} exited ${p.get_exit_status()}`, "warn")
    })
  } catch (e) { logEvent("agent", `${argv.join(" ")}: ${String(e)}`, "warn") }
}
