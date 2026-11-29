// The backdrop's shaders: `shader-host` (modules/desktop/shader-host) draws one as a monitor's
// background layer on the GPU, with no X server. This starts, stops and freezes it per monitor,
// as lib/xscreensaver.ts does a hack.
import Gio from "gi://Gio?version=2.0"
import { execAsync } from "ags/process"
import { setting } from "./settings"
import { PALETTE, HUES } from "./palette"

let shaders: string[] = []
const running = new Map<string, { p: Gio.Subprocess; paused: boolean }>() // monitor connector → its shader-host

/** The shaders there are, once (empty when shader-host is missing). */
export async function loadShaders() {
  try { shaders = (await execAsync(["shader-host", "--list"])).split("\n").map((s) => s.trim()).filter(Boolean) } catch { shaders = [] }
  return shaders
}
export const shaderNames = () => shaders

/** Start `name` as `connector`'s background; the one already there stops first. It draws
 * backdrop.hackHz times a second at most, at backdrop.hackScale of the monitor. `ended` is
 * called when it exits by itself (a shader that fails, or a GPU reset), not when stopped. */
export function startShader(connector: string, name: string, ended: () => void): boolean {
  stopShader(connector)
  const hz = String(Math.max(1, Math.round(setting("backdrop.hackHz").peek())))
  const scale = String(Math.min(1, Math.max(0.25, setting("backdrop.hackScale").peek())))
  const palette = HUES.map((h) => PALETTE[h].replace("#", "")).join(",")
  try {
    // --scope execs, so the pid is shader-host's own and a signal reaches it
    const argv = ["systemd-run", "--user", "--scope", "--quiet", "--slice=backdrop.slice", "--", "shader-host", connector, name, hz, scale, palette]
    const p = Gio.Subprocess.new(argv, Gio.SubprocessFlags.NONE)
    const r = { p, paused: false }
    running.set(connector, r)
    p.wait_async(null, () => {
      if (running.get(connector) !== r) return
      running.delete(connector)
      console.error(`shader-host ${connector} ${name}: ended (wait status ${p.get_status()})`)
      ended()
    })
    return true
  } catch (e) { console.error("shader-host:", String(e)); return false }
}

export function stopShader(connector: string) {
  const r = running.get(connector)
  if (!r) return
  running.delete(connector)
  // a stopped process holds a TERM until it is continued
  if (r.paused) r.p.send_signal(18)
  r.p.send_signal(15)
}

/** Freeze or thaw the shader on `connector`: a stopped one draws nothing and its last frame stays. */
export function pauseShader(connector: string, paused: boolean) {
  const r = running.get(connector)
  if (!r || r.paused === paused) return
  r.paused = paused
  r.p.send_signal(paused ? 19 : 18)
}
