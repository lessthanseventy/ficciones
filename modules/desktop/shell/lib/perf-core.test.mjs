// node --test lib/perf-core.test.mjs (mise shell:test): /proc text as the load the bar draws.
import { test } from "node:test"
import assert from "node:assert/strict"
import { cpuBusy, memInfo, netRates, diskSectors, rootDeviceOf, tier, tempFrac, rate, stats, BREAKS } from "./perf-core.ts"

const stat = (all, c0) => `cpu  ${all.join(" ")}\ncpu0 ${c0.join(" ")}\nintr 1 2 3\n`

test("cpu: the first read has no earlier one and is idle, the next is busy over the difference", () => {
  const a = cpuBusy(stat([100, 0, 100, 800, 0], [50, 0, 50, 400, 0]), [])
  assert.deepEqual(a.busy, [0, 0])
  // 100 more ticks all round: 75 of them idle in total, 100 idle on core 0
  const b = cpuBusy(stat([110, 0, 115, 875, 0], [50, 0, 50, 500, 0]), a.next)
  assert.deepEqual(b.busy, [0.25, 0])
})

test("cpu: idle counts iowait too, and a tick that did not advance is 0 busy", () => {
  const a = cpuBusy("cpu  0 0 0 100 100\n", [])
  assert.deepEqual(cpuBusy("cpu  0 0 0 100 100\n", a.next).busy, [0])
  assert.deepEqual(cpuBusy("cpu  100 0 0 150 150\n", a.next).busy, [0.5])
})

test("memory: used is total minus available, in GB, with swap and cache", () => {
  const GB = 1048576
  const m = memInfo(`MemTotal: ${8 * GB} kB\nMemAvailable: ${6 * GB} kB\nBuffers: ${GB / 2} kB\nCached: ${GB / 2} kB\nSwapTotal: ${4 * GB} kB\nSwapFree: ${3 * GB} kB\n`)
  assert.deepEqual(m, { mem: 0.25, memUsedGb: 2, memTotalGb: 8, cached: 1, swapUsed: 1, swapTotal: 4 })
})

const dev = (rows) => `Inter-|   Receive\n face |bytes\n${rows.map(([n, rx, tx]) => `  ${n}: ${rx} 0 0 0 0 0 0 0 ${tx} 0 0 0 0 0 0 0`).join("\n")}\n`

test("net: bytes per second since the last read, per interface, busiest first, lo left out", () => {
  const a = netRates(dev([["lo", 5, 5], ["eth0", 1000, 100], ["wlan0", 0, 500]]), new Map(), 0)
  assert.deepEqual([a.rx, a.tx], [0, 0])
  const b = netRates(dev([["lo", 9, 9], ["eth0", 3000, 100], ["wlan0", 0, 1500]]), a.next, 2)
  assert.deepEqual(b.ifaces, [{ name: "eth0", rx: 1000, tx: 0 }, { name: "wlan0", rx: 0, tx: 500 }])
  assert.deepEqual([b.rx, b.tx], [1000, 500])
})

test("net: a counter that went backwards is 0, and an interface that never carried a byte is not listed", () => {
  const a = netRates(dev([["eth0", 5000, 5000], ["dead0", 0, 0]]), new Map(), 0)
  const b = netRates(dev([["eth0", 10, 10], ["dead0", 0, 0]]), a.next, 1)
  assert.deepEqual(b.ifaces, [{ name: "eth0", rx: 0, tx: 0 }])
})

test("disk: sectors read plus written of the named device only", () => {
  const t = "   8  0 sda 1 2 100 4 1 2 50 8\n 259 0 nvme0n1 1 2 10 4 1 2 5 8\n 259 1 nvme0n1p2 1 2 999 4 1 2 999 8\n"
  assert.equal(diskSectors(t, "nvme0n1"), 15)
  assert.equal(diskSectors(t, "sda"), 150)
  assert.equal(diskSectors(t, "vda"), null)
})

test("the root device is the whole disk under /: a partition number is taken off", () => {
  const mi = (src) => `22 1 259:2 / / rw,relatime shared:1 - ext4 ${src} rw\n23 22 0:5 / /dev rw - devtmpfs dev rw\n`
  assert.equal(rootDeviceOf(mi("/dev/nvme0n1p2")), "nvme0n1")
  assert.equal(rootDeviceOf(mi("/dev/sda3")), "sda")
  assert.equal(rootDeviceOf(""), "")
})

test("tiers turn at their metric's breaks, memory later than cpu", () => {
  assert.deepEqual([0.1, 0.25, 0.74, 0.75].map((f) => tier(f)), ["idle", "busy", "busy", "hot"])
  assert.equal(tier(0.4, BREAKS.mem), "idle")
  assert.equal(tier(0.5, BREAKS.mem), "busy")
})

test("temperature maps 65..105 °C onto 0..1", () => {
  assert.deepEqual([50, 65, 85, 105, 120].map(tempFrac), [0, 0, 0.5, 1, 1])
})

test("rates in B, K and M", () => {
  assert.deepEqual([0, 1023, 1024, 2048, 1048576, 5242880].map(rate), ["0B", "1023B", "1K", "2K", "1.0M", "5.0M"])
})

test("mean and peak of a window, none for an empty one", () => {
  assert.deepEqual(stats([1, 2, 6]), { mean: 3, peak: 6 })
  assert.deepEqual(stats([]), { mean: 0, peak: 0 })
})
