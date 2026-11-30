// The pure half of lib/disk.ts: `df` as the mounts worth showing.

export type Mount = { target: string; fstype: string; size: number; used: number; frac: number }

/** `df -B1 --output=target,fstype,size,used` as at most eight mounts, the shortest paths first. */
export function parseDf(out: string): Mount[] {
  const seen = new Set<string>()
  return out.trim().split("\n").slice(1).map((l) => {
    const [target, fstype, size, used] = l.trim().split(/\s+/)
    return { target, fstype, size: Number(size), used: Number(used), frac: Number(size) > 0 ? Number(used) / Number(size) : 0 }
  })
    // btrfs subvolumes share one device: the first mount of a (size,used) pair speaks for all
    .filter((m) => m.size > 0 && !seen.has(`${m.size}:${m.used}:${m.fstype}`) && seen.add(`${m.size}:${m.used}:${m.fstype}`))
    .filter((m) => !m.target.startsWith("/nix/store") && !m.target.startsWith("/run/"))
    .sort((a, b) => a.target.length - b.target.length)
    .slice(0, 8)
}
