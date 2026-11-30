// node --test lib/nextup-core.test.mjs (mise shell:test): the bar's next-event cell.
import { test } from "node:test"
import assert from "node:assert/strict"
import { nextEvent, untilText } from "./nextup-core.ts"

const now = Date.parse("2026-11-29T10:00:00Z")
const iso = (min) => new Date(now + min * 60_000).toISOString()

test("the soonest upcoming event wins, from a JSON list", () => {
  const out = JSON.stringify([{ start: iso(90), title: "later" }, { start: iso(30), title: "sooner" }])
  assert.deepEqual(nextEvent(out, now), { title: "sooner", at: now + 30 * 60_000 })
})

test("khal's one-object-per-line output, and a list of lists, read the same", () => {
  const lines = `${JSON.stringify({ start: iso(20), title: "a" })}\n${JSON.stringify({ start: iso(10), title: "b" })}`
  assert.equal(nextEvent(lines, now)?.title, "b")
  assert.equal(nextEvent(JSON.stringify([[{ start: iso(5), title: "nested" }]]), now)?.title, "nested")
})

test("an event that began over five minutes ago is past, one inside five is still the next", () => {
  assert.equal(nextEvent(JSON.stringify([{ start: iso(-6), title: "old" }]), now), null)
  assert.equal(nextEvent(JSON.stringify([{ start: iso(-4), title: "just started" }]), now)?.title, "just started")
})

test("an all-day event starts at local midnight", () => {
  const at = new Date(2026, 10, 30, 0, 0).getTime()
  assert.equal(nextEvent(JSON.stringify([{ start: "2026-11-30", title: "holiday" }]), now)?.at, at)
})

test("a row with no title or no readable start is skipped, and no output is no event", () => {
  assert.equal(nextEvent(JSON.stringify([{ start: iso(5) }, { start: "nope", title: "x" }]), now), null)
  assert.equal(nextEvent("", now), null)
})

test("the time to an event in words", () => {
  const t = (min) => untilText(now + min * 60_000, now)
  assert.equal(t(12), "in 12m")
  assert.equal(t(125), "in 2h05")
  assert.equal(t(0), "now")
  assert.equal(t(-4), "now")
  assert.equal(t(-7), "7m ago")
})
