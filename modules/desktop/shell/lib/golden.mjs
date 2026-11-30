// Another repo's golden file, by path from a checkout beside this one (worktrees included): null, with a notice, when it is not there.
import { existsSync, readFileSync } from "node:fs"
import { dirname, join } from "node:path"

export function golden(repo, rel) {
  const home = join(process.env.HOME ?? "", "projects", repo, rel)
  if (existsSync(home)) return readFileSync(home, "utf8")
  for (let dir = import.meta.dirname; dirname(dir) !== dir; dir = dirname(dir)) {
    const file = join(dir, repo, rel)
    if (existsSync(file)) return readFileSync(file, "utf8")
  }
  console.log(`# SKIPPED: no ${repo} checkout beside this one, so ${rel} was not read`)
  return null
}
