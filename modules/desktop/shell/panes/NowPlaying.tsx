import Gtk from "gi://Gtk?version=4.0"
import Mpris from "gi://AstalMpris"
import { createBinding, createComputed, createState } from "ags"
import { interval, type Timer as T } from "ags/time"
import { Panel } from "../lib/tui"
import { fullscreenMonitors, hypr } from "../lib/hypr"
import { soundPids, playerSounding, volumeWheel } from "../lib/sound"
import { hoverPopover } from "../lib/hover"
import { MediaCard } from "./Media"

const mpris = Mpris.get_default()
const players = createBinding(mpris, "players")
type Now = { p: Mpris.Player; title: string; artist: string; playing: boolean } | null
/** what to show: the playing player first, else the first with a title; re-picked on any change */
const [nowPlaying, setNow] = createState<Now>(null)
const hooked = new WeakSet<Mpris.Player>()
// "playing" is the truth from PipeWire when the player's process is making sound, whatever
// its Mpris status says (lib/sound); the Mpris status still counts when nothing is audible yet
function pick() {
  const ps = players.peek()
  const pids = soundPids.peek()
  const playing = (x: Mpris.Player) => x.playbackStatus === Mpris.PlaybackStatus.PLAYING || playerSounding(x.busName, pids)
  const p = ps.find(playing) ?? ps.find((x) => x.title) ?? null
  const next = p ? { p, title: p.title ?? "", artist: p.artist ?? "", playing: playing(p) } : null
  const was = nowPlaying.peek()
  if (was?.p === next?.p && was?.title === next?.title && was?.artist === next?.artist && was?.playing === next?.playing) return
  setNow(next)
}
soundPids.subscribe(pick)
function hook() {
  for (const p of players.peek()) if (!hooked.has(p)) {
    hooked.add(p)
    for (const sig of ["notify::playback-status", "notify::title", "notify::artist", "notify::metadata"] as const) p.connect(sig, pick)
  }
  pick()
}
players.subscribe(hook)
hook()
// and a re-pick on a timer: Floorp on a streaming site advanced an episode with no property
// notify the cell saw (it sat on the old one until a restart, 2026-09-07); pick is cheap
interval(5000, pick)
// the title as a marquee when it is longer than the cell: a window that slides every 300 ms
const TRACK_W = 36
const [slide, setSlide] = createState(0)
let slider: T | null = null
const trackText = createComputed(() => {
  const n = nowPlaying(), off = slide()
  if (!n) return ""
  const s = [n.title, n.artist].filter(Boolean).join(" — ")
  if (s.length <= TRACK_W) return s
  const loop = `${s}   ·   `
  const d = loop + loop
  return d.slice(off % loop.length, (off % loop.length) + TRACK_W)
})
// no row, nothing to slide, while every monitor shows a fullscreen window
const rowShown = () => hypr.get_monitors().some((m) => !fullscreenMonitors.peek().has(m.name))
const retime = () => {
  const n = nowPlaying.peek()
  const long = !!n && [n.title, n.artist].filter(Boolean).join(" — ").length > TRACK_W
  if (long && n?.playing && rowShown()) { slider ??= interval(300, () => setSlide((x) => x + 1)) }
  else { slider?.cancel(); slider = null; setSlide(0) }
}
nowPlaying.subscribe(retime)
fullscreenMonitors.subscribe(retime)

/** a media popover is up somewhere — the card's live capture runs only then */
export const [mediaShown, setMediaShown] = createState(false)
let mediaPops = 0

/** now playing: transport in the cell, the title marquees when long, the media card in a popover */
export function NowPlaying() {
  return (
    <box cssClasses={["cell", "deck-media"]} spacing={6} visible={nowPlaying((p) => !!p)} $={(self) => self.add_controller(volumeWheel())}>
      <button cssClasses={["tp"]} onClicked={() => nowPlaying.peek()?.p.previous()} visible={nowPlaying((n) => !!n?.p.canGoPrevious)}><label label={"\uf048"} /></button>
      <button cssClasses={["tp"]} onClicked={() => nowPlaying.peek()?.p.play_pause()}><label label={nowPlaying((p) => (p?.playing ? "\uf04c" : "\uf04b"))} /></button>
      <button cssClasses={["tp"]} onClicked={() => nowPlaying.peek()?.p.next()} visible={nowPlaying((n) => !!n?.p.canGoNext)}><label label={"\uf051"} /></button>
      <menubutton cssClasses={["clickable", "deck-title"]} direction={Gtk.ArrowType.UP} $={(self) => hoverPopover(self, "deck")}>
        <label cssClasses={["deck-track"]} label={trackText} widthChars={TRACK_W} maxWidthChars={TRACK_W} xalign={0} />
        <popover cssClasses={["pop", "pop-media", "mediapop"]} $={(self) => { self.connect("show", () => setMediaShown(++mediaPops > 0)); self.connect("hide", () => setMediaShown((mediaPops = Math.max(0, mediaPops - 1)) > 0)) }}>
          <Panel title={"\u{f075a}  MEDIA"} cssClasses={["card", "card-media"]}><MediaCard /></Panel>
        </popover>
      </menubutton>
    </box>
  )
}
