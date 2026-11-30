// System load from /proc, polled once a second and shared by every consumer (bar cells, the
// cat, later the PERF pane). One reader, many accessors: /proc is cheap but not free.
import { createPoll } from "./poll"
import { readFile } from "ags/file"
import { cpuBusy, memInfo, netRates, diskSectors, rootDeviceOf, type Iface } from "./perf-core"

export { BREAKS, tempFrac, tier, rate, stats, type Tier } from "./perf-core"

export type Perf = {
  cpu: number        // 0..1 busy fraction over the last tick
  mem: number        // 0..1 used fraction (MemTotal - MemAvailable)
  memUsedGb: number
  memTotalGb: number
  rx: number         // bytes/s, all non-lo interfaces
  tx: number
  load1: number
  cpuHist: number[]   // last 120 samples, oldest first
  memHist: number[]
  netHist: number[]   // (rx+tx) / NET_HOT
  disk: number        // bytes/s read+written on the root disk
  diskHist: number[]  // / DISK_HOT
  temp: number        // °C, the CPU package
  tempHist: number[]  // / 100
  cores: number[]     // per-core busy fraction
  coreHist: number[][] // per core, last CORE_HIST samples, oldest first
  load5: number
  load15: number
  swapUsed: number    // GB
  swapTotal: number
  cached: number      // GB (Cached + Buffers)
  ifaces: Iface[]  // bytes/s per interface
}

/** 10 MB/s reads as fully hot on the net meter. */
export const NET_HOT = 10 * 1048576
const HIST = 120
/** per-core history is shorter: twenty sparklines of two minutes would be noise */
export const CORE_HIST = 40
const cpuHist: number[] = [], memHist: number[] = [], netHist: number[] = []
const coreHist: number[][] = []
const push = (a: number[], x: number, max = HIST) => { a.push(x); if (a.length > max) a.shift() }

let prevCpu: [number, number][] = []          // per line: [idle, total]; index 0 = all
let prevNet: Map<string, [number, number]> = new Map()
let prevNetT = 0

/** [all, ...cores] busy fractions over the last tick. */
function readCpu(): number[] {
  const { busy, next } = cpuBusy(readFile("/proc/stat"), prevCpu)
  prevCpu = next
  return busy
}

const readMem = () => memInfo(readFile("/proc/meminfo"))

function readNet() {
  const now = Date.now()
  const { rx, tx, ifaces, next } = netRates(readFile("/proc/net/dev"), prevNet, prevNetT ? (now - prevNetT) / 1000 : 0)
  prevNet = next
  prevNetT = now
  return { rx, tx, ifaces }
}

function sample(): Perf {
  const [cpu, ...cores] = readCpu()
  const m = readMem()
  const n = readNet()
  const [load1, load5, load15] = readFile("/proc/loadavg").split(" ").slice(0, 3).map(Number)
  push(cpuHist, cpu); push(memHist, m.mem); push(netHist, Math.min(1, (n.rx + n.tx) / NET_HOT))
  const d = diskRate(); push(diskHist, Math.min(1, d / DISK_HOT))
  const temp = pkgTemp(); push(tempHist, Math.min(1, temp / 100))   // °/100, so mean/peak read true; sparks map it through tempFrac
  cores.forEach((c, i) => { coreHist[i] ??= []; push(coreHist[i], c, CORE_HIST) })
  return { cpu, ...m, ...n, load1: load1 || 0, load5: load5 || 0, load15: load15 || 0, cpuHist, memHist, netHist, cores, coreHist, disk: d, diskHist, temp, tempHist }
}

// ── the root disk's i/o and the package temperature ────────────────────────────────────
export const DISK_HOT = 200 * 1048576 // 200 MB/s reads as a full spark
const diskHist: number[] = []
const tempHist: number[] = []
let lastSectors = -1, lastDiskT = 0
/** /proc/diskstats for the whole device under / (nvme0n1 for nvme0n1p2): sectors read + written */
function diskRate(): number {
  try {
    const sectors = diskSectors(readFile("/proc/diskstats"), rootDevice())
    if (sectors === null) return 0
    const now = Date.now()
    const rate = lastSectors < 0 ? 0 : ((sectors - lastSectors) * 512) / Math.max(0.001, (now - lastDiskT) / 1000)
    lastSectors = sectors; lastDiskT = now
    return Math.max(0, rate)
  } catch { return 0 }
}
let rootDev = ""
/** the whole device under /: nvme0n1 for /dev/nvme0n1p2, sda for /dev/sda3 */
function rootDevice(): string {
  if (rootDev) return rootDev
  try {
    rootDev = rootDeviceOf(readFile("/proc/self/mountinfo"))
  } catch { rootDev = "" }
  return rootDev
}
let tempZone = ""
/** the x86_pkg_temp zone (or TCPU), in °C */
function pkgTemp(): number {
  try {
    if (!tempZone) {
      for (let i = 0; i < 32; i++) {
        let t = ""
        try { t = readFile(`/sys/class/thermal/thermal_zone${i}/type`).trim() } catch { break }
        if (t === "x86_pkg_temp" || (t === "TCPU" && !tempZone)) { tempZone = `/sys/class/thermal/thermal_zone${i}/temp`; if (t === "x86_pkg_temp") break }
      }
    }
    return tempZone ? Number(readFile(tempZone).trim()) / 1000 : 0
  } catch { return 0 }
}

export const perf = createPoll<Perf>(
  { cpu: 0, mem: 0, memUsedGb: 0, memTotalGb: 0, rx: 0, tx: 0, load1: 0, load5: 0, load15: 0, cpuHist, memHist, netHist, cores: [], coreHist, swapUsed: 0, swapTotal: 0, cached: 0, ifaces: [], disk: 0, diskHist, temp: 0, tempHist },
  1000,
  sample,
)
