import app from "ags/gtk4/app"
import type Astal from "gi://Astal?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import Hyprland from "gi://AstalHyprland"
import { createState, type Accessor } from "ags"

/**
 * The monitors a surface can be built on. GTK lists a plugged-in monitor a moment before the
 * compositor has named it, and every per-monitor surface reads the connector once to find its
 * workspaces and windows — so a monitor is held back until it has its name.
 */
export function namedMonitors(plugged: Accessor<Gdk.Monitor[]>): Accessor<Gdk.Monitor[]> {
  const awaited = new WeakSet<Gdk.Monitor>()
  const named = () => plugged.peek().filter((m) => {
    if (!m.connector && !awaited.has(m)) { awaited.add(m); m.connect("notify::connector", () => setMonitors(named())) }
    return !!m.connector
  })
  const [monitors, setMonitors] = createState(named())
  plugged.subscribe(() => setMonitors(named()))
  return monitors
}

/**
 * Put `win` on `on`, or on the monitor the compositor has focused. A monitor unplugged since is
 * never used (the window would show nothing, or nowhere): it falls back to where the window is
 * if that still exists, else to any monitor left.
 */
export function moveToFocusedMonitor(win: Astal.Window, on?: Gdk.Monitor) {
  const live = app.get_monitors()
  const name = Hyprland.get_default().focusedMonitor?.name
  const mon = [on, live.find((m) => m.connector === name), win.gdkmonitor, live[0]].find((m) => m && live.includes(m))
  if (mon) win.gdkmonitor = mon
}
