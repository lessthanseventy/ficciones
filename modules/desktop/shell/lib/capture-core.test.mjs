// node --test lib/capture-core.test.mjs (mise shell:test): which focused window is a screenshot tool's.
import { test } from "node:test"
import assert from "node:assert/strict"
import { isCaptureWindow } from "./capture-core.ts"

test("flameshot's overlay and satty are capture windows; a terminal, or no window, is not", () => {
  assert.equal(isCaptureWindow({ class: "", title: "flameshot" }), true)
  assert.equal(isCaptureWindow({ class: "com.gabm.satty", title: "satty" }), true)
  assert.equal(isCaptureWindow({ class: "com.ghostty.quake", title: "zsh" }), false)
  assert.equal(isCaptureWindow(null), false)
})
