#!/usr/bin/env bash
# What flake:bump does not move: the hand-pinned packages, against upstream, and each patch's
# Upstream: line. Read-only; a pin that trails upstream is moved by editing its rev/version and
# hash in the file named, then building.
set -euo pipefail
cd "$(dirname "$0")/.."

head_of() { git ls-remote "https://github.com/$1/$2" HEAD | cut -c1-40; }
latest_tag() { git ls-remote --tags --refs "$1" | sed 's|.*refs/tags/||' | sort -V | tail -1; }

echo "== pinned by rev (pinned -> upstream HEAD)"
awk '
  /^[ \t]*owner = / { gsub(/[";]/, "", $3); owner = $3 }
  /^[ \t]*repo = /  { gsub(/[";]/, "", $3); repo = $3 }
  /^[ \t]*rev = "[0-9a-f]{40}"/ { gsub(/[";]/, "", $3); print owner, repo, $3, FILENAME }
' flake.nix modules/*.nix modules/*/*.nix | while read -r owner repo rev file; do
	up=$(head_of "$owner" "$repo")
	if [ "$rev" = "$up" ]; then s=current; else s="behind: ${up:0:12}"; fi
	printf '%-34s %s  %s  (%s)\n' "$owner/$repo" "${rev:0:12}" "$s" "$file"
done

echo "== pinned by release (pinned -> latest tag)"
ad=$(sed -n 's/^ *version = "\(1\.[0-9.]*\)";/\1/p' flake.nix | head -1)
dbx=$(sed -n 's/^ *dbxVersion = "\(.*\)";/\1/p' flake.nix)
printf '%-34s %s  latest %s  (flake.nix)\n' vercel-labs/agent-desktop "$ad" "$(latest_tag https://github.com/vercel-labs/agent-desktop)"
printf '%-34s %s  latest %s  (flake.nix)\n' t8y2/dbx "$dbx" "$(latest_tag https://github.com/t8y2/dbx)"
dbxcli=$(awk '/dbxCli = /{f=1} f && /version = "/{gsub(/[";]/, "", $3); print $3; exit}' flake.nix)
cli=@dbx-app/cli-linux-x64-gnu
printf '%-34s %s  latest %s  (flake.nix, dbxCli)\n' "$cli" "$dbxcli" \
	"$(curl -fsS "https://registry.npmjs.org/$cli/latest" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p' | head -1)"
pv=$(sed -n 's|.*piper-voices/resolve/\(v[0-9.]*\)".*|\1|p' modules/desktop/default.nix)
printf '%-34s %s  latest %s  (modules/desktop/default.nix)\n' rhasspy/piper-voices "$pv" "$(latest_tag https://huggingface.co/rhasspy/piper-voices)"

echo "== patches (their Upstream: line; a patch upstream carries is dropped)"
for p in modules/os/patches/*.patch modules/desktop/patches/*.patch modules/*.patch; do
	printf '%-62s %s\n' "$p" "$(sed -n 's/^Upstream: //p' "$p" | head -1 | grep . || echo 'MISSING Upstream: line')"
done
