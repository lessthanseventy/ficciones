// node --test lib/opaque-core.test.mjs (mise shell:test): which windows are taken to be playing video.
import { test } from "node:test"
import assert from "node:assert/strict"
import { playing } from "./opaque-core.ts"

const win = (address, o = {}) => ({ address, pid: Number(address.slice(1)), class: "app", title: "", mapped: true, fullscreen: 0, ...o })
const got = (clients, pids = []) => [...playing(clients, new Set(pids))].sort()

test("a window that inhibits idle, or is fullscreen, is playing; one only maximised is not", () => {
  assert.deepEqual(got([win("a1", { inhibitingIdle: true }), win("a2", { fullscreen: 2 }), win("a3", { fullscreen: 1 }), win("a4")]), ["a1", "a2"])
})

test("a known player is playing, by class, whatever the case", () => {
  assert.deepEqual(got([win("a1", { class: "mpv" }), win("a2", { class: "VLC" }), win("a3", { class: "firefox" })]), ["a1", "a2"])
})

test("a window that is the only one of its process and makes sound is playing", () => {
  assert.deepEqual(got([win("a1"), win("a2")], [1]), ["a1"])
  assert.deepEqual(got([win("a1"), win("a2")], [9]), [])
})

test("of several windows of one process that makes sound, only a video-ish title is playing", () => {
  const same = { pid: 7 }
  const clients = [win("a1", { ...same, title: "Inbox" }), win("a2", { ...same, title: "Some Show S02E05 - Netflix" }), win("a3", { ...same, title: "docs" })]
  assert.deepEqual(got(clients, [7]), ["a2"])
})

test("a window that is not mapped is never playing, nor does it count toward its process's windows", () => {
  assert.deepEqual(got([win("a1", { inhibitingIdle: true, mapped: false })]), [])
  assert.deepEqual(got([win("a1", { pid: 5 }), win("a2", { pid: 5, mapped: false })], [5]), ["a1"])
})
