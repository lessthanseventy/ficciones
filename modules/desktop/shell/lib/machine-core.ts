// The machine's one-click actions: the Hub's MACHINE panel and the Launcher read this one list.
// `id` is the seam babylon's restart and install items can name.

export type MachineAction = {
  id: string
  label: string
  /** what it restarts or touches, said on the button */
  does: string
  /** argv, run from the repo */
  argv: string[]
}

const mise = (task: string) => ["mise", "run", task]

export const MACHINE_ACTIONS: MachineAction[] = [
  { id: "switch", label: "home:switch", does: "installs the checkout; restarts only the units that changed", argv: mise("home:switch") },
  { id: "update", label: "machine:update", does: "switch, then restarts the shell; every Claude keeps running", argv: mise("machine:update") },
  { id: "shell", label: "restart shell", does: "restarts the bar, rail, deck and hub", argv: mise("shell:restart") },
  { id: "babylon", label: "restart babylon", does: "restarts the ticket server; running Claudes keep going", argv: ["systemctl", "--user", "restart", "babylon.service"] },
  { id: "hypr", label: "hypr:check", does: "loads the Hyprland config in a nested instance; touches nothing live", argv: mise("hypr:check") },
  { id: "gpu", label: "gpu-hang report", does: "shows the GPU-hang watch's last lines", argv: ["sh", "-c", 'tail -n 20 "$HOME/.local/state/gpu-hang.log" || echo "no report"'] },
  {
    id: "failed", label: "failed unit's journal", does: "shows a failed user unit's log",
    argv: ["sh", "-c", 'u=$(systemctl --user --failed --no-legend --plain | head -n 1 | cut -d" " -f1); if [ -n "$u" ]; then journalctl --user -u "$u" -n 30 --no-pager; else echo "no failed unit"; fi'],
  },
]

// The unit ends its own run with the notice: a restart of the shell takes the shell's reader away,
// and the tee keeps logging until the action ends. warn-nopipe, not warn: a lost reader must not
// turn tee's exit, and with pipefail the run's, into a failure.
const WRAP = [
  'trap "" PIPE; set -o pipefail; log=$(mktemp); label=$1; shift',
  '"$@" 2>&1 | tee --output-error=warn-nopipe "$log"; rc=$?',
  'if [ "$rc" -eq 0 ]; then s=ok; else s=failed; fi',
  'notify-send -a machine "$label: $s" "$(tail -n 4 "$log")"; rm -f "$log"; exit "$rc"',
].join("\n")

/** Run in a transient user unit: a restart of the shell does not take its own run with it. */
export const runArgv = (a: MachineAction, repo: string) =>
  ["systemd-run", "--user", "--pipe", "--wait", "--collect", "--quiet", `--working-directory=${repo}`, "bash", "-c", WRAP, "_", a.label, ...a.argv]

export const lastLines = (lines: string[], n = 6) => lines.slice(-n).map((l) => l.trimEnd())

/** Launcher words: "switch", "restart shell", "machine update" find an action by label or id. */
export const matchAction = (q: string): MachineAction[] => {
  const n = q.trim().toLowerCase()
  return n ? MACHINE_ACTIONS.filter((a) => a.label.toLowerCase().includes(n) || a.id.includes(n)) : []
}
