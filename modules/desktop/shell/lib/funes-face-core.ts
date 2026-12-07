// The pure half of panes/FunesFace.tsx: which face Funes wears, and the faces themselves as
// plain rows of text, so changing him is editing the strings below.
import type { Role } from "./palette"

export type FaceState = "away" | "waits" | "thinking" | "idle"
export const FACE_STATES: FaceState[] = ["away", "waits", "thinking", "idle"]

export type FaceInput = { away: boolean; waits: number; thinking: boolean; forced?: string | null }

/** `forced` (FUNES_FACE) wins when it names a state; then away, waits, thinking, idle. */
export function faceState({ away, waits, thinking, forced }: FaceInput): FaceState {
  if (forced && (FACE_STATES as string[]).includes(forced)) return forced as FaceState
  if (away) return "away"
  if (waits > 0) return "waits"
  if (thinking) return "thinking"
  return "idle"
}

export const TICK_MS = 333
const BLINK_EVERY = 18

const OPEN = [
  "      ▄▄▄██████▄▄▄      ",
  "    ▄███▀▀▀▀▀▀▀▀███▄    ",
  "   ███▀          ▀███   ",
  "  ▐██   ╶─╴  ╶─╴   ██▌  ",
  "  ██▌    ◉    ◉    ▐██  ",
  "  ██▌      ╷       ▐██  ",
  "  ███      ╵       ███  ",
  "  ███▌    ╰──╯    ▐███  ",
  "  ████▄          ▄████  ",
  "  ▐████▄        ▄████▌  ",
  "  █████▌        ▐█████  ",
  " ▐█████          █████▌ ",
  " ██████          ██████ ",
  " ▀▀▀▀▀            ▀▀▀▀▀ ",
]

const BLINK = [
  "      ▄▄▄██████▄▄▄      ",
  "    ▄███▀▀▀▀▀▀▀▀███▄    ",
  "   ███▀          ▀███   ",
  "  ▐██   ╶─╴  ╶─╴   ██▌  ",
  "  ██▌    ─    ─    ▐██  ",
  "  ██▌      ╷       ▐██  ",
  "  ███      ╵       ███  ",
  "  ███▌    ╰──╯    ▐███  ",
  "  ████▄          ▄████  ",
  "  ▐████▄        ▄████▌  ",
  "  █████▌        ▐█████  ",
  " ▐█████          █████▌ ",
  " ██████          ██████ ",
  " ▀▀▀▀▀            ▀▀▀▀▀ ",
]

const WAITS = [
  "      ▄▄▄██████▄▄▄   !  ",
  "    ▄███▀▀▀▀▀▀▀▀███▄    ",
  "   ███▀          ▀███   ",
  "  ▐██   ╶─╮  ╭─╴   ██▌  ",
  "  ██▌    ●    ●    ▐██  ",
  "  ██▌      ╷       ▐██  ",
  "  ███      ╵       ███  ",
  "  ███▌    ╭──╮    ▐███  ",
  "  ████▄          ▄████  ",
  "  ▐████▄        ▄████▌  ",
  "  █████▌        ▐█████  ",
  " ▐█████          █████▌ ",
  " ██████          ██████ ",
  " ▀▀▀▀▀            ▀▀▀▀▀ ",
]

const THINK_LEFT = [
  "      ▄▄▄██████▄▄▄      ",
  "    ▄███▀▀▀▀▀▀▀▀███▄    ",
  "   ███▀          ▀███   ",
  "  ▐██  ╶─╴  ╶─╴    ██▌  ",
  "  ██▌   ◉    ◉     ▐██  ",
  "  ██▌      ╷       ▐██  ",
  "  ███      ╵       ███  ",
  "  ███▌    ╶──╴    ▐███  ",
  "  ████▄          ▄████  ",
  "  ▐████▄        ▄████▌  ",
  "  █████▌        ▐█████  ",
  " ▐█████          █████▌ ",
  "▐█████          █████▌  ",
  "▀▀▀▀▀            ▀▀▀▀▀  ",
]

