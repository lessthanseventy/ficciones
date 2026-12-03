# A patch's header prose is part of the derivation hash, so editing it rebuilds the package.
# This returns the patch from its first `--- ` or `diff ` line on, as its own store file.
path:
let
  isStart = l: builtins.match "(---|diff) .*" l != null;
  kept =
    (builtins.foldl'
      (
        acc: l:
        if acc.on || isStart l then
          {
            on = true;
            out = acc.out ++ [ l ];
          }
        else
          acc
      )
      {
        on = false;
        out = [ ];
      }
      (builtins.filter builtins.isString (builtins.split "\n" (builtins.readFile path)))
    ).out;
in
builtins.toFile (builtins.baseNameOf path) (builtins.concatStringsSep "\n" kept)
