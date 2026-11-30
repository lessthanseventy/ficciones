// The next calendar event and how long until it — the bar's centre cell. khal's --json output
// (start as an ISO time, title); nothing when no calendar is configured or nothing is due
// today. Polled every minute; the countdown ticks off the same accessor.
import { createPoll } from "./poll"
import { execAsync } from "ags/process"
import GLib from "gi://GLib?version=2.0"
import { nextEvent, type NextUp } from "./nextup-core"

export { untilText, type NextUp } from "./nextup-core"

const hasKhal = !!GLib.find_program_in_path("khal")

export const nextUp = createPoll<NextUp>(null, 60_000, async () => {
  if (!hasKhal) return null
  try {
    return nextEvent(await execAsync(["khal", "list", "--json", "start", "--json", "title", "now", "1d"]))
  } catch { return null }
})
