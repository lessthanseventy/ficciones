import { L, dispatch } from "../lib/hyprlua"
import Gtk from "gi://Gtk?version=4.0"
import type Hyprland from "gi://AstalHyprland"
import Pango from "gi://Pango?version=1.0"
import { For, createBinding, createComputed, onCleanup } from "ags"
import { hypr, focusedClient, focusedWorkspace, addr } from "../lib/hypr"
import { toggleSidecar, sidecarAddrs } from "../lib/sidecar"
import { hoverPopover, cards } from "../lib/hover"
import { Panel, LazyPopover, RuleH } from "../lib/tui"
import { iconFor } from "../lib/icons"
import { query } from "../lib/hyprsock"
import { CLASS as QUAKE_CLASS } from "../lib/quake"

/**
 * The workspace's windows, left to right as they sit in the strip: the focused one as
 * class + title, the rest as icons (click focuses). The bar's left half is theirs.
 */
export function Windows({ connector }: { connector: string }) {
  // This monitor's active workspace, not the globally focused one: two bars, two workspaces.
  const activeWs = () => hypr.get_monitors().find((m) => m.name === connector)?.activeWorkspace
  // left to right by LIVE position: AstalHyprland's cached x goes stale as the scrolling
  // layout shifts columns (and a pinned sidecar sits at the far left)
  const hyprClients = createBinding(hypr, "clients")
  const clients = createComputed(() => {
    // focus moves are triggers: the live positions below are read from hyprctl, not tracked
    focusedWorkspace(); focusedClient()
    const cs = hyprClients()
    const ws = activeWs()
    let live = new Map<string, { x: number; hidden: boolean }>()
    try { live = new Map((JSON.parse(query("j/clients")) as { address: string; at: [number, number]; hidden: boolean }[]).map((c) => [c.address.replace(/^0x/, ""), { x: c.at[0], hidden: c.hidden }])) } catch { /* cached order */ }
    const at = (c: Hyprland.Client) => live.get(c.address.replace(/^0x/, ""))
    const x = (c: Hyprland.Client) => at(c)?.x ?? c.x
    // the F12 dropdown is a panel, not a window of the strip (lib/quake.ts)
    // a swallowed terminal stays mapped on its workspace, hidden behind the window it launched
    return cs.filter((c) => ws && c.workspace?.id === ws.id && c.mapped && c.class !== QUAKE_CLASS && !at(c)?.hidden).sort((a, b) => x(a) - x(b))
  })
  // Stops at the ends, no wrap — same as the rail's wheel.
  const scroll = new Gtk.EventControllerScroll({ flags: Gtk.EventControllerScrollFlags.VERTICAL })
  scroll.connect("scroll", (_, __, dy) => {
    const cs = clients.peek()
    const i = cs.findIndex((c) => c.address === focusedClient()?.address)
    const next = cs[i + (dy > 0 ? 1 : -1)]
    if (i >= 0 && next) dispatch(L.focusWindow(addr(next)))
    return true
  })
  return (
    <box cssClasses={["windows"]} hexpand={false} $={(self) => self.add_controller(scroll)}>
      <For each={clients}>
        {(c) => {
          const focused = focusedClient((f) => f?.address === c.address)
          const title = createBinding(c, "title")
          const width = createBinding(c, "width"), height = createBinding(c, "height"), pinned = createBinding(c, "pinned")
          const w = addr(c)
          return (
            <menubutton
              cssClasses={focused((f) => ["win", ...(f ? ["focused"] : [])])}
              direction={Gtk.ArrowType.DOWN}
              // a background window: the click just focuses it. The focused one: the click opens
              // its menu, never focuswindow, which would still scroll the layout to it
              $={(self) => {
                const pop = hoverPopover(self, "bar", () => {
                  if (hypr.focusedClient?.address === c.address) return true
                  dispatch(L.focusWindow(w))
                  return false
                })
                // `window` is the focused window's card
                const claim = () => { if (focused.peek()) cards.set("window", pop) }
                claim()
                focused.subscribe(claim)
                onCleanup(() => { if (cards.get("window") === pop) cards.delete("window") })
              }}
            >
              <box spacing={8}>
                <image iconName={iconFor(c)} pixelSize={18} />
                <label cssClasses={["klass"]} label={c.class} visible={focused} />
                <label cssClasses={["title"]} label={title} visible={focused} ellipsize={Pango.EllipsizeMode.END} maxWidthChars={40} xalign={0} />
              </box>
              <LazyPopover cssClasses={["pop", "pop-window"]}>
                {() => <Panel title={`\u{f05af}  ${(c.class || "window").toUpperCase()}`} cssClasses={["card", "card-window"]} spacing={4}>
                  <label cssClasses={["prose"]} label={title} xalign={0} wrap maxWidthChars={44} />
                  <box cssClasses={["kv"]} spacing={16}>
                    <label cssClasses={["dim", "sm"]} label={`pid ${c.pid}`} />
                    <label cssClasses={["dim", "sm"]} label={createBinding(c, "workspace")((w) => `ws ${w?.id ?? "?"}`)} />
                    <label cssClasses={["dim", "sm"]} label={createComputed(() => `${width()}×${height()}`)} />
                    <label cssClasses={["dim", "sm"]} label={createBinding(c, "floating")((f) => (f ? "floating" : "tiled"))} />
                    <label cssClasses={["dim", "sm"]} label={c.xwayland ? "xwayland" : "wayland"} />
                  </box>
                  <RuleH />
                  <box spacing={6} cssClasses={["winacts"]}>
                    <button cssClasses={["act"]} onClicked={() => dispatch(L.float(w))}><label label={createBinding(c, "floating")((f) => (f ? "tile" : "float"))} /></button>
                    <button cssClasses={["act"]} onClicked={() => toggleSidecar(c)}><label label={createComputed(() => (Object.values(sidecarAddrs()).includes(c.address) || pinned() ? "unpin" : "pin"))} /></button>
                    <button cssClasses={["act"]} onClicked={() => dispatch(L.fullscreen(w, "fullscreen"))}><label label="fullscreen" /></button>
                    <button cssClasses={["act"]} onClicked={() => dispatch(L.moveToWorkspace(w, "special:magic", true))}><label label="to special" /></button>
                    <box hexpand />
                    <button cssClasses={["act", "red"]} onClicked={() => dispatch(L.close(w))}><label label="close" /></button>
                  </box>
                </Panel>}
              </LazyPopover>
            </menubutton>
          )
        }}
      </For>
      <label cssClasses={["title", "empty"]} label="no window" visible={clients((cs) => cs.length === 0)} />
    </box>
  )
}
