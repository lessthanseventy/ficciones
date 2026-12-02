// The bar's orchestrator card: what needs you with the buttons the bar can run, a line to tell the
// orchestrator, and one button to arena (lib/orchestrator-core.ts `rows`).
import Gtk from "gi://Gtk?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import { For, createComputed, createState } from "ags"
import { Panel, RuleH } from "../lib/tui"
import { closeKeys } from "../lib/keys"
import { board } from "../lib/board"
import { rows } from "../lib/orchestrator-core"
import { orchestratorCell, noteShown, noteTold } from "../lib/orchestrator"
import { run as runAction } from "../lib/needs"
import { goToArena, goToInbox } from "../lib/sessions"
import { itemArgs } from "../lib/sessions-core"
import { sendTell } from "../lib/tell-core"
import { run as runTell } from "../surfaces/Tell"

const shown = createComputed(() => rows(board()?.needsYou ?? []))

export function OrchestratorCard({ close, entryRef }: { close: () => void; entryRef: (e: Gtk.Entry) => void }) {
  const [refusal, setRefusal] = createState("")
  let entry: Gtk.Entry
  let sending = false
  const socket = () => board.peek()?.socket ?? null
  const act = (argv: string[]) => { runAction(argv); close() }
  const toItem = (ticket: number | null) => { goToArena(itemArgs(ticket, socket())); close() }
  const send = async () => {
    const line = entry.text.trim()
    if (!line || sending) return
    sending = true
    const at = Math.floor(Date.now() / 1000)
    const sent = await sendTell(line, runTell)
    sending = false
    if (!sent.ok) return setRefusal(sent.reason)
    noteTold(at)
    entry.text = ""
    close()
  }
  return (
    <Panel title={orchestratorCell((c) => c.text)} cssClasses={["card", "card-orch"]} spacing={4}>
      <label cssClasses={["k", "sm"]} label="NEEDS YOU" xalign={0} />
      <label cssClasses={["dim"]} label="nothing waits on you" xalign={0} visible={shown((r) => r.length === 0)} />
      <box orientation={Gtk.Orientation.VERTICAL} spacing={6}>
        <For each={shown}>
          {(r) => (
            <box orientation={Gtk.Orientation.VERTICAL} spacing={2} cssClasses={r.dim ? ["need", "dim"] : ["need"]}>
              <label label={r.text} xalign={0} wrap maxWidthChars={60} />
              <box spacing={6} halign={Gtk.Align.END}>
                {r.buttons.map((b) => (
                  <button cssClasses={["act", "clickable"]} tooltipText={b.label} onClicked={() => act(b.argv)}>
                    <label label={b.label} ellipsize={3} maxWidthChars={28} />
                  </button>
                ))}
                <button cssClasses={["act", "clickable"]} onClicked={() => toItem(r.ticket)}>
                  <label label="arena" />
                </button>
              </box>
            </box>
          )}
        </For>
      </box>
      <RuleH />
      <box cssClasses={["prompt"]} spacing={8}>
        <label cssClasses={["ps"]} label="tell the orchestrator ❯" />
        <entry
          $={(self) => {
            entry = self
            entryRef(self)
            const onKey = (kv: number) => {
              if (kv !== Gdk.KEY_Return && kv !== Gdk.KEY_KP_Enter) return false
              void send()
              return true
            }
            self.add_controller(closeKeys({ close, onKey }))
          }}
          hexpand
          widthChars={32}
          onNotifyText={() => setRefusal("")}
        />
        <label cssClasses={["hint"]} label="Enter sends" />
      </box>
      <label cssClasses={["refusal"]} label={refusal} xalign={0} wrap visible={refusal((s) => s.length > 0)} />
      <RuleH />
      <button cssClasses={["row", "clickable"]} onClicked={() => { noteShown(); goToInbox(socket()); close() }}>
        <label label="go to arena" xalign={0} />
      </button>
    </Panel>
  )
}
