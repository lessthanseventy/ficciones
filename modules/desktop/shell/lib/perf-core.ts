// The pure half of lib/perf.ts: /proc text as load figures, and the tiers and words for them.

export type Iface = { name: string; rx: number; tx: number }

/** [all, ...cores] busy fractions from /proc/stat since `prev` (per line: [idle, total]); `next` is what to pass on the next tick. */
export function cpuBusy(stat: string, prev: [number, number][]): { busy: number[]; next: [number, number][] } {
  const next: [number, number][] = []
  const busy = stat.split("\n").filter((l) => /^cpu\d* /.test(l)).map((l, i) => {
    const f = l.trim().split(/\s+/).slice(1).map(Number)
    const idle = f[3] + f[4]
    const total = f.reduce((a, b) => a + b, 0)
    let b = 0
    const p = prev[i]
    if (p) {
      const dIdle = idle - p[0], dTotal = total - p[1]
      b = dTotal > 0 ? 1 - dIdle / dTotal : 0
    }
    next[i] = [idle, total]
    return Math.max(0, Math.min(1, b))
  })
  return { busy, next }
}

/** /proc/meminfo as used fractions and GB; used is MemTotal − MemAvailable. */
export function memInfo(text: string) {
  const kv: Record<string, number> = {}
  for (const l of text.split("\n")) {
    const m = l.match(/^(\w+):\s+(\d+)/)
    if (m) kv[m[1]] = Number(m[2])
  }
  const GB = 1048576
  const total = kv.MemTotal ?? 1
  const used = total - (kv.MemAvailable ?? 0)
  return {
    mem: used / total, memUsedGb: used / GB, memTotalGb: total / GB,
    cached: ((kv.Cached ?? 0) + (kv.Buffers ?? 0)) / GB,
    swapUsed: ((kv.SwapTotal ?? 0) - (kv.SwapFree ?? 0)) / GB, swapTotal: (kv.SwapTotal ?? 0) / GB,
  }
}

/** /proc/net/dev as bytes/s since `prev` (name → [rx, tx] bytes) `dt` seconds ago; lo is left out, and so are interfaces that never carried a byte. */
export function netRates(dev: string, prev: Map<string, [number, number]>, dt: number) {
  const ifaces: Iface[] = []
  const next = new Map<string, [number, number]>()
  let rx = 0, tx = 0
  for (const l of dev.split("\n").slice(2)) {
    const [name, rest] = l.split(":")
    if (!rest) continue
    const n = name.trim()
    if (n === "lo") continue
    const f = rest.trim().split(/\s+/).map(Number)
    const p = prev.get(n)
    let rrx = 0, rtx = 0
    if (p && dt > 0) { rrx = Math.max(0, (f[0] - p[0]) / dt); rtx = Math.max(0, (f[8] - p[1]) / dt) }
    next.set(n, [f[0], f[8]])
    if (f[0] > 0 || f[8] > 0) ifaces.push({ name: n, rx: rrx, tx: rtx })
    rx += rrx; tx += rtx
  }
  return { rx, tx, ifaces: ifaces.sort((a, b) => b.rx + b.tx - a.rx - a.tx), next }
}

/** The sectors read plus written of device `dev` in /proc/diskstats; null if it is not listed. */
export function diskSectors(stats: string, dev: string): number | null {
  const line = stats.split("\n").find((l) => l.trim().split(/\s+/)[2] === dev)
  if (!line) return null
  const f = line.trim().split(/\s+/)
  return Number(f[5]) + Number(f[9])
}

/** the whole device under /, from /proc/self/mountinfo: nvme0n1 for /dev/nvme0n1p2, sda for /dev/sda3 */
export function rootDeviceOf(mountinfo: string): string {
  const m = mountinfo.split("\n").find((l) => l.split(" ")[4] === "/")
  const src = (m?.split(" - ")[1]?.split(" ")[1] ?? "").replace(/^\/dev\//, "")
  return /^nvme/.test(src) ? src.replace(/p\d+$/, "") : src.replace(/\d+$/, "")
}

export type Tier = "idle" | "busy" | "hot"
/** Where a gauge turns amber and then red is a DIFFERENT question per metric, and one pair of
 *  breaks for all of them was lying: a CPU at a quarter is genuinely working, a machine with
 *  64 GB at a quarter has not started, and a disk at three quarters is not yet a problem. Pairs
 *  are [warm, hot] as fractions; a metric that does not name one gets the CPU's. */
export const BREAKS = {
  cpu: [0.25, 0.75],
  /** RAM you paid for is not a problem until it is nearly gone. */
  mem: [0.5, 0.75],
  /** A throughput gauge is scaled against its own hot mark already, so it reads like a CPU. */
  rate: [0.25, 0.75],
  /** 65..105 °C maps to 0..1, so these are 75 ° and 95 ° on a Tjmax-100 part. */
  temp: [0.25, 0.75],
} as const satisfies Record<string, readonly [number, number]>
/** °C onto 0..1 over 65..105: the colour tier, and the spark, so a spark row is a tier step
 *  (°/100 put every reading from 50° to 99° in the top two rows) */
export const tempFrac = (c: number) => Math.max(0, Math.min(1, (c - 65) / 40))

export function tier(frac: number, breaks: readonly [number, number] = BREAKS.cpu): Tier {
  return frac < breaks[0] ? "idle" : frac < breaks[1] ? "busy" : "hot"
}

export function rate(bytesPerSec: number): string {
  if (bytesPerSec < 1024) return `${Math.round(bytesPerSec)}B`
  if (bytesPerSec < 1048576) return `${(bytesPerSec / 1024).toFixed(0)}K`
  return `${(bytesPerSec / 1048576).toFixed(1)}M`
}

/** Mean and peak of a history window, for the "last two minutes" lines. */
export function stats(h: number[]): { mean: number; peak: number } {
  if (!h.length) return { mean: 0, peak: 0 }
  return { mean: h.reduce((a, b) => a + b, 0) / h.length, peak: Math.max(...h) }
}
