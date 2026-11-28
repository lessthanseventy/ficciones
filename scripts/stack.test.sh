#!/usr/bin/env bash
# scripts/stack.sh: check is red on a missing checkout and names it; clone fills the gap and installs
stack="$(cd "$(dirname "$0")" && pwd)/stack.sh"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT

bad=0
fail() {
	printf 'FAIL %s\n%s\n' "$1" "$2"
	bad=1
}

remote() {
	local r=$1 marker=$2 task=$3
	git init -q "$t/src/$r"
	mkdir -p "$t/src/$r/$(dirname "$marker")"
	: >"$t/src/$r/$marker"
	printf '[tasks."%s"]\nrun = "touch installed"\n' "$task" >"$t/src/$r/mise.toml"
	git -C "$t/src/$r" add -A
	git -C "$t/src/$r" -c user.name=t -c user.email=t@t commit -qm init
}
remote arena hooks/hooks.json install
remote babylon bin/babylon install
mkdir -p "$t/src/babylon/hooks" && : >"$t/src/babylon/hooks/hooks.json"
git -C "$t/src/babylon" add -A && git -C "$t/src/babylon" -c user.name=t -c user.email=t@t commit -qm hooks
remote menard bin/menard install:claude

export BABYLON_PROJECTS=$t/projects STACK_REMOTE=file://$t/src
mkdir -p "$BABYLON_PROJECTS"

out=$(bash "$stack" check 2>&1) && fail "check passes with nothing cloned" "$out"
for r in arena babylon menard; do
	case $out in *"$BABYLON_PROJECTS/$r"*) ;; *) fail "check names the missing $r" "$out" ;; esac
done

git clone -q "$t/src/menard" "$BABYLON_PROJECTS/menard"
out=$(bash "$stack" clone 2>&1) || fail "clone exits non-zero" "$out"
[ -f "$BABYLON_PROJECTS/arena/installed" ] || fail "clone installs arena" "$out"
[ -f "$BABYLON_PROJECTS/babylon/installed" ] || fail "clone installs babylon" "$out"
[ -f "$BABYLON_PROJECTS/menard/installed" ] && fail "clone leaves a checkout that was there alone" "$out"
case $out in *"menard: already at"*) ;; *) fail "clone says it left menard alone" "$out" ;; esac

out=$(bash "$stack" check 2>&1) || fail "check fails with all three there" "$out"

rm "$BABYLON_PROJECTS/babylon/hooks/hooks.json"
out=$(bash "$stack" check 2>&1) && fail "check passes with babylon's hooks gone" "$out"
case $out in *hooks/hooks.json*) ;; *) fail "check names the missing file" "$out" ;; esac

printf '[tasks.install]\nrun = "exit 1"\n' >"$t/src/arena/mise.toml"
git -C "$t/src/arena" -c user.name=t -c user.email=t@t commit -qam broken
export BABYLON_PROJECTS=$t/fresh
out=$(bash "$stack" clone 2>&1) && fail "clone passes when an install fails" "$out"
case $out in *"arena: cloned, but its install failed"*) ;; *) fail "clone names the install that failed" "$out" ;; esac
[ -e "$BABYLON_PROJECTS/babylon" ] && fail "clone stops at the failed install" "$out"

[ $bad = 0 ] && echo "stack: ok"
exit $bad
