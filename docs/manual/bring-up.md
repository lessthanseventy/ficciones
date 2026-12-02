# Bringing up a new machine

What a fresh box needs that the flake cannot do for it, in order. Everything else is declared:
the profile, the backups file (`~/.config/babylon/backups`), the menard plugin (`stack:clone`
runs its `install:claude`), and babylon's tmux sessions `orchestrator` and `plans`, which it
starts itself when they are missing.

1. Clone ficciones and bring up the profile and the stack, as the README's "Bringing it up"
   says: `home:switch`, `stack:clone`, `home:switch` again.
2. Clone the board's backup where the backups file points:
   `gh repo clone babylon-board ~/.local/share/babylon/backup`. It is private, so `gh auth login`
   first.
3. Open each repo babylon lands in Claude Code once (`cd ~/projects/<repo> && claude`) and accept
   "trust this folder": ficciones, arena, babylon, menard and any other. A session babylon starts
   in a folder never trusted waits on that prompt and never claims; trusting is yours, so nothing
   writes it for you.
4. `babylon restore ~/.local/share/babylon/backup/babylon.sql` brings the tickets, journal and asks
   back.

`BABYLON_OFFER` (`modules/agents/babylon.nix`) names the repos whose landings wait on their local
`main` for `babylon push`: arena, babylon, ficciones, menard, excessibility, asterion and tlon. Every other repo pushes to origin on landing.
