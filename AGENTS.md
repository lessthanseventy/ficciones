# ficciones — boundaries for a session at the repo root

This repository is one person's whole machine: an installer, dotfiles, a desktop, and the agent wiring,
as Nix-shaped modules under `modules/`. It is named *ficciones* after the Borges collection: the machine
holds the stories. The apps it runs are their own repos, pinned here by path — **menard**
(`~/projects/menard`, with its own `AGENTS.md` and loop). Read `docs/what-it-is.md` before
reshaping anything here — what the machine is and how its four repos fit.

## The dev loop — one shared API

The human and any agent drive this repo through the **same mise tasks** (`mise tasks` lists them) — one
control loop, not two, and no second way to run anything:

- `mise run check` — the repo's gate, which babylon runs once at `submit_ticket`: every `check:*` task, the manual's drift check and the flake (its `depends` in `tasks/repo.toml` is the list). While working, run only the tests of what you changed; do not run it yourself.
- `mise run flake:check` — the machine-level Nix gate.
- `mise run home:switch` — install/update this machine into the user profile via home-manager. The shell and funes stay on the old build (`X-SwitchMethod=keep-old`) and move on idle (hypridle → `ficciones-restart-pending idle`), or at once with `mise run home:switch:now`.
- `mise run machine:update` — apply the checkout to the live machine: home:switch, then move the shell and funes to it now (the one update verb).
- `mise run install` — what babylon runs after a landing: home:switch, then one `babylon: restart UNIT` line per unit the switch left on the old build (none when none), so a landing leaves the shell and funes where they are until idle and the restart shows on the board as a needs-you item.

Elixir and menard's verbs live in menard (`cd ~/projects/menard && mise tasks`).

mise owns dev runtimes; Nix owns packaging and the system. **If a command belongs in the loop, it becomes
a task in `tasks/<group>.toml` (mise.toml includes them)** — never a prose instruction that drifts out of sync with what actually runs.

### Look at and drive the whole desktop

`mise run desktop:look -- up` starts a private copy of the desktop: Hyprland on headless outputs, the
shell, a terminal running arena and a babylon of its own on a COPY of the live database (own node name,
cookie and port; nothing offered to push, a `claude` that starts nothing). Then `shot OUT.png [--window RE]`
(a `.json` of windows and layers beside it), `keys super+m ctrl+Return text:hi` (real key events, so binds
fire; `--then-wait STR` returns once STR is on screen, so the next call's keys reach a menu that is open), `click X Y`, `wait-for window:RE|layer:RE|text:S|role:R [--timeout S]`, `frames OUT.png --every 100ms
--for 2s` (a strip for you, a `.gif` for the human), `tree`, `down`. Coordinates are the picture's pixels.
Hyprland needs a host with xdg_wm_base 6, so it nests in the live compositor on its hidden
`special:agents` window; nothing is shown or focused. Prove it with `mise run desktop:look:test`.

### Try a checkout — the VM

`mise run try` builds the checkout it is run in (a worktree included) into a throwaway NixOS guest and
opens its desktop in a window; the guest and its state are gone when the window closes. It is the
project's run command (`babylon run Ficciones`). `desktop:look` stays the quick look at the
*installed* desktop; this boots the checkout's own. A session proves a change in the guest with
`mise run try:test` (headless: up, checks, a picture, down, in one call) and never opens the window.
What is real in the guest and what is stood in: `docs/manual/try.md`.

### Run something where nothing of this machine is installed — the sandbox guest

`mise run sandbox -- DIR [--otp 27|28|29] [--mem 2G]` runs DIR's `run.sh` in a throwaway headless guest with
no network but hex.pm and returns stdout, exit codes, timings and OOM lines; `sandbox:test` proves it.
`docs/manual/sandbox.md`.

### Run once, read the log — never re-run to see more

Tests, the gate and compiles of Elixir and Zig go through `menard run test|check|compile`, which
answers once with every failure. Any other command whose output you'll inspect — `nix`, a mise
task, a `scratchpad` script — goes through **`mise run cap -- <cmd>`**. It runs the command
**once**, captures all output to a log under `.logs/`, and prints a lean summary: the exit code,
a test/build-summary line, failure lines on a non-zero exit, and a short tail — plus the exact
`tail`/`grep` to read more **from the saved log**. It runs in the directory you call it from; in
another repo, call `scripts/cap.sh` by path.

The rule this enforces: **do not re-run a command with an escalating `grep … | tail -N` to see
more of its output.** The full output is already on disk — `grep`/`tail` the log. Re-running
burns tokens, re-streams noise into context, and risks a slightly-different invocation each time.
Catching yourself about to run the same command a second time with a different filter is the
signal to read the log, not repeat the call — the same escape hatch any SWE reaches for when a
loop starts repeating itself.

`cap` prints a distilled **signal** view (results, errors, warnings, counts) and drops the
install/compile/debug noise; a green suite collapses to a couple of lines. Knobs when you need
them: `CAP_TAIL=all` (the whole log inline, once), `CAP_TAIL=<n>`, `CAP_SIGNAL=<n>`,
`CAP_WIDTH=<n>`. `mise run cap:clean` sweeps the logs (they self-cap at 40 anyway). A hook
(`scripts/cap-no-pipe.sh`) refuses `cap` piped into a filter: it already captures stderr and clips
long lines.

### Let the watcher run the tests — don't spend a turn doing it by hand

When you're iterating on a change, **register a watcher instead of re-running tests yourself**:

- `mise run watch -- <cmd>` — watch-and-run anything, any scope
  (one test file, a folder, the whole suite). New test files under a watched dir are picked up.

Run it **in the background** (this harness: `Bash` with `run_in_background` — you're re-invoked
with the result when the suite settles). Then just edit: you're pinged **red/green
automatically**, and you only spend a turn when something actually breaks. Kill the watcher when
the change is done. This is the intended inner loop here — not "edit, then manually run tests,
then read 1800 lines," every time.

## How to work — the four rules

Every agent on this machine, in any repo, works by the four rules in `modules/agents/how-to-work.md`:
think before coding (state assumptions, ask when readings diverge), the simplest thing that works,
surgical changes, and goal-driven execution against a check you can run. The flake installs that file,
with `how-to-work-machine.md` after it, as `~/.claude/CLAUDE.md`, so it is already in your context; this section
exists so a reader of the repo knows where the law comes from and edits the one source.

The Project's design rules: `docs/principles.md` — every design and build in the shop is held to them.

## The rules most likely to be broken by accident

- **`nix` runs from the agent tools now** (Arch's nix, not Determinate — see the Nix machine-truth
  memory). So `nix flake check`, `nix eval`, and `nix build .#astal-shell` are fair to run and verify directly.
  What stays the human's are the **system-mutating** commands — `home-manager switch` —
  because building the machine is a change the human owns. A claim that a build
  works without having run it is the one thing this repo cannot afford.
- **A module is born when it has content.** Do not create empty placeholder directories to imply a
  structure that does not exist yet. The tree should not lie about what is built.
- **An `AGENTS.md` is born the same way a comment is — when a scope needs context its parent doesn't
  give.** Root holds repo-wide invariants; a module or subapp gets its own when it has distinct law, a
  distinct dev loop, or gotchas that bite (`modules/desktop/shell`). Don't add one per
  folder by reflex — `lib/schemas/`, `test/`, etc. earn a file only once they accumulate a rule a
  weaker model keeps getting wrong; until then that guidance lives in the module's file. Keep every one
  terse and actionable to the same standard as comments: orientation, the exact commands, the law, the
  gotchas, a pointer to the one deeper doc — no lore. Skeleton: **what it is → Law → dev loop → Verify.**
  `find . -name AGENTS.md` lists them; a copy of that list here only ever goes stale, and had.
- **Keep docs in sync with the code, in the same commit.** A change that makes a module's `AGENTS.md`
  or a load-bearing comment stale updates it in that change — stale guidance is worse than none,
  because a weaker model trusts it. Nothing mechanical can catch this (staleness is semantic, invisible
  to compile/tests), so it's on you. (The `programs.rbw` comment that survived the rbw→agenix switch
  still describing the old design is the incident this comes from.)
