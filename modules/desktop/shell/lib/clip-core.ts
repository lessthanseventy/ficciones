export type Clip = { id: string; kind: "text" | "image"; text: string; meta: string; file?: string }

/** One `cliphist list` line: an image clip points at its decoded file under `dir`. */
export const parseClip = (line: string, dir: string): Clip | null => {
  const [id, ...rest] = line.split("\t")
  if (!id) return null
  const raw = rest.join("\t")
  const img = raw.match(/^\[\[ binary data (\S+ \S+) (\w+) (\d+x\d+) \]\]$/)
  if (img) return { id, kind: "image", text: img[2], meta: `${img[3]} · ${img[1]}`, file: `${dir}/${id}.${img[2]}` }
  const text = raw.replace(/\s+/g, " ").trim()
  return { id, kind: "text", text, meta: `${raw.length}c` }
}
