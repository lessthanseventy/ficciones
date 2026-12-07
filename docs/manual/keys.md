# Keys

Generated from `modules/desktop/hypr/hyprland.lua` by `mise run manual:gen` — edit THAT, never this file.
135 binds. `SUPER` is the main modifier. The shell draws the live sheet too (`astal-shell toggle cheatsheet`, bound under launch).

## launch

| keys | does |
|---|---|
| `SUPER+Return` | terminal |
| `SUPER+CTRL+Return` | tmux sessions as a strip; kitty draws sized text |
| `SUPER+SHIFT+Return` | arena forward, on what needs you |
| `SUPER+E` | files |
| `SUPER+W` | browser |
| `SUPER+X` | editor |
| `CTRL+SUPER+V` | audio mixer |
| `CTRL+SHIFT+Escape` | btop |
| `XF86Tools` | `pkill -x wlr-which-key || wlr-which-key` |
| `CTRL+SUPER+Slash` | open this config |
| `ALT+SUPER+C` | pick a palette colour by name |
| `CTRL+SUPER+M` | play the stream on the clipboard |
| `CTRL+ALT+L` | lock |
| `CTRL+SHIFT+ALT+SUPER+Delete` | power off |

## shell

| keys | does |
|---|---|
| `F12` | drop-down terminal |
| `SUPER+Space` | launcher |
| `SUPER+I` | calendar drawer |
| `SUPER+SHIFT+I` | calendar drawer |
| `SUPER+N` | Funes's home |
| `SUPER+C` | deck: log · media · timer |
| `SUPER+U` | orchestrator card: what needs you, tell it |
| `SUPER+SHIFT+U` | tell the house |
| `SUPER+M` | Funes's home, chat focused |
| `SUPER+SHIFT+B` | this is wrong: the screen and a sentence, filed as a want |
| `SUPER+B` | calendar |
| `ALT+Space` | launcher |
| `SUPER+V` | clipboard history |
| `SUPER+Slash` | launcher |
| `SUPER+SHIFT+Slash` | this sheet |
| `SUPER+SHIFT+C` | crt scanlines |
| `SUPER+SHIFT+Z` | backdrop: next mode |
| `SUPER+SHIFT+P` | light / dark |
| `SUPER+SHIFT+T` | glass |
| `SUPER+SHIFT+W` | weather |
| `SUPER+D` | dashboard |
| `SUPER+Y` | the bar and rail popovers, one after another |
| `SUPER+comma` | settings |
| `CTRL+SUPER+R` | restart the shell |

## focus

| keys | does |
|---|---|
| `SUPER+H` | focus left |
| `SUPER+L` | focus right |
| `SUPER+Left` | focus left |
| `SUPER+Right` | focus right |
| `CTRL+SUPER+H` | focus the left monitor |
| `CTRL+SUPER+L` | focus the right monitor |
| `ALT+Tab` | the window you came from |

## move & size

| keys | does |
|---|---|
| `SUPER+SHIFT+H` | move window left |
| `SUPER+SHIFT+L` | move window right |
| `SUPER+SHIFT+Left` | move window left |
| `SUPER+SHIFT+Right` | move window right |
| `SUPER+SHIFT+Up` | move window up |
| `SUPER+SHIFT+Down` | move window down |
| `CTRL+SUPER+SHIFT+H` | column to the left monitor |
| `CTRL+SUPER+SHIFT+L` | column to the right monitor |
| `CTRL+SUPER+SHIFT+O` | window to the other screen |
| `CTRL+SUPER+P` | pin as sidecar |
| `SUPER+Semicolon` | column narrower |
| `SUPER+Apostrophe` | column wider |
| `SUPER+Minus` | column narrower |
| `SUPER+Equal` | column wider |
| `SUPER+SHIFT+Semicolon` | window shorter |
| `SUPER+SHIFT+Apostrophe` | window taller |
| `SUPER+SHIFT+Minus` | window shorter |
| `SUPER+SHIFT+Equal` | window taller |
| `SUPER+R` | column: next preset width |
| `SUPER+SHIFT+R` | column: previous preset width |

## layout

