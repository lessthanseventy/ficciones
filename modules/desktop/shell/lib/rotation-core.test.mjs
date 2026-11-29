// node --test lib/rotation-core.test.mjs (mise shell:test): the backdrop rotation's one pile.
import { test } from "node:test"
import assert from "node:assert/strict"
import { pickTurn, source } from "./rotation-core.ts"

const ambient = (name) => ({ kind: "ambient", name })
const hack = (name) => ({ kind: "hack", name })
const shader = (name) => ({ kind: "shader", name })

test("ambients, hacks and shaders are one pile, each entry as likely as any other", () => {
  const n = 5
  const picks = Array.from({ length: n }, (_, i) => pickTurn(["life", "rain"], ["xjack", "glmatrix"], ["moire"], [], () => i / n))
  assert.deepEqual(picks, [ambient("life"), ambient("rain"), hack("xjack"), hack("glmatrix"), shader("moire")])
})

test("what any monitor is showing is not picked", () => {
  assert.deepEqual(pickTurn(["life"], ["xjack", "moire"], [], [ambient("life"), hack("xjack")], () => 0), hack("moire"))
})

test("entries of one name and different kinds are different entries", () => {
  assert.deepEqual(pickTurn(["maze"], ["moire"], ["moire"], [ambient("maze"), hack("moire")], () => 0), shader("moire"))
})

test("a pile with nothing fresh repeats rather than stops", () => {
  assert.deepEqual(pickTurn(["life"], [], [], [ambient("life")], () => 0), ambient("life"))
})

test("an empty pile picks nothing", () => {
  assert.equal(pickTurn([], [], [], [], () => 0), null)
})

test("a source that is none of the four reads as hacks", () => {
  assert.equal(source("shaders"), "shaders")
  assert.equal(source("lasers"), "hacks")
})
