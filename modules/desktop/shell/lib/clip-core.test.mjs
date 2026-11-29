// node --test lib/clip-core.test.mjs (mise shell:test): how a cliphist line becomes a clip.
import { test } from "node:test"
import assert from "node:assert/strict"
import { parseClip } from "./clip-core.ts"

test("a text line keeps its words on one line, with its length", () => {
  assert.deepEqual(parseClip("12\thello\n  there\tx", "/d"), { id: "12", kind: "text", text: "hello there x", meta: "15c" })
})

test("an image line names the file decoded for it", () => {
  const c = parseClip("7\t[[ binary data 12 KiB png 640x480 ]]", "/d")
  assert.deepEqual(c, { id: "7", kind: "image", text: "png", meta: "640x480 · 12 KiB", file: "/d/7.png" })
})

test("a line with no id is no clip", () => {
  assert.equal(parseClip("\tx", "/d"), null)
})
