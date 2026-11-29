// Run under gjs, the shell's real runtime (mise shell:test): its TextDecoder is not node's.
import { decodeChunks } from "./hyprsock-core"

const bytes = new TextEncoder().encode("café 日本")
const whole = decodeChunks([bytes])
const split = decodeChunks([bytes.slice(0, 4), bytes.slice(4, 8), bytes.slice(8)])
if (whole !== "café 日本") throw new Error(`whole reply decoded as ${JSON.stringify(whole)}`)
if (split !== whole) throw new Error(`split reply decoded as ${JSON.stringify(split)}`)
if (decodeChunks([]) !== "") throw new Error("empty reply is not empty")
print("hyprsock-core: ok under gjs")
