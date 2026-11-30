// node --test lib/log-core.test.mjs (mise shell:test): how a line joins the command log.
import { test } from "node:test"
import assert from "node:assert/strict"
import { insertEntry, parseJournalLine, parsePacman, unitName, CAP } from "./log-core.ts"

const add = (l, id, t, text, src = "shell") => insertEntry(l, id, t, src, text, "normal")

test("a line is trimmed to one line of single spaces", () => {
  assert.equal(add([], 1, 5, "  a \n  b ")[0].text, "a b")
})

test("a line from the past goes in its place in time", () => {
  const l = add(add(add([], 1, 10, "b"), 2, 30, "d"), 3, 20, "c")
  assert.deepEqual(l.map((e) => e.text), ["b", "c", "d"])
})

test("the same line again right after is one entry, counted, at the later time", () => {
  const l = add(add([], 1, 10, "unit: x"), 2, 12, "unit: x")
  assert.equal(l.length, 1)
  assert.deepEqual([l[0].id, l[0].t, l[0].count], [1, 12, 2])
})

test("the same text from another source, or after another line, is its own entry", () => {
  assert.equal(add(add([], 1, 10, "x"), 2, 11, "x", "sys").length, 2)
  assert.equal(add(add(add([], 1, 10, "x"), 2, 11, "y"), 3, 12, "x").length, 3)
})

test("the log keeps its newest CAP lines", () => {
  let l = []
  for (let i = 0; i < CAP + 5; i++) l = add(l, i, i, `line ${i}`)
  assert.equal(l.length, CAP)
  assert.equal(l[0].text, "line 5")
})

test("a journal line: the unit and message, microseconds as ms, priority 3 and below critical", () => {
  const j = (o) => JSON.stringify(o)
  assert.deepEqual(parseJournalLine(j({ MESSAGE: "boom", SYSLOG_IDENTIFIER: "foo.service", __REALTIME_TIMESTAMP: "5000000", PRIORITY: "3" })),
    { t: 5000, text: "foo: boom", level: "crit" })
  assert.equal(parseJournalLine(j({ MESSAGE: "w", _SYSTEMD_UNIT: "/usr/lib/bar", PRIORITY: "4" }))?.text, "bar: w")
  assert.equal(parseJournalLine(j({ MESSAGE: [1, 2] }))?.text, "?: (binary)")
})

test("a line that is no JSON is no journal line", () => {
  assert.equal(parseJournalLine("-- no entries --"), null)
})

test("a unit's name is its last path segment without .service", () => {
  assert.equal(unitName("sshd.service"), "sshd")
  assert.equal(unitName("/usr/lib/xdg-desktop-portal-gtk"), "xdg-desktop-portal-gtk")
  assert.equal(unitName("/"), "/")
})

test("pacman: only package changes, the last n, with the offset read as a zone", () => {
  const out = [
    "[2026-11-01T10:00:00-0500] [ALPM] upgraded a (1 -> 2)",
    "[2026-11-01T10:01:00-0500] [PACMAN] Running 'pacman -Syu'",
    "[2026-11-01T10:02:00-0500] [ALPM] installed b (1)",
    "[2026-11-01T10:03:00-0500] [ALPM] removed c (1)",
  ].join("\n")
  const got = parsePacman(out, 2, 0)
  assert.deepEqual(got.map((g) => g.text), ["pacman: installed b (1)", "pacman: removed c (1)"])
  assert.equal(got[0].t, Date.parse("2026-11-01T15:02:00Z"))
})

test("a pacman line whose time does not parse takes `now`", () => {
  assert.equal(parsePacman("[nope] [ALPM] upgraded a (1 -> 2)", 5, 777)[0].t, 777)
})
