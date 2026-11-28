// node --test lib/poll-core.test.mjs (mise shell:test): a poll whose read fails keeps its value.
import { test, mock } from "node:test"
import assert from "node:assert/strict"
import { kept } from "./poll-core.ts"

test("a read that works passes through, sync or async", async () => {
  assert.equal(kept((p) => p + 1)(1), 2)
  assert.equal(await kept(async (p) => p + 1)(1), 2)
})

test("equal plain data keeps the previous reference, so readers are not notified", async () => {
  const prev = { a: [1, 2] }
  assert.equal(kept(() => ({ a: [1, 2] }))(prev), prev)
  assert.equal(await kept(async () => ({ a: [1, 2] }))(prev), prev)
  const next = { a: [1, 3] }
  assert.equal(kept(() => next)(prev), next)
})

test("a Set is never taken for equal", () => {
  const prev = new Set([1])
  const next = new Set([2])
  assert.equal(kept(() => next)(prev), next)
})

test("a throw or a rejection is logged and the value stays", async () => {
  const log = mock.method(console, "error", () => {})
  assert.equal(kept(() => { throw new Error("x") })(7), 7)
  assert.equal(await kept(async () => { throw new Error("x") })(7), 7)
  assert.equal(log.mock.callCount(), 2)
})
