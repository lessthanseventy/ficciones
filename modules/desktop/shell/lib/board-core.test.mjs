// node --test lib/board-core.test.mjs (mise shell:test): the pure half of lib/board.ts.
import { test } from "node:test"
import assert from "node:assert/strict"
import { parse, asking } from "./board-core.ts"
import { golden } from "./golden.mjs"

const card = (id, status, extra = {}) => ({ id, status, title: `ticket ${id}`, repo: "ficciones", claimed_by: null, ask: null, ...extra })
const board = (tickets, extra = {}) => ({ tickets, find: [], auto: { on: true, cap: 2, working: 1 }, hold: false, gating: false, socket: null, needsYou: [], orchestrator: { on: true, running: true }, suggestions: [], plan: null, context: {}, sessions: [], ...extra })
const ask ={ id: 4, question: "which way out?", options: ["vendor", "remove"] }

test("a board parses, and anything else is dropped", () => {
  const b = board([card(1, "doing")])
  assert.deepEqual(parse(JSON.stringify({ ...b, backlog: [], needs_you: [] })), b)
  assert.equal(parse(JSON.stringify({ ...b, socket: "/tmp/tmux-1000/default" })).socket, "/tmp/tmux-1000/default")
  assert.equal(parse(JSON.stringify({ ...b, gating: true })).gating, true)
  assert.equal(parse("{half"), null)
  assert.equal(parse(JSON.stringify({ tickets: [] })), null)
})

test("find keeps the slim rows a ticket search needs, and is empty when babylon does not write it", () => {
  const raw = { tickets: [], auto: { on: true }, find: [{ id: 7, title: "x", status: "todo", repo: "ficciones", body: "big" }, { title: "no id" }] }
  assert.deepEqual(parse(JSON.stringify(raw)).find, [{ id: 7, title: "x", status: "todo", repo: "ficciones" }])
  assert.deepEqual(parse(JSON.stringify({ ...raw, find: undefined })).find, [])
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

test("the golden file still holds every field the shell reads, of the type it reads", { skip: !real }, () => {
  const raw = JSON.parse(real)
  const type = (v) => (Array.isArray(v) ? "array" : v === null ? "null" : typeof v)
  const shape = {
    tickets: "array", gating: "boolean", hold: "boolean", socket: "string", needs_you: "array",
    "auto.on": "boolean", "auto.cap": "number", "auto.working": "number", "auto.repo_caps": "object",
    "orchestrator.on": "boolean", "orchestrator.running": "boolean",
  }
  for (const [path, want] of Object.entries(shape)) {
    const v = path.split(".").reduce((o, k) => o?.[k], raw)
    assert.equal(type(v), want, `${path} in babylon's golden shell.json`)
  }
  assert.ok(raw.needs_you.length > 0 && raw.needs_you.every((i) => typeof i.id === "string" && typeof i.kind === "string" && typeof i.text === "string" && typeof i.repo === "string" && typeof i.tier === "string"))
  const actions = raw.needs_you.flatMap((i) => i.actions)
  assert.ok(actions.length > 0 && actions.every((a) => typeof a.key === "string" && typeof a.label === "string" && (a.argv === null || Array.isArray(a.argv))))
})

test("a board of a newer shape than this reader knows is left unread", { skip: !real }, () => {
  assert.equal(parse(JSON.stringify({ ...JSON.parse(real), v: 5 })), null)
})

test("a board of version 1, 2, 3 or 4 is read, the shell reading neither one's load nor memory", () => {
  const b = board([card(1, "doing")])
  for (const v of [1, 2, 3, 4]) assert.deepEqual(parse(JSON.stringify({ ...b, v })), b, `v${v}`)
})

test("the asking cards are those with a question open, whatever their column", () => {
  const b = board([card(1, "doing"), card(2, "done", { ask }), card(3, "todo", { ask })])
  assert.deepEqual(asking(b).map((t) => t.id), [2, 3])
  assert.deepEqual(asking(null), [])
})

test("an action keeps what babylon says it needs first, and none is null", () => {
  const raw = [{ id: "a", kind: "held", text: "x", actions: [{ key: "x", label: "send back", argv: ["babylon", "back", "7"], needs: "words" }, { key: "⏎", label: "land", argv: ["go"] }] }]
  const b = parse(JSON.stringify({ tickets: [], auto: { on: true, cap: 1, working: 0 }, needs_you: raw }))
  assert.deepEqual(b.needsYou[0].actions.map((a) => a.needs), ["words", null])
})

test("an item with no action list still counts, with no actions", () => {
  const raw = [{ id: "a", kind: "ask", text: "x" }, { id: "b", kind: "ask", text: "y", actions: [{ key: "k", label: "L", argv: ["go"] }] }]
  const b = parse(JSON.stringify({ tickets: [], auto: { on: true }, needs_you: raw }))
  assert.deepEqual(b.needsYou.map((i) => i.actions.length), [0, 1])
})

const parsed = (extra) => parse(JSON.stringify({ tickets: [], auto: { on: true, cap: 2, working: 1 }, ...extra }))

test("the rest of the board is read when it is there", () => {
  const b = parsed({
    suggestions: [{ id: "suggestion:1", kind: "item", text: "land #5", ticket: 5, actions: [{ key: "a", label: "Go", argv: ["go"] }] }],
    plan: { driving: 7, goals: [{ epic: 7, title: "goal", short: "g", stack: null, landed: 1, total: 3, steps: [] }] },
    auto: { on: true, cap: 2, working: 1, idle: { slots: 1, why: "capped" } },
    context: { orchestrator: { window: 1000, stop: 600, checkpoints: [100, 200] }, builder: { window: 500, stop: 300, checkpoints: [] } },
    sessions: [{ pane: "%3", started_at: "2026-12-02T10:00:00Z", installed_since: [] }],
  })
  assert.deepEqual(b.suggestions.map((s) => [s.id, s.ticket, s.actions.length]), [["suggestion:1", 5, 1]])
  assert.deepEqual(b.plan, { driving: 7, goals: [{ epic: 7, title: "goal", landed: 1, total: 3 }] })
  assert.deepEqual(b.auto.idle, { slots: 1, why: "capped" })
  assert.deepEqual(b.context.orchestrator, { window: 1000, stop: 600, checkpoints: [100, 200] })
  assert.deepEqual(b.sessions, [{ pane: "%3", started_at: "2026-12-02T10:00:00Z" }])
})

test("a field of the wrong shape is absent, never a null board", () => {
  const b = parsed({ suggestions: "x", plan: { driving: "7", goals: [{ epic: 1 }, null, { epic: 2, title: "t", landed: 0, total: 1 }] }, auto: { on: true, idle: { slots: "1" } }, context: { orchestrator: { window: "big" }, builder: 3 }, sessions: [{ pane: 1 }, {}] })
  assert.deepEqual(b.suggestions, [])
  assert.deepEqual(b.plan, { driving: null, goals: [{ epic: 2, title: "t", landed: 0, total: 1 }] })
  assert.equal("idle" in b.auto, false)
  assert.deepEqual(b.context, {})
  assert.deepEqual(b.sessions, [])
  const bare = parsed({ plan: 5, context: [], sessions: {} })
  assert.equal(bare.plan, null)
  assert.deepEqual(bare.context, {})
})

test("the golden board, which has none of them yet, reads them as absent", { skip: !real }, () => {
  const b = parse(real)
  assert.deepEqual([b.suggestions, b.plan, b.context, b.sessions, "idle" in b.auto], [[], null, {}, [], false])
})
