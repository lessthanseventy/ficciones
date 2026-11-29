import GLib from "gi://GLib?version=2.0"
import Gio from "gi://Gio?version=2.0"
import { createState } from "ags"
import { execAsync } from "ags/process"
import { parseClip, type Clip } from "./clip-core"

export const CLIP_DIR = `${GLib.get_user_cache_dir()}/astal-shell/clips`
export const [recentClips, setRecentClips] = createState<Clip[]>([])
// read when the card opens, not on a timer: the cell shows the kind as of the last look
export const newestKind = recentClips((l) => (l[0] ? (l[0].kind === "image" ? "img" : "txt") : "—"))
// a decoded clip outlives its entry in cliphist otherwise: a wiped screenshot stays on disk
function pruneClips(keep: Set<string>) {
  try {
    const dir = Gio.File.new_for_path(CLIP_DIR)
    const files = dir.enumerate_children("standard::name", Gio.FileQueryInfoFlags.NONE, null)
    for (let info = files.next_file(null); info; info = files.next_file(null)) {
      const name = info.get_name()
      if (!keep.has(name.split(".")[0])) dir.get_child(name).delete(null)
    }
  } catch (e) { console.error(e) }
}
export async function refreshClips() {
  try {
    const out = await execAsync(["sh", "-c", "cliphist list | head -n 6"])
    const clips = out.split("\n").filter(Boolean).map((l) => parseClip(l, CLIP_DIR)).filter((c): c is Clip => !!c)
    GLib.mkdir_with_parents(CLIP_DIR, 0o755)
    // decode each image once; the id is stable for the clip's life
    await Promise.all(clips.filter((c) => c.file && !GLib.file_test(c.file, GLib.FileTest.EXISTS))
      .map((c) => execAsync(["sh", "-c", 'cliphist decode "$1" > "$2"', "_", c.id, c.file!]).catch(() => {})))
    setRecentClips(clips)
    pruneClips(new Set(clips.map((c) => c.id)))
  } catch { setRecentClips([]) }
}
refreshClips()
export const copyClip = (c: Clip) => execAsync(["sh", "-c", 'cliphist decode "$1" | wl-copy', "_", c.id]).then(refreshClips).catch(console.error)
