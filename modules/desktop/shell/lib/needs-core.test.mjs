// node --test lib/needs-core.test.mjs (mise shell:test): which notices a needs_you list raises and closes.
import { test } from "node:test"
import assert from "node:assert/strict"
import { plan, noticed, noticeArgv, chosen, parseRaised, tryUrl } from "./needs-core.ts"
import { items } from "./board-core.ts"
import { itemArgs } from "./sessions-core.ts"

const proposal = { id: "proposal:3", tier: null, kind: "proposal", ticket: 9, repo: "x", link: null, text: "P3 start #9", actions: [{ key: "⏎", label: "go", argv: ["babylon", "go", "3"] }, { key: "x", label: "no", argv: ["babylon", "no", "3"] }] }
const words = { id: "ask:5", tier: null, kind: "ask", ticket: 7, repo: "x", text: "#7 asks: q", actions: [{ key: "1", label: "a", argv: ["babylon", "answer", "5", "1"] }, { key: "c", label: "in words", argv: null }] }

test("items keeps what is well formed and drops the rest", () => {
  assert.deepEqual(items([proposal, { id: 4 }, null, { ...words, ticket: "7", actions: [{ label: "x", argv: ["a", 1] }, {}] }]).map((i) => i.id), ["proposal:3", "ask:5"])
  assert.equal(items([{ ...words, ticket: undefined }])[0].ticket, null)
  assert.equal(items([{ ...words, link: "http://quiet.localhost/try" }])[0].link, "http://quiet.localhost/try")
  assert.equal(items([{ ...words, link: 3 }])[0].link, null)
  assert.deepEqual(items(undefined), [])
})

test("a new id is raised once, a gone id is closed", () => {
  const first = plan(new Set(), [proposal, words], false)
  assert.deepEqual(first.raise.map((i) => i.id), ["proposal:3", "ask:5"])
  assert.deepEqual(plan(new Set(["proposal:3", "ask:5"]), [proposal, words], false), { raise: [], seen: [], close: [] })
  assert.deepEqual(plan(new Set(["proposal:3", "ask:5"]), [words], false).close, ["proposal:3"])
})

test("parseRaised keeps string ids and survives a corrupt file", () => {
  assert.deepEqual(parseRaised('["proposal:3","ask:5"]'), ["proposal:3", "ask:5"])
  assert.deepEqual(parseRaised('["a",3,null,{"x":1},"b"]'), ["a", "b"])
  for (const bad of ["", "{", "null", '{"a":1}', '"ask:5"', "7"]) assert.deepEqual(parseRaised(bad), [])
})

test("ids loaded after a restart are not raised again", () => {
  const loaded = new Set(parseRaised('["proposal:3","ask:5"]'))
  assert.deepEqual(plan(loaded, [proposal, words], false), { raise: [], seen: [], close: [] })
  assert.deepEqual(plan(loaded, [words], false).close, ["proposal:3"])
})

test("with arena in front nothing is raised, and what arrived is marked seen", () => {
  const p = plan(new Set(), [proposal], true)
  assert.deepEqual(p.raise, [])
  assert.deepEqual(p.seen, ["proposal:3"])
})

test("the notice carries the item's runnable actions; words and picks stay in arena", () => {
  const argv = noticeArgv(words, 2)
  assert.deepEqual(argv.slice(-2), ["▲ 2 need you", "#7 asks: q"])
  assert.deepEqual(argv.filter((_, k) => argv[k - 1] === "-A"), ["default=open", "a0=a"])
  assert.deepEqual(chosen(words, "a0\n"), ["babylon", "answer", "5", "1"])
  assert.equal(chosen(words, "default"), null)
  assert.equal(chosen(words, "a1"), null)
})

test("only a tier-now item is raised; a later one is not, and one with no tier is", () => {
  const later = { ...proposal, id: "try:1", kind: "try", tier: "later" }
  const now = { ...words, tier: "now" }
  assert.deepEqual(plan(new Set(), [later, { ...later, id: "sendback:2", kind: "sendback", tier: "system" }], false), { raise: [], seen: [], close: [] })
  assert.deepEqual(plan(new Set(), [later, now, proposal], false).raise.map((i) => i.id), ["ask:5", "proposal:3"])
  assert.deepEqual(plan(new Set(["try:1"]), [later], false).close, ["try:1"])
})

test("the N in the title counts the noticed items, not later or system ones", () => {
  const later = { ...proposal, id: "try:1", kind: "try", tier: "later" }
  const system = { ...later, id: "sendback:2", kind: "sendback", tier: "system" }
  assert.equal(noticed([later, system, { ...words, tier: "now" }, proposal]).length, 2)
})

test("a now notice is critical; one with no tier keeps the default urgency", () => {
  const argv = noticeArgv({ ...words, tier: "now" }, 1)
  assert.deepEqual(argv.slice(argv.indexOf("-u"), argv.indexOf("-u") + 2), ["-u", "critical"])
  assert.equal(noticeArgv(words, 1).includes("-u"), false)
})

test("open goes to the item's ticket, or to the inbox when it has none", () => {
  assert.deepEqual(itemArgs(proposal.ticket, null), ["board", "9"])
  assert.deepEqual(itemArgs(null, "/tmp/tmux-1000/default"), ["-L", "default", "inbox"])
})

test("a status-only item is never raised, whatever its tier", () => {
  const status = { ...words, id: "pause:1", status: true }
  assert.deepEqual(plan(new Set(), [status, { ...status, id: "x", tier: "now" }], false), { raise: [], seen: [], close: [] })
  assert.equal(items([{ id: "a", text: "t", status: true }])[0].status, true)
  assert.equal(items([{ id: "a", text: "t" }])[0].status, false)
})

test("an action babylon marks as needing words raises no notice button, though its argv runs", () => {
  const held = { ...words, actions: [{ key: "b", label: "send back", argv: ["babylon", "back", "7"], needs: "words" }, { key: "1", label: "a", argv: ["babylon", "answer", "5", "1"], needs: null }] }
  const argv = noticeArgv(held, 1)
  assert.deepEqual(argv.filter((_, k) => argv[k - 1] === "-A"), ["default=open", "a0=a"])
  assert.deepEqual(chosen(held, "a0"), ["babylon", "answer", "5", "1"])
  assert.equal(chosen(held, "a1"), null)
})

test("a try item's notice opens babylon's link, else its checks page; no other kind has one", () => {
  const a = { ...proposal, kind: "try", ticket: 12 }
  assert.equal(tryUrl(a), "http://localhost:4050/try/12")
  assert.equal(tryUrl({ ...a, link: "http://quiet.localhost/try" }), "http://quiet.localhost/try")
  assert.equal(tryUrl({ ...a, ticket: null }), null)
  assert.equal(tryUrl(proposal), null)
})