- **Nix on Arch, not NixOS.** The laptop stays a minimal Arch base with the flake (home-manager)
  above it; there is no NixOS host. The `mise run try` guest is a NixOS stand-in for that Arch base
  and nothing installs it. What needs root on Arch is a `machine (sudo)` task. Do not propose
  replacing the OS.
- **Sandboxed Bash — phantom dotfiles and unreachable localhost are the sandbox, not the repo.**
  Claude Code's sandbox wraps each Bash call. Two symptoms follow, and neither is a bug to chase:
  - *Phantom untracked dotfiles.* The wrapper bind-mounts over shell-rc / `.gitconfig` / editor paths,
    so `git status` **run inside a bash call** reports `.bashrc`, `.zshrc`, `.gitconfig`, `.env`,
    `.mcp.json`, `.idea`, `.vscode`, … as untracked at the repo root. The tell: `ls -la` shows them
    0-byte `-r--r--r--` (or `crw-rw-rw- 1,3`, a `/dev/null` char device). They don't exist on disk.
    Never `git add`/`rm` them or try to "clean them up".
  - *`127.0.0.1` is not the host's loopback.* bash runs under `bwrap --unshare-net` in a private netns,
    so `curl 127.0.0.1:4041`, `ss -tlnp`, and `systemctl --user` can never see the server channel —
    **regardless of whether it is up.** `allowLocalBinding` only permits binding *within* that netns.
    External traffic escapes via a socat→unix-socket proxy, but that proxy refuses loopback targets
    with a `403`, so there is no route. Do not conclude "server is down" from a bash probe; a bash
    probe cannot answer the question. **server MCP tools still work** — the harness makes those calls
    from its own process, outside bubblewrap — so use them, or ask the human to check from the host.

  To get true git state or real host network, run the command outside the sandbox.
- **Secrets: agenix for the machine, rbw for you.** A secret a non-interactive process needs — a
  service, a spawned pane (e.g. `OLLAMA_API_KEY`) — lives age-encrypted in
  `secrets/*.age` (agenix), decrypted at `home:switch` to `$XDG_RUNTIME_DIR/agenix/<name>` with *no*
  runtime unlock. Human/interactive passwords live in Bitwarden via `rbw`. Never a plaintext key in the
  repo, a dotfile, or the nix store. To add a machine secret: recipient pubkey → `secrets/secrets.nix`,
  `agenix -e secrets/<name>.age`, `git add` it (nix can't see untracked files), reference it via
  `age.secrets` in `flake.nix`.

## Verify

`submit_ticket` is the gate: babylon runs `mise run check` once — every `check:*` task, the manual's drift check and `flake:check` (Nix) — then lands the ticket. Run the tests of what you changed while working.
The pre-commit hook also refuses a commit that touches the manual's sources while the manual drifts.
`mise run check:names` (first in it) checks that every mise task a guide, script or `flake.nix` names
exists — a rename that
strands a reference fails here instead of at 2am. A claim that something works is backed by the
command that proved it — and the agent and human run the *same* `mise` tasks, so "it works" means the
shared task passed, not two private ones.
A check whose tool is missing prints `SKIPPED …` and fails; `CHECK_ALLOW_SKIP=1` lets it pass, for a box that cannot have the tool.
