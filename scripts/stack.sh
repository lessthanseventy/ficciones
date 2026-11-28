#!/usr/bin/env bash
# The agent stack the flake's modules expect beside this checkout: arena, babylon and menard.
#   stack.sh check   red, naming each one, when a checkout or a file the modules read is missing
#   stack.sh clone   clone the missing ones from $STACK_REMOTE/<repo> and run each one's install
# The modules and arena always read $HOME/projects/<repo>; BABYLON_PROJECTS moves only this script's
# folder, so check:stack tests what a switch wires in only at the default.
set -u
dir=${BABYLON_PROJECTS:-$HOME/projects}
remote=${STACK_REMOTE:-https://github.com/lessthanseventy}

repos="arena babylon menard"
needs() {
	case $1 in
	arena) echo hooks/hooks.json ;;
	babylon) echo bin/babylon hooks/hooks.json ;;
	menard) echo bin/menard ;;
	esac
}
install_task() {
	case $1 in
	menard) echo install:claude ;;
	*) echo install ;;
	esac
}

check() {
	local bad=0 r f
	for r in $repos; do
		if [ ! -d "$dir/$r/.git" ]; then
			echo "stack: no $r checkout at $dir/$r; mise run stack:clone"
			bad=1
			continue
		fi
		for f in $(needs "$r"); do
			[ -e "$dir/$r/$f" ] || {
				echo "stack: $dir/$r has no $f"
				bad=1
			}
		done
	done
	[ $bad = 0 ] && echo "stack: arena, babylon and menard are at $dir"
	return $bad
}

clone() {
	local r
	mkdir -p "$dir" || return 1
	for r in $repos; do
		if [ -e "$dir/$r" ]; then
			echo "$r: already at $dir/$r, left alone"
			continue
		fi
		git clone "$remote/$r" "$dir/$r" || return 1
		(cd "$dir/$r" && mise trust -q && mise run "$(install_task "$r")") || {
			echo "$r: cloned, but its install failed; rerun it with: cd $dir/$r && mise run $(install_task "$r")"
			return 1
		}
	done
	check
}

case ${1:-} in
check) check ;;
clone) clone ;;
*)
	echo "usage: stack.sh check|clone" >&2
	exit 2
	;;
esac
