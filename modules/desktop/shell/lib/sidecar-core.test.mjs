// node --test lib/sidecar-core.test.mjs (mise shell:test): the sidecar column's arithmetic.
import { test } from "node:test"
import assert from "node:assert/strict"
import { surfW, colOf, clampCol, parseWidths, dumpWidths, resizeDelta, GAP, border } from "./sidecar-core.ts"

test("the surface is the column less the gap and a border each side, and back", () => {
  assert.equal(surfW(700), 700 - GAP - 2 * border)
  for (const col of [300, 700, 1234]) assert.equal(colOf(surfW(col)), col)
})

test("a column is held between 18% and 65% of the monitor", () => {
  assert.equal(clampCol(1000, 10), 180)
  assert.equal(clampCol(1000, 5000), 650)
  assert.equal(clampCol(1000, surfW(400)), 400)
})

test("saved widths: a line per monitor, the unreadable skipped", () => {
  assert.deepEqual([...parseWidths("DP-1 0.340\neDP-1 0.5\n\nbad\nHDMI-A-1 0\nX -1\nY nope")], [["DP-1", 0.34], ["eDP-1", 0.5]])
  assert.equal(parseWidths("").size, 0)
})

test("widths survive a save and a read, to three places", () => {
  const w = new Map([["DP-1", 0.34567], ["eDP-1", 0.5]])
  assert.equal(dumpWidths(w), "DP-1 0.346\neDP-1 0.500")
  assert.deepEqual([...parseWidths(dumpWidths(w))], [["DP-1", 0.346], ["eDP-1", 0.5]])
})

test("resize keys: words or a number, and anything else is no change", () => {
  assert.deepEqual(["narrower", "wider", "0.1", "-0.2", "x", ""].map(resizeDelta), [-0.05, 0.05, 0.1, -0.2, 0, 0])
})
