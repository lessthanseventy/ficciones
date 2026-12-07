// node --test lib/needs-core.test.mjs (mise shell:test): which needs_you items ask something of the human.
import { test } from "node:test"
import assert from "node:assert/strict"
import { noticed } from "./needs-core.ts"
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

test("the count of what asks counts tier-now and untiered items, not later, system or status-only ones", () => {
  const later = { ...proposal, id: "try:1", kind: "try", tier: "later" }
  const system = { ...later, id: "sendback:2", kind: "sendback", tier: "system" }
  const status = { ...words, id: "pause:1", status: true }
  assert.equal(noticed([later, system, status, { ...status, id: "x", tier: "now" }, { ...words, tier: "now" }, proposal]).length, 2)
})

test("a row's arena button goes to the item's ticket, or to the inbox when it has none", () => {
  assert.deepEqual(itemArgs(proposal.ticket, null), ["board", "9"])
  assert.deepEqual(itemArgs(null, "/tmp/tmux-1000/default"), ["-L", "default", "inbox"])
})

test("a status-only item parses as status", () => {
  assert.equal(items([{ id: "a", text: "t", status: true }])[0].status, true)
  assert.equal(items([{ id: "a", text: "t" }])[0].status, false)
})
