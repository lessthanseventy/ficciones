// VPN: what is up (wireguard / tun / tailscale interfaces from `ip -j link`), Mullvad's own
// state through its CLI (installed and logged in here), and the wg-quick configs under
// /etc/wireguard. The rail's item shows on/off; its card lists them, click to toggle.
// The parsers are tested (vpn-core); a tunnel change is Andrew's to make.
import { createDistinctPoll as createPoll } from "./poll"
import { createState } from "ags"
import { execAsync, subprocess } from "ags/process"
import { timeout, type Timer } from "ags/time"
import Gio from "gi://Gio?version=2.0"
import { logEvent } from "./log"
import { upTunnels, parseStatus, parseRelay, parseExpiry } from "./vpn-core"

export const vpn = createPoll<string[]>([], 5000, async () => {
  try { return upTunnels(await execAsync(["ip", "-j", "link"])) } catch { return [] }
})

export type Mullvad = { present: boolean; connected: boolean; state: string; location: string; relay: string; expires: string }
const NONE: Mullvad = { present: false, connected: false, state: "", location: "", relay: "", expires: "" }
// the relay and the account's expiry barely change: fetched with a status read, at most every
// 5 min (so they can lag until the tunnel next changes). The status is read when
// `mullvad status listen` says the tunnel changed, not on a timer.
let relay = "", expires = "", slowAt = 0
const [mullvad, setMullvad] = createState<Mullvad>(NONE)
export { mullvad }
async function readMullvad(): Promise<Mullvad> {
  try {
    const { state, connected, location } = parseStatus(await execAsync(["mullvad", "status"]))
    if (Date.now() - slowAt > 300_000) {
      slowAt = Date.now()
      relay = parseRelay(await execAsync(["mullvad", "relay", "get"]).catch(() => ""))
      expires = parseExpiry(await execAsync(["mullvad", "account", "get"]).catch(() => ""))
    }
    return { present: true, connected, state, location, relay, expires }
  } catch { return NONE }
}
let reading = false, again = false, burst: Timer | null = null
async function refreshMullvad() {
  if (reading) { again = true; return }
  reading = true
  try {
    const next = await readMullvad()
    if (JSON.stringify(next) !== JSON.stringify(mullvad.peek())) setMullvad(next)
  } finally {
    reading = false
    if (again) { again = false; refreshMullvad() }
  }
}
// one read per burst: a connect prints several lines
const onMullvadLine = () => { if (!burst) burst = timeout(200, () => { burst = null; refreshMullvad() }) }
function listenMullvad() {
  refreshMullvad()
  try {
    // a daemon restart ends the listener: read again and re-attach in a while
    subprocess(["mullvad", "status", "listen"], onMullvadLine, () => {}).connect("exit", () => timeout(30_000, listenMullvad))
  } catch { /* no mullvad CLI: the status stays NONE */ }
}
listenMullvad()
export const mullvadToggle = async () => {
  const on = mullvad.peek().connected
  logEvent("shell", `mullvad ${on ? "disconnect" : "connect"}`)
  try { await execAsync(["mullvad", on ? "disconnect" : "connect"]) } catch (e) { logEvent("shell", `mullvad: ${e}`, "warn") }
}

/** the wg-quick configs: /etc/wireguard/<name>.conf — up/down through polkit (pkexec) */
export function wgConfigs(): string[] {
  try {
    const e = Gio.File.new_for_path("/etc/wireguard").enumerate_children("standard::name", 0, null)
    const out: string[] = []
    let i: Gio.FileInfo | null
    while ((i = e.next_file(null))) if (i.get_name().endsWith(".conf")) out.push(i.get_name().replace(/\.conf$/, ""))
    return out.sort()
  } catch { return [] }
}
export const wgToggle = async (name: string, up: boolean) => {
  logEvent("shell", `wg-quick ${up ? "up" : "down"} ${name}`)
  try { await execAsync(["pkexec", "wg-quick", up ? "up" : "down", name]) } catch (e) { logEvent("shell", `wg-quick: ${String(e).split("\n")[0]}`, "warn") }
}
