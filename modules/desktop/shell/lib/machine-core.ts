// The machine's one-click actions, as the dashboard's MACHINE card and the Launcher use them. The list is
// modules/desktop/machine-actions.json, installed beside the `machine-action` command that runs it
// (and that arena reads too); `id` is the seam babylon's restart and install items can name.

export type MachineAction = {
  id: string
  label: string
  /** what it restarts or touches, said on the button */
  does: string
}

/** The list file is one JSON array. */
export const parseList = (text: string): MachineAction[] =>
  (JSON.parse(text) as MachineAction[]).map(({ id, label, does }) => ({ id, label, does }))

/** The command runs it from the repo, in a transient user unit, and sends its own notice. */
export const runArgv = (a: MachineAction, command = "machine-action") => [command, "run", a.id]

export const lastLines = (lines: string[], n = 6) => lines.slice(-n).map((l) => l.trimEnd())

/** Launcher words: "switch", "restart shell", "machine update" find an action by label or id. */
export const matchAction = (actions: MachineAction[], q: string): MachineAction[] => {
  const n = q.trim().toLowerCase()
  return n ? actions.filter((a) => a.label.toLowerCase().includes(n) || a.id.includes(n)) : []
}
