/** A reply read in chunks, decoded once: a multi-byte character split across two reads stays whole. gjs's TextDecoder has no `stream` option. */
export function decodeChunks(chunks: Uint8Array[]): string {
  const all = new Uint8Array(chunks.reduce((n, c) => n + c.length, 0))
  let at = 0
  for (const c of chunks) { all.set(c, at); at += c.length }
  return new TextDecoder().decode(all)
}
