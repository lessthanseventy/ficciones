#!/usr/bin/env bash
# Every age secret is committed, keyed in secrets/secrets.nix, and declared in age.secrets; every
# name read under agenix/ is declared. Optional ones may lack a file; unread ones are listed.
set -euo pipefail
cd "$(dirname "$0")/.."

optional="dbx-connections"
unread="telegram-bot-token zoho-mail-password"

names() { sed -E 's/\.age$//' | sort -u; }
has() { [[ " $2 " == *" $1 "* ]]; }

files="$(find secrets -maxdepth 1 -name "*.age" -printf "%f\n" | names)"
keyed="$(sed -nE 's/^ *"([^"]+\.age)"\.publicKeys.*/\1/p' secrets/secrets.nix | names)"
declared="$(grep -ohE 'secrets/[a-z0-9-]+\.age' modules/agents/default.nix | sed 's|secrets/||' | names)"
# Literal reads: a path under agenix/, the names the dbx seed takes from the flake, and the
# names asterion-seed.sh's `seed <file> <key> <secret>` lines read.
read_names="$(
	{
		grep -rhoE 'agenix/[a-z][a-z0-9-]+' --include='*.sh' --include='*.nix' --include='*.toml' . --exclude-dir=.git --exclude-dir=.worktrees --exclude-dir=node_modules --exclude='*.test.sh' |
			sed 's|agenix/||' | grep -v -- '-$'
		sed -nE 's/^ *[a-z_]+_secret = "([^"]+)";/\1/p' flake.nix
		sed -nE 's/^seed [^ ]+ [^ ]+ ([a-z0-9-]+)$/\1/p' modules/agents/asterion-seed.sh
	} | sort -u
)"

fail=0
miss() {
	echo "check-secrets: $*"
	fail=1
}

for n in $files; do
	has "$n" "$unread" && continue
	grep -qx "$n" <<<"$declared" || miss "$n.age is committed but not declared in age.secrets (modules/agents/default.nix)"
done
for n in $files $optional; do
	grep -qx "$n" <<<"$keyed" || miss "$n.age has no entry in secrets/secrets.nix"
done
for n in $declared; do
	grep -qx "$n" <<<"$files" || has "$n" "$optional" || miss "$n is declared but secrets/$n.age is not committed"
done
for n in $keyed; do
	grep -qx "$n" <<<"$files" || has "$n" "$optional" || miss "secrets/secrets.nix keys $n but secrets/$n.age is not committed"
done
for n in $read_names; do
	grep -qx "$n" <<<"$declared" || miss "$n is read from agenix/ but declared nowhere"
done
for n in $unread; do
	grep -qx "$n" <<<"$files" && echo "check-secrets: NOTE $n.age is committed and read by nothing; delete it, then drop it from \`unread\` in this script"
	grep -qx "$n" <<<"$declared" && miss "$n is listed unread but is declared"
done
exit "$fail"
