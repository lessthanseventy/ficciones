// The pure half of surfaces/Notifications.tsx: identical notices folded into one group.

export type NoticeLike = { id: number; appName: string | null; summary: string | null; body: string | null | undefined }

/** Identical notices folded into one: the newest is the head, `ids` are every member. */
export type NoticeGroup<N extends NoticeLike> = { key: string; head: N; count: number; ids: number[] }

export const stripMarkup = (s: string | null | undefined) => (s ?? "").replace(/<[^>]+>/g, "").trim()

/** Fold a newest-first list into groups; a group sits where its newest member sat. */
export function groupNotices<N extends NoticeLike>(ns: N[]): NoticeGroup<N>[] {
  const out: NoticeGroup<N>[] = []
  const byKey = new Map<string, NoticeGroup<N>>()
  for (const n of ns) {
    const key = `${n.appName} ${n.summary} ${stripMarkup(n.body)}`
    const g = byKey.get(key)
    if (g) { g.count++; g.ids.push(n.id) }
    else { const ng = { key, head: n, count: 1, ids: [n.id] }; byKey.set(key, ng); out.push(ng) }
  }
  return out
}
