// The deck's timer: a countdown ("25m", "1h10", "90s"), an alarm at a clock time ("14:30"),
// or a pomodoro (work/break rounds, "pomo", "pomo 50/10"). One at a time. The row shows what
// is left; the end is a critical notice, so it pins to the deck until you click it. The running
// one is kept on disk: a shell restart picks it up, and one that ended meanwhile rings at once.
import GLib from "gi://GLib"
import { createState } from "ags"
import { execAsync } from "ags/process"
import { interval, type Timer as T } from "ags/time"
import { logEvent } from "./log"
import { duration, hhmm } from "./format"
import { play } from "./sfx"
import { parseDuration, parseClock, loadTimer, type Timer } from "./timer-core"

export type { Kind, Timer } from "./timer-core"
export const [timer, setTimer] = createState<Timer | null>(null)
/** seconds left, ticked once a second while a timer runs */
export const [left, setLeft] = createState(0)

let tick: T | null = null

const STATE = `${GLib.get_user_state_dir()}/astal-shell/timer.json`
function keep(t: Timer | null) {
  try {
    if (!t) return void GLib.unlink(STATE)
    GLib.mkdir_with_parents(GLib.path_get_dirname(STATE), 0o755)
    GLib.file_set_contents(STATE, JSON.stringify(t))
  } catch (e) { console.error("timer state:", String(e)) }
}

/**
 * What a launcher line means, or null: "25m" / "timer 25m" → countdown, "14:30" / "alarm 9pm"
 * → alarm, "pomo" / "pomodoro 50/10" → pomodoro, "stop" while one runs → stop.
 */
export function parseSpec(q: string): { title: string; start: () => void } | null {
  const s = q.trim().toLowerCase().replace(/^(timer|alarm)\s+/, "")
  if (/^(stop|cancel)( timer)?$/.test(s) && timer.peek()) return { title: "stop the timer", start: stopTimer }
  const pomo = s.match(/^pomo(?:doro)?(?:\s+(\d+)\s*\/\s*(\d+))?$/)
  if (pomo) { const w = Number(pomo[1] ?? 25), r = Number(pomo[2] ?? 5); return { title: `pomodoro ${w}/${r}`, start: () => startPomodoro(w, r) } }
  const d = parseDuration(s)
  if (d) return { title: `timer ${duration(d)}`, start: () => startCountdown(d, s) }
  const at = parseClock(s)
  if (at) return { title: `alarm at ${hhmm(at)}`, start: () => startAlarm(at) }
  return null
}

function run(t: Timer) {
  setTimer(t)
  keep(t)
  setLeft((t.endsAt - Date.now()) / 1000)
  tick?.cancel()
  tick = interval(1000, () => {
    const cur = timer.peek()
    if (!cur) { tick?.cancel(); tick = null; return }
    const s = (cur.endsAt - Date.now()) / 1000
    setLeft(s)
    if (s <= 0) fire(cur)
  })
}

function notify(summary: string, body: string, critical = true) {
  execAsync(["notify-send", "-a", "timer", "-u", critical ? "critical" : "normal", "-i", "alarm-symbolic", summary, body]).catch(console.error)
}

function fire(t: Timer) {
  play("timer")
  if (t.kind === "pomodoro") {
    const next: Timer = t.phase === "work"
      ? { ...t, phase: "break", endsAt: Date.now() + (t.round! % 4 === 0 ? 15 : t.rest!) * 60_000 }
      : { ...t, phase: "work", round: t.round! + 1, endsAt: Date.now() + t.work! * 60_000 }
    notify(t.phase === "work" ? `break — round ${t.round} done` : `work — round ${next.round}`, `pomodoro ${t.work}/${t.rest}`, false)
    logEvent("shell", `pomodoro: ${next.phase} (round ${next.round})`)
    run(next)
    return
  }
  notify(t.kind === "alarm" ? "alarm" : "time's up", t.label)
  logEvent("shell", `${t.kind} done: ${t.label}`, "crit")
  stopTimer(true)
}

export function startCountdown(seconds: number, label = duration(seconds)) {
  logEvent("shell", `timer ${duration(seconds)}`)
  run({ kind: "countdown", label, endsAt: Date.now() + seconds * 1000 })
}
export function startAlarm(at: number) {
  const label = hhmm(at)
  logEvent("shell", `alarm at ${label}`)
  run({ kind: "alarm", label, endsAt: at })
}
export function startPomodoro(work = 25, rest = 5) {
  logEvent("shell", `pomodoro ${work}/${rest}`)
  run({ kind: "pomodoro", label: `pomodoro ${work}/${rest}`, phase: "work", round: 1, work, rest, endsAt: Date.now() + work * 60_000 })
}
export function stopTimer(ended = false) {
  const t = timer.peek()
  if (t && !ended) logEvent("shell", `${t.kind} stopped`, "dim")
  tick?.cancel(); tick = null
  setTimer(null); setLeft(0)
  keep(null)
}

try {
  const [ok, bytes] = GLib.file_get_contents(STATE)
  const saved = ok ? loadTimer(new TextDecoder().decode(bytes)) : null
  if (saved) run(saved)
} catch { /* none running */ }