const THINK_MID = [
  "      ▄▄▄██████▄▄▄      ",
  "    ▄███▀▀▀▀▀▀▀▀███▄    ",
  "   ███▀          ▀███   ",
  "  ▐██   ╶─╴  ╶─╴   ██▌  ",
  "  ██▌    ◉    ◉    ▐██  ",
  "  ██▌      ╷       ▐██  ",
  "  ███      ╵       ███  ",
  "  ███▌    ╶──╴    ▐███  ",
  "  ████▄          ▄████  ",
  "  ▐████▄        ▄████▌  ",
  "  █████▌        ▐█████  ",
  " ▐█████          █████▌ ",
  " ██████          ██████ ",
  " ▀▀▀▀▀            ▀▀▀▀▀ ",
]

const THINK_RIGHT = [
  "      ▄▄▄██████▄▄▄      ",
  "    ▄███▀▀▀▀▀▀▀▀███▄    ",
  "   ███▀          ▀███   ",
  "  ▐██    ╶─╴  ╶─╴  ██▌  ",
  "  ██▌     ◉    ◉   ▐██  ",
  "  ██▌      ╷       ▐██  ",
  "  ███      ╵       ███  ",
  "  ███▌    ╶──╴    ▐███  ",
  "  ████▄          ▄████  ",
  "  ▐████▄        ▄████▌  ",
  "  █████▌        ▐█████  ",
  " ▐█████          █████▌ ",
  "  ▐█████          █████▌",
  "  ▀▀▀▀▀            ▀▀▀▀▀",
]

const AWAY = [
  "      ▄▄▄██████▄▄▄      ",
  "    ▄███▀▀▀▀▀▀▀▀███▄ z  ",
  "   ███▀          ▀███ z ",
  "  ▐██              ██▌  ",
  "  ██▌    ‿    ‿    ▐██  ",
  "  ██▌      ╷       ▐██  ",
  "  ███      ╵       ███  ",
  "  ███▌     ──     ▐███  ",
  "  ████▄          ▄████  ",
  "  ▐████▄        ▄████▌  ",
  "  █████▌        ▐█████  ",
  " ▐█████          █████▌ ",
  " ██████          ██████ ",
  " ▀▀▀▀▀            ▀▀▀▀▀ ",
]

export const FRAMES: Record<FaceState, string[][]> = {
  idle: [OPEN, BLINK],
  waits: [WAITS],
  thinking: [THINK_LEFT, THINK_MID, THINK_RIGHT, THINK_MID],
  away: [AWAY],
}

/** The face at `tick` (one every TICK_MS): idle blinks once every BLINK_EVERY ticks. */
export function frame(state: FaceState, tick: number): string[] {
  const fs = FRAMES[state]
  if (state === "idle") return fs[tick % BLINK_EVERY === BLINK_EVERY - 1 ? 1 : 0]
  return fs[tick % fs.length]
}

/** Whether `state` changes from tick to tick: a still face needs no timer. */
export const moves = (state: FaceState): boolean => state === "idle" || FRAMES[state].length > 1

const HAIR = new Set("▄▀█▌▐▓▒░")
const MARKS: Record<string, Role> = { "!": "attention", z: "meta" }
const roleOf = (ch: string): Role => (HAIR.has(ch) ? "structure" : MARKS[ch] ?? "body")
const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")

/** One row as Pango markup: hair, marks and the face each in their role's colour; blanks plain. */
export function markup(row: string, colours: Record<Role, string>): string {
  let out = "", run = "", role: Role | null = null
  const flush = () => { if (run) out += role ? `<span foreground="${colours[role]}">${esc(run)}</span>` : run; run = "" }
  for (const ch of row) {
    const r = ch === " " ? null : roleOf(ch)
    if (r !== role) { flush(); role = r }
    run += ch
  }
  flush()
  return out
}