| keys | does |
|---|---|
| `SUPER+Up` | focus up in the column |
| `SUPER+Down` | focus down in the column |
| `SUPER+bracketleft` | scroll one column left |
| `SUPER+bracketright` | scroll one column right |
| `CTRL+SUPER+J` | focus down in the column |
| `CTRL+SUPER+K` | focus up in the column |
| `ALT+SUPER+H` | swap column left |
| `ALT+SUPER+L` | swap column right |
| `SUPER+F` | fit the active column |
| `CTRL+SUPER+C` | centre the column |
| `SUPER+SHIFT+comma` | stack / unstack toward the left |
| `SUPER+SHIFT+period` | stack / unstack toward the right |
| `CTRL+SUPER+comma` | pull the next window into the column |
| `CTRL+SUPER+period` | window into its own column |
| `SUPER+A` | fit: expand |
| `SUPER+SHIFT+A` | fit all columns |
| `SUPER+T` | fit the visible columns |
| `SUPER+G` | bring the column into view |

## workspaces

| keys | does |
|---|---|
| `SUPER+J` | next workspace |
| `SUPER+K` | previous workspace |
| `SUPER+SHIFT+J` | window to next workspace |
| `SUPER+SHIFT+K` | window to previous workspace |
| `CTRL+SUPER+SHIFT+J` | follow the window to next workspace |
| `CTRL+SUPER+SHIFT+K` | follow the window to previous workspace |
| `SUPER+key` | workspace 1–10 |
| `SUPER+SHIFT+key` | window to workspace 1–10 |
| `CTRL+SUPER+SHIFT+key` | follow the window to workspace 1–10 |
| `SUPER+Page_Up` | previous workspace |
| `SUPER+Page_Down` | next workspace |
| `SUPER+SHIFT+Page_Up` | window to previous workspace |
| `SUPER+SHIFT+Page_Down` | window to next workspace |
| `SUPER+mouse_down` | next workspace |
| `SUPER+mouse_up` | previous workspace |
| `SUPER+SHIFT+mouse_down` | window to next workspace |
| `SUPER+SHIFT+mouse_up` | window to previous workspace |
| `SUPER+Tab` | the workspace you came from |

## window

| keys | does |
|---|---|
| `SUPER+Q` | close |
| `ALT+F4` | close |
| `CTRL+SUPER+SHIFT+Q` | kill |
| `ALT+SUPER+F` | tell the app it is fullscreen, keep it tiled |
| `ALT+SUPER+Space` | float / tile |
| `SUPER+SHIFT+V` | float / tile |
| `SUPER+SHIFT+F` | fullscreen |

## capture

| keys | does |
|---|---|
| `SUPER+SHIFT+S` | screenshot: region, then annotate |
| `CTRL+SUPER+S` | screenshot: the same region again, annotate |
| `SUPER+SHIFT+CTRL+S` | screenshot: monitor |
| `ALT+Print` | screenshot: window |
| `Print` | screenshot: monitor |
| `CTRL+Print` | screenshot: region |
| `SHIFT+Print` | record the monitor |
| `CTRL+SHIFT+Print` | stop recording |
| `SUPER+P` | colour picker |
| `ALT+SUPER+P` | colour picker, as rgb |
| `SUPER+SHIFT+X` | read the text in a region to the clipboard |

## media

| keys | does |
|---|---|
| `XF86AudioRaiseVolume` | volume up |
| `XF86AudioLowerVolume` | volume down |
| `XF86AudioMute` | mute |
| `XF86AudioMicMute` | mute the microphone |
| `SUPER+SHIFT+M` | mute |
| `ALT+SUPER+M` | mute the microphone |
| `XF86MonBrightnessUp` | brightness up |
| `XF86MonBrightnessDown` | brightness down |
| `XF86AudioPlay` | play / pause |
| `XF86AudioPause` | play / pause |
| `XF86AudioNext` | next track |
| `XF86AudioPrev` | previous track |

## mouse

| keys | does |
|---|---|
| `SUPER+mouse:272` | drag the window |
| `SUPER+mouse:273` | resize the window |

## other

| keys | does |
|---|---|
| `SUPER+O` | overview |
| `CTRL+ALT+Delete` | leave Hyprland |

