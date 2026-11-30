// node --test lib/top-core.test.mjs (mise shell:test): the process list and the addresses as rows.
import { test } from "node:test"
import assert from "node:assert/strict"
import { parsePs, parseAddrs } from "./top-core.ts"

test("ps lines become rows, a command name keeps its spaces, and the list is cut at `rows`", () => {
  const out = "  101  12.5  3.1 firefox\n 202   0.0  0.4 Web Content\n 303 0.1 0.0 kworker\n"
  assert.deepEqual(parsePs(out, 2), [
    { pid: 101, cpu: 12.5, mem: 3.1, comm: "firefox" },
    { pid: 202, cpu: 0, mem: 0.4, comm: "Web Content" },
  ])
})

test("no output is no rows", () => {
  assert.deepEqual(parsePs("", 10), [])
  assert.deepEqual(parsePs("\n", 10), [])
})

test("addresses: the IPv4 of each interface, none for one without", () => {
  const j = JSON.stringify([
    { ifname: "lo", addr_info: [{ family: "inet", local: "127.0.0.1" }] },
    { ifname: "wlan0", addr_info: [{ family: "inet", local: "192.168.1.5" }, { family: "inet6", local: "fe80::1" }] },
    { ifname: "down0" },
  ])
  assert.deepEqual(parseAddrs(j), { lo: "127.0.0.1", wlan0: "192.168.1.5" })
})

test("addresses from text that is no JSON, or no list, are none", () => {
  assert.deepEqual(parseAddrs(""), {})
  assert.deepEqual(parseAddrs("{"), {})
  assert.deepEqual(parseAddrs("{}"), {})
})
