// node --test lib/machine-core.test.mjs (mise shell:test): the machine actions list.
import { test } from "node:test"
import assert from "node:assert/strict"
import { MACHINE_ACTIONS, runArgv, lastLines, matchAction } from "./machine-core.ts"

test("every action has a unique id and says what it does", () => {
  assert.equal(new Set(MACHINE_ACTIONS.map((a) => a.id)).size, MACHINE_ACTIONS.length)
  for (const a of MACHINE_ACTIONS) assert.ok(a.does.length > 0 && a.argv.length > 0, a.id)
})

test("a run goes through a transient unit from the repo", () => {
  const a = MACHINE_ACTIONS.find((x) => x.id === "switch")
  const argv = runArgv(a, "/r")
  assert.deepEqual(argv.slice(0, 3), ["systemd-run", "--user", "--pipe"])
  assert.ok(argv.includes("--working-directory=/r"))
  assert.deepEqual(argv.slice(-3), ["mise", "run", "home:switch"])
  assert.ok(argv.includes("bash") && argv.some((x) => x.includes("notify-send")), "the unit sends its own notice")
})

test("the tail keeps the last lines only", () => {
  assert.deepEqual(lastLines(["a", "b ", "c"], 2), ["b", "c"])
})

test("the launcher finds an action by label or id, and nothing for an empty word", () => {
  assert.deepEqual(matchAction("switch").map((a) => a.id), ["switch"])
  assert.deepEqual(matchAction("restart").map((a) => a.id), ["shell", "babylon"])
  assert.deepEqual(matchAction(" "), [])
})
