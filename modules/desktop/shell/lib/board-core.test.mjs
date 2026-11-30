// node --test lib/board-core.test.mjs (mise shell:test): the pure half of lib/board.ts.
import { test } from "node:test"
import assert from "node:assert/strict"
import { parse, asking } from "./board-core.ts"
import { golden } from "./golden.mjs"

const card = (id, status, extra = {}) => ({ id, status, title: `ticket ${id}`, repo: "ficciones", claimed_by: null, ask: null, ...extra })
const board = (tickets, extra = {}) => ({ tickets, auto: { on: true, cap: 2, working: 1 }, hold: false, gating: false, socket: null, needsYou: [], orchestrator: { on: true, running: true }, ...extra })
const ask ={ id: 4, question: "which way out?", options: ["vendor", "remove"] }

test("a board parses, and anything else is dropped", () => {
  const b = board([card(1, "doing")])
  assert.deepEqual(parse(JSON.stringify({ ...b, backlog: [], needs_you: [] })), b)
  assert.equal(parse(JSON.stringify({ ...b, socket: "/tmp/tmux-1000/default" })).socket, "/tmp/tmux-1000/default")
  assert.equal(parse(JSON.stringify({ ...b, gating: true })).gating, true)
  assert.equal(parse("{half"), null)
  assert.equal(parse(JSON.stringify({ tickets: [] })), null)
})

const real = golden("babylon", "test/fixtures/shell.golden.json")

test("the shell.json babylon really writes parses", { skip: !real }, () => {
  const raw = JSON.parse(real)
  const b = parse(real)
  assert.equal(b.auto.on, raw.auto.on)
  assert.equal(b.auto.cap, raw.auto.cap)
  assert.deepEqual(b.auto.repo_caps, raw.auto.repo_caps)
  assert.equal(b.gating, raw.gating)
  assert.equal(b.hold, raw.hold)
  assert.deepEqual(b.orchestrator, { on: raw.orchestrator.on, running: raw.orchestrator.running })
  assert.deepEqual(b.needsYou.map((i) => [i.id, i.kind, i.ticket, i.repo, i.text]), raw.needs_you.map((i) => [i.id, i.kind, i.ticket, i.repo, i.text]))
})

test("a board of a newer shape than this reader knows is left unread", { skip: !real }, () => {
  assert.equal(parse(JSON.stringify({ ...JSON.parse(real), v: 2 })), null)
})

test("the asking cards are those with a question open, whatever their column", () => {
  const b = board([card(1, "doing"), card(2, "done", { ask }), card(3, "todo", { ask })])
  assert.deepEqual(asking(b).map((t) => t.id), [2, 3])
  assert.deepEqual(asking(null), [])
})

test("an item with no action list still counts, with no actions", () => {
  const raw = [{ id: "a", kind: "ask", text: "x" }, { id: "b", kind: "ask", text: "y", actions: [{ key: "k", label: "L", argv: ["go"] }] }]
  const b = parse(JSON.stringify({ tickets: [], auto: { on: true }, needs_you: raw }))
  assert.deepEqual(b.needsYou.map((i) => i.actions.length), [0, 1])
})
