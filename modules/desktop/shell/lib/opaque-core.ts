// The pure half of lib/opaque.ts: which windows look like they are playing video.

export type Client = { address: string; pid: number; class: string; title: string; mapped: boolean; inhibitingIdle?: boolean; fullscreen: number }

const PLAYERS = /^(mpv|vlc|io\.github\.celluloid|com\.github\.rafostar\.Clapper|org\.gnome\.Totem|haruna|jellyfinmediaplayer|plex)/i
const VIDEO_TITLE = /youtube|cineby|netflix|plex|jellyfin|twitch|vimeo|hulu|disney|prime video|crunchyroll|watch|video|stream|episode|\bS\d+ ?E\d+\b|dropout|max\b|peacock|paramount/i

/**
 * The addresses of the windows that count as playing: one that inhibits idle, is fullscreen (1 is
 * maximised, which is not a film), is a known player, or makes sound — and a window of an app
 * with several windows makes sound only if its title is video-ish, or every window of it would count.
 */
export function playing(clients: Client[], soundPids: Set<number>): Set<string> {
  const perPid = new Map<number, number>()
  for (const c of clients) if (c.mapped) perPid.set(c.pid, (perPid.get(c.pid) ?? 0) + 1)
  const want = new Set<string>()
  for (const c of clients) {
    if (!c.mapped) continue
    const sound = soundPids.has(c.pid) && ((perPid.get(c.pid) ?? 0) === 1 || VIDEO_TITLE.test(c.title))
    if (c.inhibitingIdle || c.fullscreen >= 2 || PLAYERS.test(c.class) || sound) want.add(c.address)
  }
  return want
}
