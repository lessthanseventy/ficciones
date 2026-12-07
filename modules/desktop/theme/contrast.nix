# The WCAG floor, as data. Every foreground/background pair the machine actually paints,
# with the ratio it must clear — checked against EVERY palette by `checks.palette-contrast`
# (flake.nix) and `mise theme:contrast`. Andrew has low vision: AAA (7:1) is the bar for
# text, and WCAG's 3:1 non-text floor is the bar for a band or border you must be able to
# find. A pair that cannot be raised without breaking something else carries its real
# number and a `why`, so "we know it's 5.6" is a written decision, never a silent one.
#
# `min` is the ratio the pair must clear; `fg`/`bg` are hue names in palettes/*.nix.
palette:
let
  h = palette.hue;
  AAA = 7.0; # normal-size text
  BAND = 3.0; # a field, border or rule you have to be able to locate
  # text on the ground, and on each surface it is actually painted on
  onGround =
    names:
    map (n: {
      label = "${n} on the ground";
      fg = n;
      bg = "bg";
      min = AAA;
    }) names;
  onSurface =
    surface: names:
    map (n: {
      label = "${n} on ${surface}";
      fg = n;
      bg = surface;
      min = AAA;
    }) names;
  # inverse video: a filled field and the ink that sits in it
  field = fg: bg: {
    label = "${fg} on the ${bg} field";
    inherit fg bg;
    min = AAA;
  };
  band = n: {
    label = "${n} vs the ground";
    fg = n;
    bg = "bg";
    min = BAND;
  };
  # ANSI names resolve through the same lookup, prefixed
  ansiPair = fg: bg: {
    label = "ANSI ${fg} on ${bg}";
    fg = "ansi:${fg}";
    bg = "ansi:${bg}";
    min = AAA;
  };
in
{
  # every hue that carries body-weight text
  text =
    onGround [
      "amber"
      "cyan"
      "lilac"
      "green"
      "pink"
      "red"
      "violet"
      "moss"
      "grey"
      "dim"
      "amberSoft"
      "ember"
    ]
    # cards, popovers, dialogs, headerbars — the two surfaces text is set on
    ++ onSurface "surface0" [
      "amber"
      "lilac"
      "dim"
    ]
    ++ onSurface "surface1" [
      "amber"
      "lilac"
      "dim"
    ]
    # floorp paints sidebar inputs, hovered tabs and urlbar rows on surface2
    ++ onSurface "surface2" [ "amber" ]
    ++ onSurface "amberTint1" [ "amber" ];

  # Every text ROLE on every raised ground a renderer sets it on (GTK cards and headerbars, the
  # Qt window, floorp's inputs and site cards, lazygit's inactive selection). A pair no renderer
  # paints is left out on purpose: nothing sets text on menuGround, and `done` only meets the ground.
  roles =
    builtins.concatMap
      (
        g:
        map (n: {
          label = "${n} on ${g.on}";
          fg = n;
          bg = g.on;
          min = AAA;
        }) g.text
      )
      [
        {
          on = "panel";
          text = [
            "body"
            "key"
            "meta"
            "prose"
            "inactive"
            "assistant"
            "live"
            "attention"
            "alarm"
          ];
        }
        {
          on = "card";
          text = [
            "body"
            "key"
            "meta"
            "inactive"
            "visited"
            "assistant"
            "live"
            "attention"
            "warn"
            "alarm"
          ];
        }
        {
          on = "inputGround";
          text = [
            "body"
            "key"
            "meta"
            "inactive"
            "visited"
            "alarm"
          ];
        }
        {
          on = "raised";
          text = [
            "body"
            "meta"
          ];
        }
        {
          on = "hoverGround";
          text = [
            "body"
            "live"
          ];
        }
        {
          on = "pressedGround";
          text = [
            "body"
            "live"
          ];
        }
      ]
    # btop draws its gauges over the meter ground: marks you find, not words you read
    ++
      map
        (n: {
          label = "${n} gauge on raised";
          fg = n;
          bg = "raised";
          min = BAND;
        })
        [
          "live"
          "assistant"
          "attention"
          "alarm"
        ];

  # the filled fields: chip = the active/current thing, sel = the selected thing,
  # and the semantic fills GTK/Qt paint buttons with
  fields = [
    (field "ink" "chip")
    (field "selInk" "sel")
    (field "ink" "amber")
    (field "ink" "green")
    (field "ink" "red")
    (field "ink" "pink")
    (field "ink" "cyan")
    (field "fieldInk" "warnField")
    (field "fieldInk" "accentField")
  ];

  # things you must be able to find without reading them
  bands = [
    (band "chip")
    (band "sel")
    (band "sep")
    (band "amberDim")
    (band "pinkDim")
  ];

  # The one place the maths forbids AAA: `selSoft` is a background-only selection tint for
  # surfaces that keep their own text colour (Claude Code sets selectionBg and no
  # foreground). On a ground this dark, a band bright enough to see and text bright enough
  # for 7:1 cannot both exist — so the tint stays dark and the floor here is AA.
  compromises =
    map
      (n: {
        label = "${n} on selSoft (background-only selection)";
        fg = n;
        bg = "selSoft";
        min = 4.5;
        why = "Claude Code exposes selectionBg with no paired foreground; see the comment in contrast.nix";
      })
      [
        "amber"
        "cyan"
        "lilac"
        "green"
        "dim"
        "pink"
      ];

  # Claude Code's diff: its text is userVoice, on a line's ground and on the changed words in it.
  # A word ground has to step off its line ground, and on paper the removed line already sits
  # just over 7:1, so there is no AAA room under it. Neovim's changed line and changed words
  # (DiffChange/DiffText) keep body text on their grounds.
  diff =
    onSurface "diffAdded" [ "userVoice" ]
    ++ onSurface "diffAddedWord" [ "userVoice" ]
    ++ onSurface "diffAddedDimmed" [ "userVoice" ]
    ++ onSurface "diffRemoved" [ "userVoice" ]
    ++ onSurface "diffRemovedDimmed" [ "userVoice" ]
    ++ onSurface "diffChanged" [ "body" ]
    ++ onSurface "diffChangedWord" [ "body" ]
    ++ [
      {
        label = "userVoice on diffRemovedWord";
        fg = "userVoice";
        bg = "diffRemovedWord";
        min = 6.5;
        why = "the removed-word ground must be darker than the removed line, which on paper is itself near 7:1";
      }
    ];

  # The ANSI 16 are a contract, not roles: whichever way round a program pairs the ends of the
  # ramp, it has to be legible. zahir bound brightWhite to the `white` HUE (which on paper is
  # dark, being "max contrast on the ground") and so made black and brightWhite the same colour.
  # What a program builds out of the OTHER twelve slots is not checked here, and kitty has no
  # minimum-contrast floor to lift it.
  # Only the black<->white ends: `brightBlack` is defined by its job on the GROUND (uqbar's is a
  # dim amber, which is the point) and a program pairing it against brightWhite is joining two
  # ends that were never meant to meet — 2.73:1, and not fixable without giving up the amber.
  ansi = [
    (ansiPair "black" "white")
    (ansiPair "black" "brightWhite")
  ];

  # resolved hexes, so the checker needs nothing but this file: hues, ROLES (a pair is often
  # easier to state in the vocabulary the surfaces use), and the ANSI slots under an `ansi:`
  # prefix — all through one map
  hue =
    palette.hue
    // palette.role
    // (builtins.listToAttrs (
      map (n: {
        name = "ansi:${n}";
        value = palette.ansi.${n};
      }) (builtins.attrNames palette.ansi)
    ));
}
