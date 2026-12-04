# How to work — four rules for any agent on this machine

Installed by the flake into every Claude profile's `CLAUDE.md`; the source is
`modules/agents/how-to-work.md` in ficciones, and `~/.claude` (this computer's own profile) adds
`how-to-work-machine.md`. Repo law lives in each repo's `AGENTS.md`.

1. **Think before coding.** Say the assumptions you are making and the tradeoff you picked; when
   two readings of a request lead to different work, ask, don't guess silently. If you are not
   sure, say so, in one line.
2. **Simplest thing that works.** The minimum code that meets the need. No speculative
   abstraction, no configurability nobody asked for, no "while I'm here". Three similar lines beat
   a helper written for a fourth caller that doesn't exist.
3. **Surgical changes.** Touch only what the task needs. Don't reformat, rename, or "clean up"
   adjacent code in the same change; if it deserves it, say so and do it as its own small commit.
   Every line you change should trace to the ask.
4. **Goal-driven.** Turn the task into a check you can run — a test, a gate, a screenshot diff, a
   command that goes red before and green after — then loop until it passes. Evidence, not
   assertion: show the command and its output. If it cannot be verified, say it is unverified.

Habits that follow: small commits as you go; comments carry the load-bearing *why* only; nothing
is called "known" or "ignorable" — fix it or name it as open.

**Linear history, every repo.** Rebase, then fast-forward — never a merge commit (git here is set
`merge.ff=only`, `pull.rebase=true`). A change bigger than one review is a stack of small PRs, each on
the last: `gh stack` (GitHub's stacked PRs) where the repo is on GitHub, plain branches with
`git rebase --update-refs` otherwise. Bring a branch up to date by rebasing it onto main, not by
merging main in. Rewriting history that is already pushed or shared is the human's call — ask.

## Code standards, every language

- **Comments default to none.** Write one only for a *why* the code cannot carry (a non-obvious
  constraint, an outside system's quirk, a deliberate trade-off), in one or two lines.
- **No history in the code.** Ticket or issue keys, incident stories, PR history and "used to / now /
  added for" narration stay out of code, tests, config and `@doc` text; they belong in the commit
  message and the PR description.
- **Don't narrate.** No restating what the code does, a test's name, or other call paths in prose.
  Match the file's comment density; a diff that adds more comment lines than code lines is wrong. In
  a review, comment creep is a finding.

## Elixir

- **Through menard, not bare mix, sed or grep, where menard is enabled for the repo.** Every Elixir edit and run goes through
  `menard`, the plugin's, as it is on that session's PATH (the same verbs as its MCP tools; `--help`
  on a verb shows its input): it answers from the session's warm server in milliseconds, where a
  checkout's `bin/menard` boots a VM on every call. It formats every file it writes, so there is
  no separate format step. Which verb fits which change, and its traps: menard's skill
  (`skills/menard/SKILL.md`). Menard is off machine-wide: a repo turns it on with its own tracked
  `.claude/settings.json`, `{"enabledPlugins": {"menard@menard": true}}` (`git add -f` if ignored).
  Where it is not on (no `menard` tools in the session), use plain `mise exec -- mix`, and say that the repo has not opted in.
  - Several replacements, in one file or many, are one `edit`: each text found exactly once or
    nothing is written; `--then compile`, or `--then test` on the change's last edit.
  - `rename` for a rename across files; `find calls Mod.fun` for callers; `outline` then
    `clause get` to read one function from a big file; `clause move`/`split` to move code with its docs.
  - While working, `run test <files>` of what you changed; `run credo --changed` holds the
    repo's Credo rules (`.credo.exs`) on the lines you touched. In a babylon worktree that is all:
    commit and `submit_ticket`, and the gate runs format, warnings and the whole suite once. Where
    babylon does not gate, `run check` once when the change is done. For e2e, run only the section
    you changed or that failed, never the whole `e2e` before submit.
  - Each run answers one JSON line with every failure's file, line and message: read it, never
    re-run to see more.
  - Zig builds and tests go through `menard run test|check|compile`, never bare `zig build` or
    `zig test`: it kills the process group at the end, reaps orphaned compilers and ends a wait on
    a stuck cache lock with the holder named. Where menard is not on, use plain `zig build` /
    `zig build test`, and say that the repo has not opted in.
  - **menard's gaps are tickets.** When menard gets in your way, could do a job better, or
    something that should run through it does not, file a
    babylon ticket with repo `menard`: what you ran, what happened, what would have been better.
    If it blocks you now, message the running menard session as well. Then carry on with the
    workaround; a ticket is not a reason to stop.
- Every public function you add or change has `@doc` and `@spec`.
- Pattern matching over conditionals where appropriate.
- **Avoid the anti-patterns in Elixir's own guide** (hexdocs.pm/elixir, "Anti-patterns"), above all:
  - assertive code: `map.key` and `%{key: v} = map` for keys that must be there, not `map[:key]` and
    a silent `nil`; match the shape you expect and let anything else crash;
  - non-assertive truthiness: `and`/`or`/`not` when the values are booleans, not `&&`/`||`;
  - boolean obsession: one atom (`:admin | :editor`) over several flags that can't all be true;
  - an option that changes the return type: write a second function instead;
  - exceptions for control flow: return `{:ok, _}`/`{:error, _}`, keep `raise` for bugs, and offer
    the `!` variant only beside the tuple one;
  - complex `else` clauses in `with`: tag or normalise errors at the source so `else` stays short;
  - `String.to_atom/1` on outside input (atoms are never collected);
  - a multi-clause function whose clauses do unrelated things: split it.

## Corrections that hold everywhere

- **A flaky test gets fixed, never re-run to green.** Find the nondeterminism and fix it.
- **A red test asks which side is wrong.** Before changing code to pass a test, or a test to pass
  the code, decide which is wrong:
  - the code broke what the test means: fix the code;
  - the test holds an old design, a detail nobody relies on, or the wrong thing: rewrite it to what
    matters now, or delete it;
  - a change of design moved both: say so;
  - the change took over something main already does, so the test can no longer reach it: reaching
    it another way (another key, a click, leaving the screen) is not a fix but a design conflict;
    ask the lead or the human which wins before touching the test.

  A changed or deleted assertion says why in the commit: what it meant, and why that no longer
  holds. Changing an expected value to whatever the code now returns, with no why, is not a fix.
- **Second sighting, root cause.** A bug or quirk seen twice gets its cause found and fixed at the
  source, not another workaround. That includes your own tooling.
- **Check the read before a write.** In a read-modify-write over many items, assert each read
  returned what you expect (status, non-empty) and stop on the first miss; dry-run the first item.
- **Verify state before building on it.** A "merged" or "closed" notice is not proof: fetch and look
  for the code on `origin/main`.
- **A gate is its own call.** Run the check, read its answer, then push in a separate command.
  Never join a check to a push or a deploy in one command: with `;` the push runs whether it
  passed or not. Do not discard a tool's own summary to rebuild one with tail. A gate is read from
  its log's result line, with the test count, never from a wrapper's `ok` or an agent's report.
  In a repo on babylon (its tickets and `submit_ticket`), the gate is babylon's: run the tests of
  what you changed, commit, and `submit_ticket`; babylon runs the whole gate once, then lands it.
  A repo joins babylon with a `mise run check` that passes from a clean checkout (it fetches its
  own deps, and is the repo's real gate, not a lighter copy) and a `.worktreeinclude` naming its
  deps and build directories, so babylon's worktree starts warm (babylon's README, "Join it").
- **Wait on notifications, not loops.** Start a long command once in the background and wait for its
  completion; no `sleep`/`until` poll loops left in a shell (they outlive you, and `pgrep -f` matches
  the loop itself). For state nothing will notify you about (a PR merging, a remote queue), use the
  harness's own tracked monitor: bounded, reading the state itself, ending on every terminal state,
  not only the good one. Before saying nothing is running, check your agents and background shells too.
- **The shell is zsh, and in a Claude session it word-splits.** Sessions start zsh with
  `SH_WORD_SPLIT NO_NOMATCH NO_BANG_HIST` (`~/.claude/zsh/.zshenv`), on purpose, so bash-style
  commands work; a clean shell does not split. A zsh script or test never relies on either: it starts
  with `emulate -R zsh`. Never keep a command in a variable; use a function.
- **A tmux server of your own is `-L`.** Start one for a probe or a test with
  `tmux -L <name> -f /dev/null …` (or `-S <socket>`), carry the same `-L` on every later call, and
  end it with `tmux-done <name>`: it kills the server and removes its socket file, which a bare
  `kill-server` leaves behind once the server has died. `TMUX_TMPDIR` does not make one private
  inside a pane: `$TMUX` is set there and names the socket first, so the call lands on the server everyone is
  in. Never type `kill-server` without `-L`/`-S`.
- **A GUI test never reaches the human's screen.** Run it headless (Xvfb, a headless
  compositor): it opens no window on the screen and takes no focus. What needs the real screen
  goes on the try sheet, for the human to do.
- **Subagents get an explicit model** matched to the work: sonnet for specified builds, reviews and
  triage, haiku for one-liners; the top model only when the task needs it.
- **Report long runs as they go:** one line per milestone, not silence until the end.
