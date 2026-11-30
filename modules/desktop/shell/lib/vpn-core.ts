// The pure half of lib/vpn.ts: what `ip -j link` and the mullvad CLI print.

type Link = { ifname: string; link_type?: string; flags?: string[] }

/** The tunnels that are up, from the JSON of `ip -j link`; text that is no such JSON holds none. */
export function upTunnels(json: string): string[] {
  try {
    return (JSON.parse(json) as Link[])
      .filter((l) => (l.link_type === "none" || /^(wg|tun|tap|proton|nord|mullvad)/.test(l.ifname)) && l.flags?.includes("UP") && l.ifname !== "lo")
      .map((l) => l.ifname)
  } catch { return [] }
}

/** `mullvad status`: its first line is the state, and a Location line names where the exit is. */
export function parseStatus(out: string): { state: string; connected: boolean; location: string } {
  const st = out.trim().split("\n")
  const state = st[0]?.trim() ?? ""
  const location = st.find((l) => /location/i.test(l))?.split(":").slice(1).join(":").replace(/\s*IPv[46].*$/, "").trim() ?? ""
  return { state, connected: /^connected/i.test(state), location }
}

/** The relay's location from `mullvad relay get`. */
export const parseRelay = (out: string) => out.split("\n").find((l) => /Location/.test(l))?.split(":")[1]?.trim() ?? ""

/** The account's expiry date (YYYY-MM-DD) from `mullvad account get`. */
export const parseExpiry = (out: string) => out.split("\n").find((l) => /Expires/.test(l))?.split(/:\s+/)[1]?.slice(0, 10) ?? ""
