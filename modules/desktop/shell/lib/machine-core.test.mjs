// node --test lib/machine-core.test.mjs (mise shell:test): the machine actions list.
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { parseList, runArgv, lastLines, matchAction } from "./machine-core.ts"

const ACTIONS = parseList(readFileSync(new URL("../../machine-actions.json", import.meta.url), "utf8"))

test("every action has a unique id and says what it does", () => {
  assert.equal(new Set(ACTIONS.map((a) => a.id)).size, ACTIONS.length)
  for (const a of ACTIONS) assert.ok(a.label.length > 0 && a.does.length > 0, a.id)
})

test("the shell keeps what a button says, not what the command runs", () => {
  assert.deepEqual(Object.keys(ACTIONS[0]).sort(), ["does", "id", "label"])
})

test("a run goes through the machine-action command", () => {
  assert.deepEqual(runArgv(ACTIONS[0], "/bin/machine-action"), ["/bin/machine-action", "run", "switch"])
})

test("the tail keeps the last lines only", () => {
  assert.deepEqual(lastLines(["a", "b ", "c"], 2), ["b", "c"])
})

test("the launcher finds an action by label or id, and nothing for an empty word", () => {
  assert.deepEqual(matchAction(ACTIONS, "switch").map((a) => a.id), ["switch"])
  assert.deepEqual(matchAction(ACTIONS, "restart").map((a) => a.id), ["shell", "babylon"])
  assert.deepEqual(matchAction(ACTIONS, " "), [])
})
