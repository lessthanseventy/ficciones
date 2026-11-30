// Filesystem usage per mount, from `df` every 30 s. Pseudo filesystems are excluded at the
// source; snapper's .snapshots and the boot/efi partitions stay (they are the ones that fill).
import { createDistinctPoll as createPoll } from "./poll"
import { execAsync } from "ags/process"
import { parseDf, type Mount } from "./disk-core"

export type { Mount }

const GB = 1073741824
export const gb = (b: number) => (b >= 100 * GB ? `${(b / GB).toFixed(0)}G` : b >= GB ? `${(b / GB).toFixed(1)}G` : `${(b / 1048576).toFixed(0)}M`)

export const mounts = createPoll<Mount[]>([], 30_000, async () => {
  try {
    const out = await execAsync(["df", "-B1", "--output=target,fstype,size,used", "-x", "tmpfs", "-x", "devtmpfs", "-x", "efivarfs", "-x", "squashfs", "-x", "overlay", "-x", "fuse.portal"])
    return parseDf(out)
  } catch {
    return []
  }
})
