#!/usr/bin/env zsh
emulate -R zsh
# arena's CONTRACTS.md against ficciones: each shared name ficciones writes or reads is still in its file
root=${0:A:h:h}
list=${ARENA_DIR:-$HOME/projects/arena}/CONTRACTS.md
if [[ ! -r $list ]]; then
  print "SKIPPED check:arena-contracts — no $list"
  [[ -n ${CHECK_ALLOW_SKIP:-} ]]; exit
fi
# the name as ficciones types it -> its file; a row naming ficciones with no entry here fails
typeset -A file=(
  '@arena_claude_ctx' modules/desktop/scripts/statusline-box.sh
  '/sessions'         modules/desktop/scripts/statusline-box.sh
  'palette.sh'        modules/desktop/theme/default.nix
  'PALETTE_'          modules/desktop/theme/render.nix
)
bad=0 n=0
while IFS='|' read -r _ _ writer reader as _; do
  [[ $writer$reader == *ficciones* ]] || continue
  as=${${as//\`/}//[[:space:]]/}
  [[ $as == */palette.sh ]] && as=palette.sh
  f=${file[$as]:-}
  (( n++ ))
  if [[ -z $f ]]; then print "FAIL  no ficciones file known for $as"; bad=1
  elif if [[ $as == @* ]]; then grep -qE -- "$as([^A-Za-z0-9_]|\$)" $root/$f; else grep -qF -- $as $root/$f; fi; then print "ok    $f has $as"
  else print "FAIL  $f has no $as"; bad=1; fi
done < <(grep '^| ' $list)
(( n >= 4 )) || { print "FAIL  read only $n ficciones rows of $list"; bad=1 }
exit $bad
