# Trying a checkout

`mise run try`, in any checkout of ficciones (a worktree too), builds that checkout's desktop into a
throwaway NixOS guest and opens it in a window. Close the window and the guest, its disk and its
state are gone; the next try starts from nothing. It is the project's run command, so
`babylon run Ficciones` starts it. With no terminal it says what it is doing in notices: one when the
build starts, one if the build fails or the guest dies at once (naming the log, which is kept).

Why a VM and not `desktop:look`: `desktop:look` runs the *installed* shell in a nested session.
The guest runs the checkout's own home-manager activation, user units and session start, which is
what a bad `home:switch` breaks.

## Using the window

- QEMU grabs the keyboard when the pointer is over the window, so Super and the other binds go to
  the guest. **Ctrl+Alt+G** hands the keyboard back to the host; the window's title says so.
- The title names the checkout and its branch, so two guests can be told apart. One checkout has
  one guest: a second `mise run try` there says it is already up.
- Login is automatic. The account is `andrew`, password `andrew`.

## How long it takes

- A first build fetches the guest's small derivations once, about a minute (64 s measured). The
  desktop's big derivations are the ones `home:switch` already built.
- A warm start: the bar is up about 25 to 30 s after QEMU starts.
- `mise run try:test` end to end on the E-cores (2026-12-02): 86 s with the guest's build, then
  79 s and 52 s warm; one `mise run check:try` took 89 s. The gate keeps `check:try` while it stays
  under 90 s; past that it goes back to on demand.

## For a session

`mise run try:test` boots the guest headless, waits for the shell's bar, checks that no unit failed
and that the terminal, lock, sound, network, plugins and theme work, that arena shows a ticket from
the board's copy and leaves the host's database untouched, copies a picture out and stops the guest.
The gate runs it as `check:try`, and prints `SKIPPED` on a host with no `/dev/kvm`. A session never
opens the window. `try:ssh -- CMD` runs a command in a running guest; `try:status` says whether one is up;
`try:down` removes it.

While the window is open, the guest's babylon answers on the host at `try-babylon.localhost`, through a
socket the web proxy reads (`$XDG_RUNTIME_DIR/web/try-babylon.sock`); closing the window or `try:down`
removes the socket, and the name answers 502.

## What is real

| | |
|---|---|
| Real, from the checkout | every home-manager module of `personalbox`: Hyprland with its patches and plugins, `hyprland.lua`, the shell, the theme and every palette, fonts, tmux, kitty, the apps in `home.packages`, the user units, home-manager's activation; started as on Arch by `launch_hyprland.sh` |
| Stood in by NixOS's own | ghostty, hyprlock with PAM, pipewire and wireplumber, NetworkManager, polkit, upower, the GTK and icon themes; greetd's initial session in place of ly (a `user` class session, so it can lock) |
| Faked | the monitor (one virtual 1920x1200), sound (a null sink), the network (QEMU's), the account, secrets (none: no ollama key, calendar or dbx connections), Claude (a stub that starts nothing), the board (a copy of the live database; the guest never writes the host's) |
| As installed on the host, not from a checkout | arena and babylon: the binaries the last landing installed |
| Absent | battery, Bluetooth, brightness, the NVIDIA card, floorp, Funes, easyeffects' device presets, keyd, the nvim config |

Open: the shell logs `json_node_get_string` and `astal_hyprland_get_client` assertions at start, and
`.zshrc` errors on the absent oh-my-zsh and `navi`.
