// The command log: what just happened, one line each, the way lazygit's log shows the git it
// ran. Sources colour the line (design: the bottom deck) — the shell's own actions, notices,
// agent events, Hyprland's events, journal warnings. Bounded; the deck's row shows the tail,
// its drawer the lot with source filters.
import { createState } from "ags"
import { execAsync, subprocess } from "ags/process"
import Notifd from "gi://AstalNotifd"
import Battery from "gi://AstalBattery"
import Network from "gi://AstalNetwork"
import Bluetooth from "gi://AstalBluetooth"
import { hypr } from "./hypr"
import { insertEntry, parseJournalLine, parsePacman, type Src, type Level, type Entry } from "./log-core"

export { unitName, type Src, type Level, type Entry } from "./log-core"

let seq = 0
export const [log, setLog] = createState<Entry[]>([])

export function logEvent(src: Src, text: string, level: Level = "normal") {
  logAt(Date.now(), src, text, level)
}
/** A line with its own time — the backfill at start puts the past in order. */
export function logAt(t: number, src: Src, text: string, level: Level = "normal") {
  setLog((l) => insertEntry(l, ++seq, t, src, text, level))
}

// ── Hyprland: only what is rare and worth a line — monitors and config. Workspace switches
// and window open/close were tried and drowned the row.
hypr.connect("event", (_, ev: string, args: string) => {
  switch (ev) {
    case "monitoradded": logEvent("hypr", `monitor ${args} plugged`); break
    case "monitorremoved": logEvent("hypr", `monitor ${args} gone`, "warn"); break
    case "configreloaded": logEvent("hypr", "config reloaded"); break
    case "screencast": { const [st, owner] = args.split(","); logEvent("hypr", `screen capture ${st === "1" ? "started" : "stopped"} (${owner === "1" ? "a window" : "a monitor"})`, st === "1" ? "warn" : "dim"); break }
  }
})

// ── the past, at start: the log is a viewer, not just a ticker ────────────────────────────
// notices still up, the journal at warning and above, pacman's last upgrades (Arch)
function backfill() {
  for (const n of Notifd.get_default().get_notifications()) {
    const u = n.urgency === Notifd.Urgency.CRITICAL ? "crit" : n.urgency === Notifd.Urgency.LOW ? "dim" : "normal"
    logAt(n.time * 1000, "notice", `${n.appName || "notice"}: ${n.summary}`, u)
  }
  const journal = (args: string[]) => execAsync(["journalctl", ...args, "-p", "4", "-n", "80", "-o", "json", "-q", "--no-pager"]).then((out) => {
    for (const l of out.trim().split("\n")) {
      const e = parseJournalLine(l)
      if (e) logAt(e.t, "journal", e.text, e.level)
    }
  }).catch(() => {})
  journal([]); journal(["--user"])
  execAsync(["tail", "-n", "600", "/var/log/pacman.log"]).then((out) => {
    for (const e of parsePacman(out, 30)) logAt(e.t, "sys", e.text, "dim")
  }).catch(() => {})
}
backfill()

// ── sys: power, network, bluetooth — transitions only ─────────────────────────────────────
const bat = Battery.get_default()
let lowSaid = false
bat.connect("notify::charging", () => logEvent("sys", bat.charging ? "charging" : "on battery", "dim"))
bat.connect("notify::percentage", () => {
  const p = bat.percentage
  if (!bat.charging && p <= 0.1 && !lowSaid) { lowSaid = true; logEvent("sys", `battery ${Math.round(p * 100)}%`, "warn") }
  if (p > 0.15) lowSaid = false
})
const net = Network.get_default()
let ssid = net.wifi?.ssid ?? null
const netTick = () => {
  const now = net.wifi?.ssid ?? null
  if (now !== ssid) { logEvent("sys", now ? `wifi ${now}` : "wifi down", now ? "normal" : "warn"); ssid = now }
}
// the wifi object arrives after NetworkManager does, and is replaced with the adapter
let wifi: typeof net.wifi | null = null
const wifiHook = () => {
  if (net.wifi && net.wifi !== wifi) { wifi = net.wifi; wifi.connect("notify::ssid", netTick) }
  netTick()
}
net.connect("notify::wifi", wifiHook)
wifiHook()
const bt = Bluetooth.get_default()
const btHook = (d: Bluetooth.Device) => d.connect("notify::connected", () => logEvent("sys", `${d.alias || d.name} ${d.connected ? "connected" : "disconnected"}`, "dim"))
for (const d of bt.get_devices()) btHook(d)
bt.connect("device-added", (_, d: Bluetooth.Device) => btHook(d))

// ── the shell's own warnings and criticals, followed from its unit's journal. Not a JS
// GLib.log_set_writer_func: a C library logging while GC disposes its objects (astal-wireplumber
// on a Bluetooth drop) runs that JS mid-GC and GJS aborts the shell (2026-09-10, 2026-09-11)
subprocess(["journalctl", "--user", "-u", "astal-shell", "-p", "4", "-f", "-n", "0", "-o", "json", "-q"], (l: string) => {
  try {
    const j = JSON.parse(l)
    const msg = typeof j.MESSAGE === "string" ? j.MESSAGE : "(binary)"
    logEvent("shell", msg.split("\n")[0], Number(j.PRIORITY ?? 4) <= 3 ? "crit" : "warn")
  } catch { /* not json */ }
}, () => {})
