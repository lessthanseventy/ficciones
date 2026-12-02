#!/usr/bin/env bash
# web-show PROJECT PATH [NAME]: copy PATH to PROJECT's show directory and print its link.
set -euo pipefail
[ $# -ge 2 ] && [ $# -le 3 ] || {
	echo "usage: web-show PROJECT PATH [NAME]" >&2
	exit 2
}
project=$1 src=$2
name=${3:-$(basename "$src")}
for part in "$project" "$name"; do
	case "$part" in
	"" | . | .. | */*)
		echo "web-show: '$part' is not a plain name" >&2
		exit 2
		;;
	esac
done
[ -e "$src" ] || {
	echo "web-show: no $src" >&2
	exit 1
}
dir=${WEB_SHOW:-${XDG_DATA_HOME:-$HOME/.local/share}/web/show}/$project
mkdir -p "$dir"
rm -rf "${dir:?}/$name"
cp -rL "$src" "$dir/$name"
port=${WEB_PORT:-80}
[ "$port" = 80 ] && host=$project.localhost || host=$project.localhost:$port
slash=
[ -d "$dir/$name" ] && slash=/
echo "http://$host/show/$name$slash"
