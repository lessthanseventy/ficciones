// Another repo's golden file, by path: $HOME/projects/<repo> first (where the gate's work copy has no neighbour), else a checkout beside this one; null, with a notice, when neither is there.
import { existsSync, readFileSync } from "node:fs"
import { dirname, join } from "node:path"

export function golden(repo, rel) {
  const home = join(process.env.HOME ?? "", "projects", repo, rel)
  if (existsSync(home)) return readFileSync(home, "utf8")
  for (let dir = import.meta.dirname; dirname(dir) !== dir; dir = dirname(dir)) {
    const file = join(dir, repo, rel)
    if (existsSync(file)) return readFileSync(file, "utf8")
  }
  console.log(`# SKIPPED: no ${repo} checkout in ~/projects or beside this one, so ${rel} was not read`)
  return null
}
