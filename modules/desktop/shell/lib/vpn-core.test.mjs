// node --test lib/vpn-core.test.mjs (mise shell:test): what the rail's VPN item reads off the machine.
import { test } from "node:test"
import assert from "node:assert/strict"
import { upTunnels, parseStatus, parseRelay, parseExpiry } from "./vpn-core.ts"

test("a tunnel is an interface that is UP and a wireguard-ish name or no link type", () => {
  const j = JSON.stringify([
    { ifname: "lo", link_type: "loopback", flags: ["LOOPBACK", "UP"] },
    { ifname: "wlan0", link_type: "ether", flags: ["UP"] },
    { ifname: "wg0", link_type: "none", flags: ["UP"] },
    { ifname: "tun1", link_type: "ether", flags: ["UP"] },
    { ifname: "wg-old", flags: ["BROADCAST"] },
    { ifname: "mullvad-us", flags: ["UP"] },
  ])
  assert.deepEqual(upTunnels(j), ["wg0", "tun1", "mullvad-us"])
})

test("text that is no link list holds no tunnel", () => {
  assert.deepEqual(upTunnels(""), [])
  assert.deepEqual(upTunnels("{"), [])
})

test("mullvad status: connected, with the exit location and no addresses", () => {
  const out = "Connected\n    Relay:        se-got-wg-001\n    Location:     Gothenburg, Sweden. IPv4: 1.2.3.4\n"
  assert.deepEqual(parseStatus(out), { state: "Connected", connected: true, location: "Gothenburg, Sweden." })
})

test("mullvad status: disconnected has no location, and empty output is no state", () => {
  assert.deepEqual(parseStatus("Disconnected\n"), { state: "Disconnected", connected: false, location: "" })
  assert.deepEqual(parseStatus(""), { state: "", connected: false, location: "" })
})

test("the relay and the account's expiry", () => {
  assert.equal(parseRelay("Generic constraints\n    Location:   country se\n"), "country se")
  assert.equal(parseRelay("nothing"), "")
  assert.equal(parseExpiry("Mullvad account: 1234\nExpires at:  2027-03-04 10:11:12 UTC\n"), "2027-03-04")
  assert.equal(parseExpiry(""), "")
})
