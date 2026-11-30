// The pure half of lib/top.ts: what `ps` and `ip -j -4 addr` print, as rows.

export type Proc = { pid: number; cpu: number; mem: number; comm: string }

/** The first `rows` lines of `ps -eo pid,pcpu,pmem,comm --no-headers`; a command name may hold spaces. */
export function parsePs(out: string, rows: number): Proc[] {
  return out.trim().split("\n").filter(Boolean).slice(0, rows).map((l) => {
    const [pid, cpu, mem, ...comm] = l.trim().split(/\s+/)
    return { pid: Number(pid), cpu: Number(cpu), mem: Number(mem), comm: comm.join(" ") }
  })
}

/** `iface: addr` for every interface with an IPv4, from the JSON of `ip -j -4 addr`; text that is no such JSON holds none. */
export function parseAddrs(json: string): Record<string, string> {
  const out: Record<string, string> = {}
  try {
    for (const i of JSON.parse(json)) for (const a of i.addr_info ?? []) if (a.family === "inet") out[i.ifname] = a.local
  } catch { return {} }
  return out
}
