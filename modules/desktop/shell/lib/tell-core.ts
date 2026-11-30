// The pure half of the tell entry: the line goes to `babylon tell` (work), `asterion -- --tell` (the house) or, as a
// want with its screenshot, `babylon idea --project Ficciones` (wrong), and what it answers comes back.

/** runs argv, resolves with its exit status and stderr, rejects if it cannot start */
export type Run = (argv: string[]) => Promise<{ code: number; err: string }>

export type Dest = "work" | "house" | "wrong"

/** babylon's project for this computer itself */
const THIS_COMPUTER = "Ficciones"
const NAME: Record<Dest, string> = { work: "babylon tell", house: "asterion -- --tell", wrong: "babylon idea" }

function argvFor(dest: Dest, line: string, shot?: string): string[] {
  if (dest === "house") return ["asterion", "--", "--tell", line]
  if (dest === "wrong") return ["babylon", "idea", shot ? `${line}\n\nScreenshot: ${shot}` : line, "--project", THIS_COMPUTER]
  return ["babylon", "tell", line]
}

export type Sent = { ok: true } | { ok: false; reason: string }

/** Tell `dest` the `line`, with the path of a screenshot `shot` for a wrong thing. A refusal is the command's own first line of stderr. */
export async function sendTell(line: string, run: Run, dest: Dest = "work", shot?: string): Promise<Sent> {
  try {
    const { code, err } = await run(argvFor(dest, line, shot))
    if (code === 0) return { ok: true }
    return { ok: false, reason: err.trim().split("\n")[0] || `${NAME[dest]} exited ${code}` }
  } catch (e) {
    return { ok: false, reason: String(e) }
  }
}
