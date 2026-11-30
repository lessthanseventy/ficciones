// The units a switch left on the old build (ficciones-restart-pending's file), shown as a quiet
// mark in the bar until they move on idle or `mise run shell:restart`.
import { createState } from "ags"
import Gio from "gi://Gio?version=2.0"
import GLib from "gi://GLib?version=2.0"

const FILE = `${GLib.get_user_state_dir()}/ficciones/restart-pending`

export const [pending, setPending] = createState<string[]>([])

function refresh() {
  try {
    const [ok, bytes] = GLib.file_get_contents(FILE)
    const lines = ok ? new TextDecoder().decode(bytes).split("\n").filter(Boolean) : []
    setPending([...new Set(lines)].sort())
  } catch { setPending([]) }
}

GLib.mkdir_with_parents(GLib.path_get_dirname(FILE), 0o755)
const monitor = Gio.File.new_for_path(FILE).monitor_file(Gio.FileMonitorFlags.NONE, null)
// pinned: no closure holds it once the module has run, and a collected monitor goes silent
;(globalThis as { pendingMonitor?: Gio.FileMonitor }).pendingMonitor = monitor
monitor.connect("changed", refresh)
refresh()
