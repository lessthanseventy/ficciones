// Hyprland's request socket, spoken directly: `query("cursorpos")` without spawning hyprctl.
import Gio from "gi://Gio?version=2.0"
import GLib from "gi://GLib?version=2.0"

const path = `${GLib.getenv("XDG_RUNTIME_DIR")}/hypr/${GLib.getenv("HYPRLAND_INSTANCE_SIGNATURE")}/.socket.sock`

export function query(cmd: string): string {
  const client = new Gio.SocketClient()
  const conn = client.connect(new Gio.UnixSocketAddress({ path }), null)
  const out = conn.get_output_stream()
  out.write_all(new TextEncoder().encode(cmd), null)
  const inp = new Gio.DataInputStream({ base_stream: conn.get_input_stream() })
  const decoder = new TextDecoder()
  let s = ""
  for (;;) {
    const bytes = inp.read_bytes(4096, null)
    if (bytes.get_size() === 0) break
    s += decoder.decode(bytes.get_data() ?? new Uint8Array(), { stream: true })
  }
  conn.close(null)
  return s + decoder.decode()
}

Gio._promisify(Gio.SocketClient.prototype, "connect_async", "connect_finish")
Gio._promisify(Gio.OutputStream.prototype, "write_all_async", "write_all_finish")
Gio._promisify(Gio.InputStream.prototype, "read_bytes_async", "read_bytes_finish")

/** `query` off the main loop: a stalled Hyprland rejects after `ms` instead of freezing the shell. */
export async function queryAsync(cmd: string, ms = 1500): Promise<string> {
  const cancel = new Gio.Cancellable()
  let fired = false
  const timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, ms, () => { fired = true; cancel.cancel(); return GLib.SOURCE_REMOVE })
  const decoder = new TextDecoder()
  let conn: Gio.SocketConnection | null = null
  try {
    conn = (await new Gio.SocketClient().connect_async(new Gio.UnixSocketAddress({ path }), cancel)) as Gio.SocketConnection
    await conn.get_output_stream().write_all_async(new TextEncoder().encode(cmd), GLib.PRIORITY_DEFAULT, cancel)
    const inp = conn.get_input_stream()
    let s = ""
    for (;;) {
      const bytes = (await inp.read_bytes_async(4096, GLib.PRIORITY_DEFAULT, cancel)) as GLib.Bytes
      if (bytes.get_size() === 0) break
      s += decoder.decode(bytes.get_data()!, { stream: true })
    }
    return s + decoder.decode()
  } finally {
    if (!fired) GLib.source_remove(timer)
    try { conn?.close(null) } catch { /* already gone */ }
  }
}
