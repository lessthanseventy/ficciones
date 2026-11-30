// node --test lib/notices-core.test.mjs (mise shell:test): how repeated notices fold into one card.
import { test } from "node:test"
import assert from "node:assert/strict"
import { groupNotices, stripMarkup } from "./notices-core.ts"

const n = (id, appName, summary, body = "") => ({ id, appName, summary, body })

test("markup and edge space in a body do not tell notices apart", () => {
  assert.equal(stripMarkup(" <b>hi</b> there "), "hi there")
  assert.equal(stripMarkup(null), "")
  const [g, ...rest] = groupNotices([n(2, "mail", "new", "<b>a</b>"), n(1, "mail", "new", "a")])
  assert.equal(rest.length, 0)
  assert.equal(g.count, 2)
})

test("a group counts its members, lists their ids newest first, and heads with the newest", () => {
  const ns = [n(3, "x", "s", "b"), n(2, "x", "s", "b"), n(1, "x", "s", "b")]
  const [g] = groupNotices(ns)
  assert.equal(g.head, ns[0])
  assert.equal(g.count, 3)
  assert.deepEqual(g.ids, [3, 2, 1])
})

test("app, summary or body each split a group", () => {
  const gs = groupNotices([n(4, "a", "s", "b"), n(3, "z", "s", "b"), n(2, "a", "t", "b"), n(1, "a", "s", "c")])
  assert.equal(gs.length, 4)
})

test("a group sits where its newest member sat", () => {
  const gs = groupNotices([n(5, "a", "one"), n(4, "b", "two"), n(3, "a", "one"), n(2, "c", "three")])
  assert.deepEqual(gs.map((g) => g.head.id), [5, 4, 2])
  assert.deepEqual(gs[0].ids, [5, 3])
})

test("no notices, no groups", () => {
  assert.deepEqual(groupNotices([]), [])
})
