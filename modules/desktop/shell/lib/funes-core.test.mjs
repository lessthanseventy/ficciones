// node --test lib/funes-core.test.mjs (mise shell:test): what a memory file may hold.
import { test } from "node:test"
import assert from "node:assert/strict"
import { load, score, remembered, topMemories, FORGET_MS } from "./funes-core.ts"

const m = { key: "ghostty", mode: "apps", title: "Ghostty", count: 3, last: 1 }

test("text that is no JSON object holds no memories", () => {
  for (const text of ["null", "[]", "3", '"x"', "", "{"]) assert.deepEqual(load(text), {})
})

const DAY = 86_400_000

test("a memory's score halves every four days, and one never made scores 0", () => {
  const mem = { "apps:ghostty": { ...m, count: 8, last: 0 } }
  assert.equal(score(mem, "apps", "ghostty", 0), 8)
  assert.equal(score(mem, "apps", "ghostty", 4 * DAY), 4)
  assert.equal(score(mem, "apps", "ghostty", 8 * DAY), 2)
  assert.equal(score(mem, "apps", "nope", 0), 0)
})

test("remembering counts one more use at the time, under mode and key", () => {
  const a = remembered({}, { key: "ls", mode: "shell", title: "ls" }, 100)
  assert.deepEqual(a["shell:ls"], { key: "ls", mode: "shell", title: "ls", count: 1, last: 100 })
  assert.deepEqual([a, remembered(a, { key: "ls", mode: "shell", title: "ls" }, 200)][1]["shell:ls"].count, 2)
  assert.equal(a["shell:ls"].count, 1, "the memory it was given is not changed")
})

test("what was last used over ninety days ago is forgotten when anything is remembered", () => {
  const now = 1000 * DAY
  const old = { ...m, key: "old", last: now - FORGET_MS - 1 }
  const edge = { ...m, key: "edge", last: now - FORGET_MS }
  const next = remembered({ "apps:old": old, "apps:edge": edge }, { key: "new", mode: "apps", title: "New" }, now)
  assert.deepEqual(Object.keys(next).sort(), ["apps:edge", "apps:new"])
})

test("the most-reached-for come first by score, in the modes asked for", () => {
  const mem = {
    "apps:a": { ...m, key: "a", count: 2, last: 0 },
    "apps:b": { ...m, key: "b", count: 3, last: 8 * DAY },
    "files:c": { ...m, key: "c", mode: "files", count: 9, last: 0 },
  }
  assert.deepEqual(topMemories(mem, 5, 8 * DAY).map((x) => x.key), ["b", "c", "a"])
  assert.deepEqual(topMemories(mem, 1, 8 * DAY).map((x) => x.key), ["b"])
  assert.deepEqual(topMemories(mem, 5, 8 * DAY, ["apps"]).map((x) => x.key), ["b", "a"])
})

test("an entry that is not a memory is dropped, the rest kept", () => {
  assert.deepEqual(load(JSON.stringify({ "apps:ghostty": m, a: null, b: { ...m, last: "1" }, c: 4 })), { "apps:ghostty": m })
})
