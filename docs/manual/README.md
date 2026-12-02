# The ficciones manual

How to drive this machine, today: one page per thing you would look up, and nothing here that
could drift — every list that has a source
is **generated from it** by `mise run manual:gen` and checked by `mise run manual:check`
(all but tasks.md, which is git-ignored and never checked; a mise gate, not a flake check — the keys page reads `hyprland.lua` out of the working tree). Hand-written pages are short and say
*why*; the generated ones say *what*.

| Page | What it answers | Source |
|---|---|---|
| [keys.md](keys.md) | every keybinding, by group | generated — the `bind(...)` lines of `modules/desktop/hypr/hyprland.lua` (hyprctl binds -j only knows them as `__lua`) |
| tasks.md | every verb (`mise run …`), by group | generated, git-ignored — `mise tasks ls --json`; `mise run manual:gen` writes it |
| [palette.md](palette.md) | the roles, the four palettes, the law | generated — `render.nix` |
| [surfaces.md](surfaces.md) | the surfaces and which one does what | hand |
| [update.md](update.md) | how a change reaches the running machine | hand |
| [bring-up.md](bring-up.md) | what a new machine needs by hand, in order | hand |
| [try.md](try.md) | how to try a checkout in a throwaway VM, and what the VM fakes | hand |
| [sandbox.md](sandbox.md) | how to run a directory in a clean, closed throwaway guest and read the results | hand |

Where to look when a page here is not enough: `docs/what-it-is.md`
(the design), `AGENTS.md` (the loop), `modules/*/AGENTS.md` (per module).
