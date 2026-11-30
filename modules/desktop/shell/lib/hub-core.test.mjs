// node --test lib/hub-core.test.mjs (mise shell:test): which keys close the hub.
import { test } from "node:test"
import assert from "node:assert/strict"
import { hubKey } from "./hub-core.ts"

test("with the terminal focused, Esc, q and every other key are the terminal's", () => {
  assert.equal(hubKey(true, "escape"), "pass")
  assert.equal(hubKey(true, "q"), "pass")
  assert.equal(hubKey(true, "other"), "pass")
})

test("with the focus elsewhere in the hub, Esc and q close it and other keys pass", () => {
  assert.equal(hubKey(false, "escape"), "close")
  assert.equal(hubKey(false, "q"), "close")
  assert.equal(hubKey(false, "other"), "pass")
})
