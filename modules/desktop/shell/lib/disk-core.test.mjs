// node --test lib/disk-core.test.mjs (mise shell:test): which mounts the disk card shows.
import { test } from "node:test"
import assert from "node:assert/strict"
import { parseDf } from "./disk-core.ts"

const head = "Mounted on Type 1B-blocks Used"

test("a mount's fraction is used over size", () => {
  assert.deepEqual(parseDf(`${head}\n/ btrfs 1000 250`), [{ target: "/", fstype: "btrfs", size: 1000, used: 250, frac: 0.25 }])
})

test("btrfs subvolumes of one device show once, as the first df lists them, and the rows go shortest path first", () => {
  const t = parseDf(`${head}\n/ btrfs 1000 250\n/home btrfs 1000 250\n/boot vfat 500 100`).map((m) => m.target)
  assert.deepEqual(t, ["/", "/boot"])
  assert.deepEqual(parseDf(`${head}\n/home btrfs 1000 250\n/ btrfs 1000 250`).map((m) => m.target), ["/home"])
})

test("empty devices, the nix store and /run are left out", () => {
  const t = parseDf(`${head}\n/ ext4 1000 1\n/zero ext4 0 0\n/nix/store ext4 900 9\n/run/user/1000 ext4 800 8`).map((m) => m.target)
  assert.deepEqual(t, ["/"])
})

test("at most eight mounts", () => {
  const rows = Array.from({ length: 12 }, (_, i) => `/m${i} ext4 ${1000 + i} 1`).join("\n")
  assert.equal(parseDf(`${head}\n${rows}`).length, 8)
})

test("output with only a header is no mounts", () => {
  assert.deepEqual(parseDf(head), [])
})
