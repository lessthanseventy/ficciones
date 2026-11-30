// Run under gjs, the shell's real runtime (mise shell:test): the ambient modes need palette and chargrid, which node cannot load.
// Every mode but the Library (it reads books off the network) is stepped on a small grid: it must not throw, must draw, and a click must not break it.
import { CharGrid } from "./chargrid"
import { makeModes, setFastHz, FAST_HZ, SLOW_HZ } from "./ambient"

const lit = (g: CharGrid) => g.dots.reduce((n, d) => n + (d ? 1 : 0), 0)

for (const hz of [SLOW_HZ, 15]) {
  setFastHz(hz)
  for (const m of makeModes().filter((m) => m.name !== "babel")) {
    const g = new CharGrid(60, 20)
    m.init(g)
    let drawn = 0
    for (let i = 0; i < 150; i++) {
      m.step(g)
      drawn = Math.max(drawn, lit(g))
      if (i === 40) m.poke?.(g, 50, 30)
    }
    if (drawn === 0) throw new Error(`${m.name} at ${hz} Hz drew nothing in 150 steps`)
    if (m.text) throw new Error(`${m.name} paints its own rows but is not the Library`)
    if (g.lines().length !== 20) throw new Error(`${m.name} left a grid of ${g.lines().length} rows`)
  }
}

setFastHz(15)
const names = makeModes().map((m) => m.name)
if (new Set(names).size !== names.length) throw new Error(`two modes share a name: ${names}`)

for (const [asked, got] of [[40, 40], [7, 5], [13, 15], [1, SLOW_HZ]]) {
  setFastHz(asked)
  if (FAST_HZ !== got) throw new Error(`setFastHz(${asked}) gave ${FAST_HZ}, wanted ${got}: a whole multiple of ${SLOW_HZ}, no lower than it`)
}
print(`ambient: ${names.length} modes ok under gjs`)
