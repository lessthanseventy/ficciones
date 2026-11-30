// node --test lib/timer-core.test.mjs (mise shell:test): what a timer line means.
import { test } from "node:test"
import assert from "node:assert/strict"
import { parseDuration, parseClock, loadTimer } from "./timer-core.ts"

test("durations in hours, minutes and seconds", () => {
  assert.equal(parseDuration("25m"), 1500)
  assert.equal(parseDuration(" 25 MIN "), 1500)
  assert.equal(parseDuration("1h10"), 4200)
  assert.equal(parseDuration("1h 10m"), 4200)
  assert.equal(parseDuration("2h"), 7200)
  assert.equal(parseDuration("90s"), 90)
  assert.equal(parseDuration("90 sec"), 90)
})

test("what is no duration is null: a bare number, a clock time, words", () => {
  for (const s of ["25", "1:30", "9pm", "soon", ""]) assert.equal(parseDuration(s), null, s)
})

// local 10:00 on a fixed day: the clock times below are read in the same zone
const now = new Date(2026, 10, 29, 10, 0, 0).getTime()
const at = (day, h, m) => new Date(2026, 10, day, h, m, 0, 0).getTime()

test("a clock time later today is today, one already past is tomorrow", () => {
  assert.equal(parseClock("14:30", now), at(29, 14, 30))
  assert.equal(parseClock("9:00", now), at(30, 9, 0))
  assert.equal(parseClock("10:00", now), at(30, 10, 0))
})

test("am and pm: 12am is midnight, 12pm is noon, 9pm without minutes is a clock", () => {
  assert.equal(parseClock("9pm", now), at(29, 21, 0))
  assert.equal(parseClock("2:30pm", now), at(29, 14, 30))
  assert.equal(parseClock("12pm", now), at(29, 12, 0))
  assert.equal(parseClock("12am", now), at(30, 0, 0))
})

test("what is no clock time is null: a bare hour, an hour past 23, minutes past 59", () => {
  for (const s of ["9", "24:00", "10:60", "25m", "x"]) assert.equal(parseClock(s, now), null, s)
})

test("a saved timer is read back, and what is not a timer is null", () => {
  const cd = { kind: "countdown", label: "25m", endsAt: 5 }
  assert.deepEqual(loadTimer(JSON.stringify(cd)), cd)
  const pomo = { kind: "pomodoro", label: "pomodoro 25/5", phase: "work", round: 1, work: 25, rest: 5, endsAt: 5 }
  assert.deepEqual(loadTimer(JSON.stringify(pomo)), pomo)
  for (const text of ["", "{", "null", "[]", "3", '{"kind":"nap","label":"x","endsAt":1}', '{"kind":"alarm","label":"x"}',
    '{"kind":"pomodoro","label":"x","endsAt":1}']) assert.equal(loadTimer(text), null, text)
})
