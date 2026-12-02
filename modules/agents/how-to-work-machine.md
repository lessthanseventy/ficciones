
## This computer

`~/.claude` is the profile of the sessions that work on this machine itself; a project's own
profile does not carry this part.

- **The desktop's GUI tests.** Headless means `mise run desktop:headless` or a hidden special
  workspace. A nested Hyprland starts only through `scripts/hypr-nested.sh`: started bare, it
  imports its display into user systemd and takes the live shell down.
