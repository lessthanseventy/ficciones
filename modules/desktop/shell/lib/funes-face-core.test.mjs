// node --test lib/funes-face-core.test.mjs (mise shell:test): which face Funes wears, and that every face fits.
import { test } from "node:test"
import assert from "node:assert/strict"
import { faceState, frame, moves, markup, FRAMES, FACE_STATES } from "./funes-face-core.ts"

const none = { away: false, waits: 0, thinking: false }

test("away, then waits, then thinking, then idle", () => {
  assert.equal(faceState({ away: true, waits: 2, thinking: true }), "away")
  assert.equal(faceState({ ...none, waits: 1, thinking: true }), "waits")
  assert.equal(faceState({ ...none, thinking: true }), "thinking")
  assert.equal(faceState(none), "idle")
})

test("a forced state wins when it names one, and is ignored when it does not", () => {
  assert.equal(faceState({ away: true, waits: 3, thinking: true, forced: "idle" }), "idle")
  assert.equal(faceState({ ...none, forced: "thinking" }), "thinking")
  assert.equal(faceState({ ...none, waits: 1, forced: "sleepy" }), "waits")
  assert.equal(faceState({ ...none, forced: "" }), "idle")
})

test("every face is 12 to 16 rows, all of one height and one width", () => {
  const width = [...FRAMES.idle[0][0]].length
  // the pane makes one label per row of FRAMES.idle[0]; a face with more rows would draw past them
  const height = FRAMES.idle[0].length
  for (const s of FACE_STATES) for (const f of FRAMES[s]) {
    assert.ok(f.length >= 12 && f.length <= 16, `${s}: ${f.length} rows`)
    assert.equal(f.length, height, `${s}: ${f.length} rows, not ${height}`)
    for (const row of f) assert.equal([...row].length, width, `${s}: "${row}"`)
  }
})

test("idle blinks once in a while, thinking moves every tick, waits and away stay still", () => {
  const idle = Array.from({ length: 36 }, (_, t) => frame("idle", t))
  assert.equal(idle.filter((f) => f === FRAMES.idle[1]).length, 2)
  assert.notDeepEqual(frame("thinking", 0), frame("thinking", 1))
  assert.equal(frame("waits", 0), frame("waits", 7))
  assert.equal(frame("away", 0), frame("away", 7))
  assert.deepEqual(FACE_STATES.filter(moves), ["thinking", "idle"])
})

test("hair, the face and the marks are each drawn in their role's colour, blanks plain", () => {
  const ROLE = { structure: "#hair", body: "#face", attention: "#ask", meta: "#zzz" }
  assert.equal(markup(" █◉ !", ROLE), ` <span foreground="#hair">█</span><span foreground="#face">◉</span> <span foreground="#ask">!</span>`)
  assert.equal(markup("z", ROLE), `<span foreground="#zzz">z</span>`)
  assert.equal(markup("<&>", ROLE), `<span foreground="#face">&lt;&amp;&gt;</span>`)
})
