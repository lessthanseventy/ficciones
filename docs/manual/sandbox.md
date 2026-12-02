# The clean-room guest

`mise run sandbox -- DIR` runs a directory's script in a throwaway headless NixOS guest and writes
what happened to a results directory. It is for answering "does this run on a machine that is not
mine": a reproduction, a build, anything that must not lean on this box's Hex cache, Mix home or
toolchain. It opens no window and stops the guest and deletes its disks when it ends. It is a
sibling of [the try VM](try.md), not a part of it: no desktop, no host stack, a closed network.

```
mise run sandbox -- DIR [--otp 27|28|29] [--elixir 1.18] [--mem 2G] [--cmd run.sh] [--timeout 600] [--out DIR]
```

`--cmd` is a script inside DIR (default `run.sh`), run with bash in a copy of DIR. `--mem` is the
guest's RAM (default 4G). `--otp` picks the Erlang major and takes that major's default Elixir;
`--elixir` takes a minor that nixpkgs carries for it. The results go to `--out`, by default
`.logs/sandbox/NAME-TIME` under the current directory. The exit status is the script's.

## What the guest is

- systemd, one user (`sandbox`, uid 1000) whose user manager is up with the memory controller
  delegated, so `systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 …` works and the
  kernel's kill is in the journal; Erlang and Elixir at the chosen versions, gcc, make, openssl,
  git, curl. No rebar3, no Hex, no Mix home or Hex cache: `mix local.hex --force` and
  `mix local.rebar --force` fetch them, as on a maintainer's machine.
- No swap, so a memory figure means what it says. Loopback works.
- No desktop, no clipboard, no 9p or virtiofs share (the Nix store is an image): DIR arrives as one
  read-only disk and the results leave as one tar on another.

## Network

The guest has no route out. Its one door is `10.0.2.100:3128`, a host-side proxy
(`scripts/sandbox-proxy.sh`) that tunnels an HTTP CONNECT on port 443 to `hex.pm`, `repo.hex.pm` and
`builds.hex.pm` and refuses everything else; `HTTPS_PROXY` points at it. A program that ignores the
proxy has no network. There is no DNS in the guest: names are looked up by the host's proxy, for the
three hosts. `proxy.log` in the results lists every request and whether it was allowed.

## Results

| File | What |
|---|---|
| `stdout`, `stderr` | the script's |
| `exit` , `summary.txt` | the script's exit status; wall and CPU seconds, peak resident set, peak memory of the user session, guest RAM, OOM line count |
| `steps/NAME/{cmd,stdout,stderr,exit,time}` | one directory per command a script runs as `step NAME cmd…` (the script itself is `steps/script`); `time` is `wall user sys maxrss_kB` |
| `oom.txt` | the kernel's OOM lines, empty when nothing was killed |
| `kernel.log`, `user-journal.log`, `console.log`, `proxy.log` | the guest's kernel log and the user's journal, its console, the proxy's decisions |

## What it cannot do

- nixpkgs here carries OTP 27.3, 28.5 and 29.1 only: no 25 or 26 (removed as end of life) and no 28.4.
  Anything older needs another nixpkgs pin.
- A script that hangs is killed by `--timeout`, and then no results come back, only `console.log`.
- The flake is read from git: a file of this checkout that is not added is not in the guest.

## Checking it

`mise run sandbox:test` runs a fixture (`scripts/sandbox-fixture`) that prints, exits 3, goes past a
2G cap, curls example.com and asks Hex, and checks the output, the 3, the OOM line, the refused
request, `mix hex.info jason`, the RAM and that nothing is left behind. The gate runs it as
`check:sandbox`, and prints `SKIPPED` on a host with no `/dev/kvm`. A first build fetches the guest's
derivations; a run takes about a minute.
