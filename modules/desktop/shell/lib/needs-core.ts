import type { Item } from "./board-core"

/** The items that ask something of the human: tier now, or none, as before tiers existed; later and system never, nor a status-only one. */
export const noticed = (all: Item[]) => all.filter((i) => !i.status && (i.tier === null || i.tier === "now"))

export const HINT = "x-needs-you"
