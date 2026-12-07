// node --test lib/funes-chat-core.test.mjs (mise shell:test): Funes's transcript read into turns.
import { test } from "node:test"
import assert from "node:assert/strict"
import { projectDir, parseLine, append, wholeLines, state, KEEP } from "./funes-chat-core.ts"

// Shapes cut from a real transcript, the words replaced.
const FIXTURE = [
  { type: "mode", mode: "default" },
  { type: "user", message: { role: "user", content: "what is on my plate?" } },
  { type: "user", message: { role: "user", content: [{ type: "text", text: "<system-reminder>\nthe date is x\n</system-reminder>" }] } },
  { type: "user", message: { role: "user", content: "babylon: this prompt is P9" } },
  { type: "assistant", message: { role: "assistant", content: [{ type: "thinking", thinking: "hm" }] } },
  { type: "assistant", message: { role: "assistant", content: [{ type: "tool_use", id: "t1", name: "ToolSearch", input: {} }] } },
  { type: "user", message: { role: "user", content: [{ type: "tool_result", tool_use_id: "t1", content: "ok" }] } },
  { type: "assistant", message: { role: "assistant", content: [{ type: "text", text: "Two tickets wait." }] } },
  { type: "api-request" },
].map((e) => JSON.stringify(e))

test("a transcript reads as you, notes, tool names and Funes; tool results and unknown shapes are left out", () => {
  assert.deepEqual(append([], FIXTURE), [
    { kind: "you", text: "what is on my plate?" },
    { kind: "note", text: "<system-reminder>" },
    { kind: "note", text: "babylon: this prompt is P9" },
    { kind: "tool", text: "ToolSearch" },
    { kind: "funes", text: "Two tickets wait." },
  ])
})

test("a line that is no JSON or no object holds no turns", () => {
  for (const l of ["", "{", "null", "3", '{"type":"user"}', '{"type":"user","message":{"content":5}}']) assert.deepEqual(parseLine(l), [])
})

test("the last 200 turns are kept", () => {
  const line = JSON.stringify({ type: "user", message: { content: "x" } })
  assert.equal(append([], Array(KEEP + 30).fill(line)).length, KEEP)
})

test("thinking until Funes has the last word", () => {
  const t = (k) => ({ kind: k, text: "x" })
  assert.equal(state([]), "idle")
  assert.equal(state([t("you")]), "thinking")
  assert.equal(state([t("you"), t("tool")]), "thinking")
  assert.equal(state([t("you"), t("tool"), t("funes")]), "idle")
})

test("a line still being written waits for its newline", () => {
  assert.deepEqual(wholeLines('{"a":1}\n{"b"'), { lines: ['{"a":1}'], rest: '{"b"' })
  assert.deepEqual(wholeLines("{"), { lines: [], rest: "{" })
})

test("the transcript directory is the cwd with / and . made -", () => {
  assert.equal(projectDir("/home/andrew/.local/share/funes"), "-home-andrew--local-share-funes")
})
