// The pure half of lib/funes-chat.ts: Funes's Claude transcript (JSONL) read into the turns the
// chat view draws. An entry of a shape not known here is skipped, never thrown.

export type Turn = { kind: "you" | "funes" | "tool" | "note"; text: string }

export const KEEP = 200

/** Claude Code names a project's transcript directory by the cwd with every `/` and `.` made `-`. */
export const projectDir = (cwd: string): string => cwd.replace(/[/.]/g, "-")

const isNote = (t: string) => t.startsWith("babylon:") || t.startsWith("<system-reminder>")

const firstLine = (t: string) => t.trim().split("\n")[0]

function userTurns(content: unknown): Turn[] {
  const texts = typeof content === "string" ? [content]
    : Array.isArray(content) ? content.filter((b) => b?.type === "text" && typeof b.text === "string").map((b) => b.text as string)
    : []
  return texts.filter((t) => t.trim() !== "").map((t) => isNote(t.trimStart())
    ? { kind: "note", text: firstLine(t) }
    : { kind: "you", text: t.trim() })
}

function assistantTurns(content: unknown): Turn[] {
  if (!Array.isArray(content)) return []
  return content.flatMap((b): Turn[] => {
    if (b?.type === "text" && typeof b.text === "string" && b.text.trim() !== "") return [{ kind: "funes", text: b.text.trim() }]
    if (b?.type === "tool_use" && typeof b.name === "string") return [{ kind: "tool", text: b.name }]
    return []
  })
}

/** The turns one transcript line holds: none for a line that is no JSON or of a shape not known. */
export function parseLine(line: string): Turn[] {
  let e: { type?: unknown; message?: { content?: unknown } } | null
  try { e = JSON.parse(line) } catch { return [] }
  if (e?.type === "user") return userTurns(e.message?.content)
  if (e?.type === "assistant") return assistantTurns(e.message?.content)
  return []
}

/** The last `keep` turns of `turns` with those of `lines` after them. */
export function append(turns: Turn[], lines: string[], keep = KEEP): Turn[] {
  return [...turns, ...lines.flatMap(parseLine)].slice(-keep)
}

/** The whole lines of `buf`, and what follows the last newline: a line still being written. */
export function wholeLines(buf: string): { lines: string[]; rest: string } {
  const i = buf.lastIndexOf("\n")
  return i < 0 ? { lines: [], rest: buf } : { lines: buf.slice(0, i).split("\n").filter((l) => l !== ""), rest: buf.slice(i + 1) }
}

/** `thinking` while the last turn is yours, a hook's or a tool call with no reply after it; else `idle`. */
export function state(turns: Turn[]): "thinking" | "idle" {
  const last = turns.at(-1)
  return last && last.kind !== "funes" ? "thinking" : "idle"
}
