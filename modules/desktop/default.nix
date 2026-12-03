# The Hyprland stack. Its config files are store files: an edit reaches the compositor at
# home:switch, which reloads Hyprland when they changed (modules/switch-reload.sh).
#
# Individual files, never the `hypr/` directory: leftovers (caelestia's scheme/, hyprpaper.conf)
# still sit there as real files, and linking the directory would push them into the tree.
{
  config,
  lib,
  pkgs,
  repo,
  strata,
  ...
}:

let
  cfg = config.ficciones.desktop;

  # sonar pings through a Linux ping socket (unprivileged under net.ipv4.ping_group_range)
  # instead of needing setuid root, which a store path cannot be
  xscreensaver = pkgs.xscreensaver.overrideAttrs (o: {
    patches = (o.patches or [ ]) ++ [ (import ../patch-hunks.nix ./patches/xscreensaver-sonar-ping-socket.patch) ];
  });

  # The old xscreensaver hacks as the desktop's background, unported: each runs on a rootful
  # Xwayland whose window windowtolayer turns into OUTPUT's background layer (the shell's backdrop
  # rotation starts and stops them, shell/lib/xscreensaver.ts). GL needs a driver the nix mesa
  # can find off NixOS, so the hack is pointed at it, as nixGL does. The hacks
  # draw in SOFTWARE (llvmpipe), niced: one GL hack on the GPU the desktop draws with hung it, and the
  # reset took Hyprland down with it.
  # `xss-host --list` names the hacks; the ones that distort a grab of the screen are left out —
  # the X server they grab from is empty, so they show black. So are the ones that die on start:
  # mapscroller (its .pl helper is not on PATH), xshadertoy (wants --program), xsublim (no -root).
  # So are the shader-heavy ones that manage about a frame a second in software (alienbeacon …
  # universeball): a core each for a slideshow.
  xssHost = pkgs.writeShellScriptBin "xss-host" ''
    hacks=${xscreensaver}/libexec/xscreensaver
    if [ "''${1:-}" = --list ]; then
      ls "$hacks" | grep -vxE 'xscreensaver-.*|webcollage.*|vidwhacker|blitspin|bumps|carousel|decayscreen|distort|flipscreen3d|gleidescope|glslideshow|jigsaw|mirrorblob|photopile|ripples|rotzoomer|slidescreen|spotlight|twang|zoom|xanalogtv|esper|glitchpeg|mapscroller.*|xshadertoy|xsublim|alienbeacon|batteredplanet|bestill|bubblecolors|downfall|fluxcore|prococean|rigrekt|skyline|universeball'
      exit 0
    fi
    # the hacks scripts/xss-measure.sh found light and GPU-free (xss-safe.tsv), which Live rotates
    if [ "''${1:-}" = --safe ]; then
      awk -F'\t' '!/^#/ && $5 == "yes" { print $1 }' ${./xss-safe.tsv}
      exit 0
    fi
    export __EGL_VENDOR_LIBRARY_FILENAMES=${pkgs.mesa}/share/glvnd/egl_vendor.d/50_mesa.json
    export __GLX_VENDOR_LIBRARY_NAME=mesa LIBGL_DRIVERS_PATH=${pkgs.mesa}/lib/dri
    export GBM_BACKENDS_PATH=${pkgs.mesa}/lib/gbm LD_LIBRARY_PATH=${pkgs.mesa}/lib
    # Each frame is a repaint of the whole monitor and every window over it, so the hack's own
    # frame delay (the "Frame rate" slider of its config, in µs) is raised to FPS at most. A hack
    # without that slider runs as it is: --delay means something else there, or nothing.
    delay_cap() {
      hack=$1 fps=$2 cap=
      conf=${xscreensaver}/share/xscreensaver/config/$hack.xml
      if [ -n "$fps" ] && [ -r "$conf" ]; then
        own=$(tr '\n' ' ' < "$conf" | grep -oE '<number[^>]*arg="--delay %"[^>]*>' | grep 'label="Frame rate"' | grep -oE ' default="[0-9]+"' | grep -oE '[0-9]+')
        [ -n "$own" ] && [ "$own" -lt $((1000000 / fps)) ] && cap="--delay $((1000000 / fps))"
      fi
      echo "$cap"
    }
    # `--preview D DIR W H HACK [FPS]`: the settings picker's preview, on a headless X server that
    # keeps its screen in DIR/Xvfb_screen0 (an XWD file, mmapped), which the shell reads as frames;
    # with FPS, the cost measurement's run, capped as the background is
    if [ "$1" = --preview ]; then
      d=$2 dir=$3 w=$4 h=$5 hack=$6
      cap=$(delay_cap "$hack" "''${7:-}")
      ${pkgs.xvfb}/bin/Xvfb ":$d" -screen 0 "''${w}x''${h}x24" -fbdir "$dir" -nolisten tcp 2>/dev/null &
      host=$!
      trap 'kill $run $watch $host 2>/dev/null; wait' EXIT TERM INT
      (while kill -0 $PPID 2>/dev/null; do sleep 2; done; kill $$) &
      watch=$!
      for _ in $(seq 50); do [ -S "/tmp/.X11-unix/X$d" ] && break; sleep 0.1; done
      DISPLAY=":$d" LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe LP_NUM_THREADS=1 nice -n 19 "$hacks/$hack" -root $cap &
      run=$!
      wait $run
      exit 0
    fi
    # W×H is the size the hack draws at, not the monitor's (the shell scales it: backdrop.hackScale)
    out=$1 d=$2 w=$3 h=$4 hack=$5 fps=''${6:-}
    cap=$(delay_cap "$hack" "$fps")
    # stretched to the monitor by the compositor (rootful -fullscreen scales through the
    # viewporter): software GL is fill-bound, so half size is 2–3× the frames for no more CPU.
    # -shm: the X server hands the compositor plain memory instead of compositing with glamor on
    # the Intel GPU, where its contexts hung i915 and the reset damaged every GL client beside it
    ${pkgs.windowtolayer}/bin/windowtolayer -l background --output-name "$out" -m -- \
      ${pkgs.xwayland}/bin/Xwayland ":$d" -fullscreen -geometry "''${w}x''${h}" -shm -nolisten tcp &
    host=$!
    # the X server by its display too: windowtolayer can go first, orphaning it, and an orphan comes
    # back as a plain window
    trap 'kill $run $watch $host 2>/dev/null; pkill -f "^[^ ]*/bin/Xwayland :$d "; wait' EXIT TERM INT
    # the shell that started it gone (a restart), it goes too: nothing left drawing under the new one
    (while kill -0 $PPID 2>/dev/null; do sleep 2; done; kill $$) &
    watch=$!
    for _ in $(seq 50); do [ -S "/tmp/.X11-unix/X$d" ] && break; sleep 0.1; done
    # software GL spreads over every core by default — a spinning planet took three; one is plenty
    # for a wallpaper
    DISPLAY=":$d" LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe LP_NUM_THREADS=1 nice -n 19 "$hacks/$hack" -root $cap &
    run=$!
    wait $run
  '';

  # Discord's sandbox has no /usr/share/zoneinfo, so the host's /etc/localtime dangles there and
  # it shows UTC; the zone's name is read here, outside, at each launch
  discord = pkgs.symlinkJoin {
    name = "discord-tz";
    paths = [ pkgs.discord ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/Discord \
        --run 'tz=$(readlink -f /etc/localtime); export TZ=''${tz#*/zoneinfo/}'
      ln -sf Discord $out/bin/discord
    '';
  };
  # The browser is pacman's. Its RDD (media decoder) process opens /dev/nvidia* through glvnd's
  # NVIDIA EGL vendor and keeps the dGPU awake while video plays; Mesa as the only vendor and
  # the iHD driver put VA-API decode on the Intel GPU. The session's PATH has no nix profile, so
  # the key, $BROWSER and floorp.desktop name it by path.
  floorpIntel = pkgs.writeShellScriptBin "floorp" ''
    export LIBVA_DRIVER_NAME=iHD
    export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json
    exec /usr/bin/floorp "$@"
  '';
  linkTo = rel: { source = ./hypr + "/${rel}"; };
  # Unity Hub's sandbox has its own /usr, so its xdg-open finds no host browser and sign-in opens
  # nothing; through the portal the link is opened outside
  unityhub = pkgs.symlinkJoin {
    name = "unityhub-portal";
    paths = [ pkgs.unityhub ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/unityhub --set NIXOS_XDG_OPEN_USE_PORTAL 1
    '';
  };

  # ivysaur's built-in speakers, as PipeWire names the sink
  speakerSink = "alsa_output.pci-0000_00_1f.3-platform-skl_hda_dsp_generic.HiFi__Speaker__sink";
  # the Bose QuietComfort Headphones, by Bluetooth address
  boseSink = "bluez_output.68_F2_1F_20_61_6A.1";
  eqBand = mode: type: frequency: gain: q: {
    inherit
      mode
      type
      frequency
      gain
      q
      ;
    slope = "x1";
    mute = false;
    solo = false;
  };
  # easyeffects' autoload file for one output; its file name is the same sink and route
  autoload = sink: route: preset: {
    text = builtins.toJSON {
      device = sink;
      device-description = route;
      # the route's description, as PipeWire gives it
      device-profile = route;
      preset-name = preset;
    };
  };
  # easyeffects' levelling plugins, shared by its presets
  level = {
    "autogain#0" = {
      bypass = false;
      target = -16.0;
      reference = "Geometric Mean (MSI)";
      maximum-history = 15;
      silence-threshold = -70.0;
    };
    "limiter#0" = {
      bypass = false;
      mode = "Herm Thin";
      threshold = -1.0;
      lookahead = 5.0;
      attack = 5.0;
      release = 5.0;
      stereo-link = 100.0;
      gain-boost = false;
    };
  };

in
{
  imports = [
    ./shell
    ./theme
  ];

  options.ficciones.desktop.host = lib.mkOption {
    type = lib.types.str;
    default = "ivysaur";
    description = ''
      Which hypr/hosts/<host>.lua becomes ~/.config/hypr/host.lua: the monitor layout,
      persistent workspaces and GPU device order that only make sense on one machine.
    '';
  };

  config = {
    # Home. The weather pane's open-meteo query.
    ficciones.desktop.shell.location = {
      lat = 38.7977014100912;
      lon = -104.80787634502575;
    };

    ficciones.desktop.shell.autostart = lib.mkDefault true;

    # gh finds extensions only in its own dir, not on PATH: `gh stack` (GitHub's stacked PRs)
    home.file.".local/share/gh/extensions/gh-stack/gh-stack".source = "${pkgs.gh-stack}/bin/gh-stack";
    # sudo's askpass (scripts/sudo-askpass): random glyphs per keystroke; a tty or a dialog
    # when stdin is not a terminal (hyprpm and friends hang on it).
    home.file.".local/bin/sudo-askpass" = {
      source = ./scripts/sudo-askpass;
      executable = true;
    };
    # recolours open kitty windows to the live theme (the switch runs it; see lib/theme.ts)
    home.file.".local/bin/ficciones-recolor" = {
      source = ./scripts/ficciones-recolor;
      executable = true;
    };
    # a ticket number picked on a kitty screen (kitty.conf: kitty_mod+p>t) opens on arena's plan
    home.file.".local/bin/arena-ticket" = {
      source = ./scripts/arena-ticket;
      executable = true;
    };
    # moves the units a switch left on the old build (the shell, funes) when the human is away
    home.file.".local/bin/ficciones-restart-pending" = {
      source = ./scripts/ficciones-restart-pending;
      executable = true;
    };
    # the machine's one-click actions: one list (the Hub, the Launcher, arena) and the command that runs them
    home.file.".local/share/ficciones/machine-actions.json".source = ./machine-actions.json;
    home.file.".local/bin/machine-action" = {
      source = ./scripts/machine-action;
      executable = true;
    };
    # a stream URL (m3u8/mpd) into mpv, referer and all — what The Stream Detector copies out of
    # a page whose own player lies to Mpris (Ctrl+Super+M plays the clipboard)
    home.file.".local/bin/mpv-stream" = {
      source = ./scripts/mpv-stream;
      executable = true;
    };
    programs.mpv = {
      enable = true;
      scripts = [ pkgs.mpvScripts.mpris ]; # real Mpris: the deck's transport and position work
      config = {
        gpu-context = "wayland";
        hwdec = "auto-safe";
        force-window = "yes";
        keep-open = "yes";
        ytdl = "yes";
        osd-font = "ComicShannsMono Nerd Font";
      };
    };

    # piper voices (the nix piper-tts ships none; pacman's piper-voices-en-* was 1.8 GB of every
    # voice, none in use — `say` is kokoro via litellm). Two general ones, pinned from the
    # rhasspy/piper-voices release; add a voice = its two files + hashes (nix-prefetch-url):
    #   piper -m ~/.local/share/piper-voices/en_US-lessac-medium.onnx --output-raw < text | aplay
    home.file.".local/share/piper-voices" = {
      recursive = true;
      source =
        let
          base = "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0";
          voice = path: name: hashes: [
            {
              name = "${name}.onnx";
              path = pkgs.fetchurl {
                url = "${base}/${path}/${name}.onnx";
                hash = builtins.elemAt hashes 0;
              };
            }
            {
              name = "${name}.onnx.json";
              path = pkgs.fetchurl {
                url = "${base}/${path}/${name}.onnx.json";
                hash = builtins.elemAt hashes 1;
              };
            }
          ];
        in
        pkgs.linkFarm "piper-voices" (
          voice "en/en_US/lessac/medium" "en_US-lessac-medium" [
            "sha256-Xv4J5pkCGHgnr2RuGm6dJp3udp+Yd9F7FrG0buqvAZ8="
            "sha256-7+GcQXvtBV8taZCCSMa6ZQ+hNbyGiw5quz2hgdq2kKA="
          ]
          ++ voice "en/en_GB/alan/medium" "en_GB-alan-medium" [
            "sha256-CjCWaJMiBedigB8e/Cc2zUsBIDKWIq32K+CeVjOdMzA="
            "sha256-wPDRJOWJXADnwDs13MgofzGaaZijZbGC3rXI51LujB4="
          ]
        );
    };

    home.packages = with pkgs; [
      # terminal file managers on trial as THE picker (a termfilechooser portal wraps one of them);
      # yazi was pacman's before, lf/vifm are new
      yazi
      lf
      vifm
      # user-level tools moved off pacman (2026-09-07 survey): the flake owns what the next box
      # needs; pacman keeps the kernel and drivers
      xssHost
      (pkgs.callPackage ./shader-host { })
      floorpIntel
      fastfetch
      fd
      lazygit
      tig
      gh
      kdePackages.kate
      rclone
      tokei
      zenith
      lnav
      flyctl
      # pandoc from the binary cache — pacman's built it locally through ~190 haskell-* packages
      pandoc
      signal-desktop
      slack
      discord
      podman-desktop
      audacity
      strawberry
      unityhub
      # the theme module renders configs for these; the binaries were pacman's
      starship
      bat
      cava
      btop
      kitty
      delta
      libreoffice-stable
      qbittorrent
      pavucontrol
      eza
      imv
      hyprpicker
      brightnessctl
      diff-so-fancy
      # dev / cli
      glow
      direnv
      difftastic
      tealdeer
      ugrep
      procs
      duf
      dust
      ncdu
      yt-dlp
      graphviz
      cloudflared
      sshfs
      strace
      # loads the machine, to test a suite under it
      stress-ng
      wtype
      wlrctl
      wev
      pamixer
      playerctl
      bluetui
      # nvim-config (neovim) system deps: nvim-treesitter main compiles parsers with the CLI; conform's
      # stylua and shfmt come from modules/menard-host.nix
      tree-sitter
      lazydocker
      lazysql
      lazyjournal
      lazyssh
      # the agent CLIs and their tooling, off pacman; ollama stays pacman's
      # ollama-cuda (the GPU build), plocate pacman's (its updatedb timer is a system unit)
      claude-code
      codex
      uv
      libation
      piper-tts
      # screenshots: flameshot is Super+Shift+S only (hypr/scripts/shot-region.sh); the card is grim (shell/lib/capture.ts)
      flameshot
      # the clipboard history behind the rail's clipboard card and Super+V (hyprland.lua's
      # wl-paste --watch at start); pacman's went in the 2026-09-07 sweep as a dependency
      cliphist
      wl-clipboard
      wl-clip-persist
      jq
      # more of the 2026-09-08 sweep's collateral: grim + slurp came off as hyprshot's deps (the
      # shell's thumbnails, capture card and `mise shot:*` are grim); zoxide/sesh/cliamp were
      # tmux's dependents; aplay/amixer for the terminal
      grim
      slurp
      zoxide
      sesh
      cliamp
      alsa-utils
      # the capture card's annotate: a region shot opened to draw arrows, boxes and text on (shell/lib/capture.ts)
      satty
      # the agent sandbox's Linux deps (bubblewrap + socat); bwrap is pacman's today, owned here too
      socat
      bubblewrap
      # the last pacman-only user tools; yq-go is what pacman called go-yq
      ripgrep
      fzf
      atuin
      yq-go
      sqlite
      # arithmetic on fractions in a shell (timings: `echo "$end - $start" | bc`); agents reach for it
      # and it was missing
      bc
      strata
      # mail: mbsync fetches, notmuch indexes, msmtp sends, aerc reads
      isync
      notmuch
      msmtp
      aerc
      nb
      tmuxinator
      csvkit
      entr
      timg
      w3m
      vim
    ];

    xdg = {
      # Shadows pacman's floorp.desktop (the nix profile is first in XDG_DATA_DIRS) so the
      # launcher, xdg-open and the http(s) handler start the wrapper, whatever PATH holds.
      desktopEntries.floorp = {
        name = "Floorp";
        genericName = "Web Browser";
        exec = "${floorpIntel}/bin/floorp %u";
        icon = "floorp";
        startupNotify = true;
        categories = [
          "Network"
          "WebBrowser"
        ];
        mimeType = [
          "text/html"
          "text/xml"
          "application/xhtml+xml"
          "x-scheme-handler/http"
          "x-scheme-handler/https"
        ];
        settings.StartupWMClass = "floorp";
        actions = {
          new-window = {
            name = "Open a New Window";
            exec = "${floorpIntel}/bin/floorp --new-window %u";
          };
          new-private-window = {
            name = "Open a New Private Window";
            exec = "${floorpIntel}/bin/floorp --private-window %u";
          };
          profile-manager-window = {
            name = "Open the Profile Manager";
            exec = "${floorpIntel}/bin/floorp --ProfileManager";
          };
        };
      };
      # Asterion is a sibling repo's Godot project; `asterion` runs its installed build
      desktopEntries.asterion = {
        name = "Asterion";
        comment = "What you texted yourself: open things, what is coming, notes";
        exec = "asterion";
        categories = [ "Utility" ];
      };
      userDirs =
        let
          home = config.home.homeDirectory;
        in
        {
          enable = true;
          createDirectories = true;
          setSessionVariables = false;
          desktop = "${home}/desktop";
          documents = "${home}/documents";
          download = "${home}/downloads";
          music = "${home}/music";
          pictures = "${home}/pictures";
          projects = "${home}/projects";
          videos = "${home}/videos";
          publicShare = null;
          templates = null;
        };

      # "show in folder" opens Strata: its opt-in claim on FileManager1, not the file-chooser portal
      dataFile."dbus-1/services/org.freedesktop.FileManager1.service".source =
        "${strata}/share/strata/io.github.lgse.Strata.FileManager1.service";
    };

    xdg.configFile = {
      # portals: hyprland for screencast/screenshot, gtk for the rest — including the file
      # chooser (GTK 3, so it takes the theme + gtk.css like every other GTK window). Was a
      # hand-written file naming kde for FileChooser, the one Qt/KDE piece on the desktop.
      "xdg-desktop-portal/hyprland-portals.conf".text = ''
        [preferred]
        default = hyprland;gtk
        org.freedesktop.impl.portal.FileChooser = gtk
      '';
      # no BLE MIDI: wireplumber's bluez5 monitor registers a GATT MIDI application every
      # start and bluez refuses it (journal noise at every login, 2026-09-07)
      "wireplumber/wireplumber.conf.d/50-no-bluez-midi.conf".text = ''
        monitor.bluez.properties = {
          bluez5.midi = false
        }
      '';
      "hypr/hyprland.lua" = linkTo "hyprland.lua";
      "hypr/hypridle.conf" = linkTo "hypridle.conf";
      "hypr/host.lua" = linkTo "hosts/${cfg.host}.lua";

      "hypr/scripts/launch_hyprland.sh" = linkTo "scripts/launch_hyprland.sh";
      "hypr/scripts/shot-region.sh" = linkTo "scripts/shot-region.sh";
      "hypr/scripts/shell-req.sh" = linkTo "scripts/shell-req.sh";
      "hypr/scripts/palette-pick.sh" = linkTo "scripts/palette-pick.sh";
      "hypr/scripts/arena-needs-you.sh" = linkTo "scripts/arena-needs-you.sh";

      # CRT screen shaders, switched by path (hyprctl keyword decoration:screen_shader …).
      "hypr/shaders/crt-full.glsl" = linkTo "shaders/crt-full.glsl";

      # Neovim = nvim-config, a SIBLING repo (master plan 2026-09-17 §3): the whole config dir as one
      # out-of-store link, so an edit there is live and lazy.nvim owns plugins (lazy-lock.json in
      # that repo). Nix owns only nvim's system deps (below) and the rendered palette file. The one
      # link into a live checkout, named in the home-links check (flake.nix).
      "nvim" = {
        source = config.lib.file.mkOutOfStoreSymlink "${builtins.dirOf repo}/nvim-config";
      };
    };

    # scripts/git-hooks/ holds the hooks, so they are versioned rather than sitting untracked in
    # .git/hooks — which core.hooksPath then stops git from reading at all.
    # git is probed, not pulled from pkgs: it is a hard prerequisite for having this repo at all,
    # and a store git would add ~50MB of closure (perl included) for one `config` call.
    home.activation.hyprlandGitHooks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      gitBin="$(command -v git 2>/dev/null || echo /usr/bin/git)"
      if [ -e "${repo}/.git" ] && [ -x "$gitBin" ]; then
        run "$gitBin" -C "${repo}" config --local core.hooksPath "${repo}/scripts/git-hooks"
        run "$gitBin" -C "${repo}" config --local blame.ignoreRevsFile .git-blame-ignore-revs
      fi
    '';

    # Loudness levelling on every output, then a limiter that keeps what it raises under full
    # scale; the laptop speakers and the Bose headphones each get an equaliser before them.
    # easyeffects picks the preset by the output in use (the autoload files below), and falls
    # back to `level` for any other.
    xdg.dataFile."easyeffects/autoload/output/${speakerSink}:Speaker.json" =
      autoload speakerSink "Speaker"
        "speakers";
    # PipeWire names the route by what the headset reports itself as, either of these
    xdg.dataFile."easyeffects/autoload/output/${boseSink}:Headphones.json" =
      autoload boseSink "Headphones"
        "bose-qc";
    xdg.dataFile."easyeffects/autoload/output/${boseSink}:Headset.json" =
      autoload boseSink "Headset"
        "bose-qc";
    services.easyeffects = {
      enable = true;
      # easyeffects keeps these two under its Window group
      settings.Window = {
        outputAutoloadingUsesFallback = true;
        outputAutoloadingFallbackPreset = "level";
      };
      extraPresets.level.output = {
        blocklist = [ ];
        plugins_order = [
          "autogain#0"
          "limiter#0"
        ];
      }
      // level;
      # AutoEq's correction for this model from Rtings' measurement, toward the Harman curve
      extraPresets.bose-qc.output =
        let
          band = eqBand "APO (DR)";
          bands = {
            band0 = band "Lo-shelf" 105.0 (-4.6) 0.7;
            band1 = band "Bell" 524.0 2.2 0.89;
            band2 = band "Bell" 181.0 (-2.5) 1.57;
            band3 = band "Bell" 2364.0 2.7 3.98;
            band4 = band "Bell" 6337.0 (-5.7) 6.0;
            band5 = band "Hi-shelf" 10000.0 3.3 0.7;
            band6 = band "Bell" 9589.0 (-2.5) 2.54;
            band7 = band "Bell" 53.0 1.8 3.05;
            band8 = band "Bell" 3636.0 (-3.7) 5.89;
            band9 = band "Bell" 4525.0 1.7 3.67;
          };
        in
        {
          blocklist = [ ];
          plugins_order = [
            "equalizer#0"
            "autogain#0"
            "limiter#0"
          ];
          "equalizer#0" = {
            bypass = false;
            mode = "IIR";
            num-bands = 10;
            split-channels = false;
            # the curve's own preamp
            input-gain = -3.3;
            output-gain = 0.0;
            left = bands;
            right = bands;
          };
        }
        // level;
      extraPresets.speakers.output =
        let
          band = eqBand "RLC (BT)";
          bands = {
            # below this the drivers only move, they make no sound
            band0 = band "High-pass" 90.0 0.0 0.7;
            band1 = band "Bell" 180.0 3.0 1.0;
            band2 = band "Bell" 3200.0 (-2.0) 1.5;
            band3 = band "Hi-shelf" 9000.0 2.0 0.7;
          };
        in
        {
          blocklist = [ ];
          plugins_order = [
            "equalizer#0"
            "autogain#0"
            "limiter#0"
          ];
          "equalizer#0" = {
            bypass = false;
            mode = "IIR";
            num-bands = 4;
            split-channels = false;
            input-gain = 0.0;
            # headroom for the bands that boost
            output-gain = -3.0;
            left = bands;
            right = bands;
          };
        }
        // level;
    };

    # Hyprland starts it (hyprland.lua); a switch that changes hypridle.conf restarts it here.
    # The pkill takes over one Hyprland started bare: two would each lock, and a lock over a lock hangs.
    systemd.user.services.hypridle = {
      Unit = {
        Description = "hypridle";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
        X-Restart-Triggers = [ "${./hypr/hypridle.conf}" ];
      };
      Service = {
        Environment = [ "PATH=${config.home.profileDirectory}/bin:/usr/bin:/bin" ];
        ExecStartPre = "-/usr/bin/pkill -x -u %U hypridle";
        ExecStart = "${config.home.profileDirectory}/bin/hypridle";
        Restart = "on-failure";
        RestartSec = 1;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    # The journal keeps only hours here, so each Bluetooth drop's reason (Timeout = radio lost,
    # Remote = the device hung up, Local = this host) is kept in its own file.
    systemd.user.services.bt-drop-log = {
      Unit.Description = "log why each Bluetooth device disconnects";
      Service = {
        ExecStart = pkgs.writeShellScript "bt-drop-log" ''
          log=${config.xdg.stateHome}/bt-drops.log
          ${pkgs.coreutils}/bin/stdbuf -oL ${pkgs.glib}/bin/gdbus monitor --system --dest org.bluez | while IFS= read -r line; do
            case $line in
              *Device1.Disconnected*)
                printf '%s %s\n' "$(${pkgs.coreutils}/bin/date -Is)" "$line" >>"$log"
                printf '%s\n' "$line"
                ;;
            esac
          done
        '';
        Restart = "on-failure";
      };
      Install.WantedBy = [ "default.target" ];
    };

    # An i915 hang leaves the programs it hit drawing stale frames until they are restarted.
    # Arch's journalctl and systemctl, as they match the running systemd.
    systemd.user.services.gpu-hang-watch = {
      Unit = {
        Description = "restart the shell, and name any other program, after a GPU hang";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = pkgs.writeShellScript "gpu-hang-watch" ''
          PATH=${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.gnugrep
              pkgs.libnotify
            ]
          }:/usr/bin
          journalctl -k -f -n 0 -o cat | ${pkgs.bash}/bin/bash ${./scripts/gpu-hang-watch.sh} ${config.xdg.stateHome}/gpu-hang.log
        '';
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    # The defaults this machine picks, set in ~/.config/mimeapps.list. Not xdg.mimeApps: that makes
    # the file a read-only store link, and apps register their own handlers there at runtime
    # (Claude Code, dbx, Slack).
    home.activation.mimeDefaults = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      m=${pkgs.xdg-utils}/bin/xdg-mime
      run $m default floorp.desktop text/html application/xhtml+xml x-scheme-handler/http x-scheme-handler/https || echo "mimeDefaults: xdg-mime failed, later steps go on" >&2
      run $m default io.github.lgse.Strata.desktop inode/directory x-scheme-handler/trash || echo "mimeDefaults: xdg-mime failed, later steps go on" >&2
      run $m default org.qbittorrent.qBittorrent.desktop application/x-bittorrent x-scheme-handler/magnet || echo "mimeDefaults: xdg-mime failed, later steps go on" >&2
    '';

    # The keyring the PAM stack unlocks at login is `login`; with no default pointer, the first
    # libsecret client asks for the default collection, gets a "create a keyring" prompt, and
    # gnome-keyring 50 falls over after it. The pointer is gnome-keyring's own file, so it is
    # only ever filled in, never overwritten.
    home.activation.keyringDefault = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      d="${config.xdg.dataHome}/keyrings"
      if [ -f "$d/login.keyring" ] && [ ! -s "$d/default" ]; then
        run sh -c 'printf login > "$1"' _ "$d/default"
      fi
    '';
  };
}
