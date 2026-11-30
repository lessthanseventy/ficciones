#!/usr/bin/env bash
# The bar's pictures in kitty, without a kitty: what is queued for the terminal is well formed,
# every picture is the size its cells are, and one that has not changed is not sent again.
set -uo pipefail
export LC_ALL=C.UTF-8
here="$(cd "$(dirname "$0")" && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
check() {
	if [ "$2" = "$3" ]; then echo "ok    $1"; else
		printf 'WRONG %s:\n  got  %s\n  want %s\n' "$1" "$2" "$3"
		fail=1
	fi
}

ragged=$(awk '/^== / { n = $2; next } NF && n { if (!(n in w)) w[n] = length($0); else if (w[n] != length($0)) print n }' "$here/statusline-kitty/art.txt" | sort -u | tr '\n' ' ')
check "every drawing is a rectangle" "$ragged" ""

AMBER=FFB000 INK=0A0A0A GREEN=33FF00 PINK=F06FB6 CYAN=33C7FF VIOLET=B98AFF
export XDG_STATE_HOME="$tmp/state-home"
# shellcheck source=statusline-kitty/kitty.sh
. "$here/statusline-kitty/kitty.sh"
K_STATE="$tmp/state" K_TTY="$tmp/tty" K_COLS=120 K_CW=8 K_CH=18 BARW=8
mkdir -p "$K_STATE"
: >"$K_STATE/queue"
cell=$'\xf4\x8e\xbb\xae'
cells() { grep -o "$cell" <<<"$1" | wc -l; }
size() { stat -c %s "$1"; }
# every command in the queue ends, and every file it names holds the pixels it says
queue() {
	local esc=$'\033' cmd s v f bad=0 n=0
	[ "$(grep -o "${esc}_G" "$K_STATE/queue" | wc -l)" = "$(grep -o "${esc}\\\\" "$K_STATE/queue" | wc -l)" ] || bad=1
	while IFS= read -r -d "$esc" cmd; do
		[[ $cmd == _G*t=f\;* ]] || continue
		n=$((n + 1))
		s=${cmd#*,s=} s=${s%%,*} v=${cmd#*,v=} v=${v%%,*}
		f=$(base64 -d <<<"${cmd##*;}")
		[ "$(size "$f")" = $((s * v * 4)) ] || bad=1
	done <"$K_STATE/queue"
	echo "$n files, bad=$bad"
}

out=$(kitty_gauge CTX 40 "$GREEN")
check "a gauge is as many cells as its bar" "$(cells "$out")" 8
check "the cells carry the picture's id as their colour" "$(grep -c $'\033\[38;5;202m' <<<"$out")" 1
check "the picture is the size of its cells" "$(size "$K_STATE/ctx.rgba")" $((8 * 8 * 18 * 4))
check "it is queued for the terminal" "$(queue)" "1 files, bad=0"
kitty_gauge CTX 40 "$GREEN" >/dev/null
check "a picture that has not changed is not sent again" "$(queue)" "1 files, bad=0"
kitty_gauge CTX 55 "$AMBER" >/dev/null
check "one that has is" "$(queue)" "2 files, bad=0"

K_RESET[5h]=$((EPOCHSECONDS + 9000))
kitty_gauge 5H 50 "$AMBER" >/dev/null
check "a window's gauge keeps what was spent when" "$(cut -d' ' -f2 "$XDG_STATE_HOME/ficciones/usage/5h.log")" 50
echo "$((EPOCHSECONDS - 20000)) 90" >"$XDG_STATE_HOME/ficciones/usage/5h.log"
kitty_gauge 5H 4 "$GREEN" >/dev/null
check "and forgets the window before" "$(cut -d' ' -f2 "$XDG_STATE_HOME/ficciones/usage/5h.log")" 4

: >"$K_STATE/queue"
kitty_room 60 70 45
check "the room takes the free columns, in fours" "$(cells "$ROOM1") $(cells "$ROOM2")" "44 44"
shopt -s extglob
plain=${ROOM1//$'\033['*([0-9;])m/}
plain=${plain//$'\xcc\x85'/}
check "and ends four columns short of the edge" $((60 + ${#plain})) 116
check "the room is two rows of cells" "$(size "$K_STATE/room.rgba")" $((44 * 8 * 2 * 18 * 4))
built=$(queue)
check "its frames are well formed" "${built#* files, }" "bad=0"
kitty_room 60 70 47
check "the same room is not sent again" "$(queue)" "$built"
kitty_room 60 70 95
check "at 90% the tiger is on its back" "$(grep -c flopa <<<"$(ls "$K_STATE")")" 1
kitty_room 110 112 45
check "no room where the bar leaves none" "$ROOM1$ROOM2" ""
exit $fail
