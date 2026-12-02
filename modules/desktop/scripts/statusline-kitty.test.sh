#!/usr/bin/env bash
# The bar's picture in kitty, without a kitty: what is queued for the terminal is well formed,
# the picture is the size its cells are, what has not changed is not sent again, and Nina
# answers to what happens.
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
export XDG_STATE_HOME="$tmp/state-home" XDG_CACHE_HOME="$tmp/cache"
# shellcheck source=statusline-kitty/kitty.sh
. "$here/statusline-kitty/kitty.sh"
drawn=$(awk '$1 == "==" { n = $2; next } NF && n { rows[n]++ } END { for (n in rows) print n }' "$here/statusline-kitty/art.txt")
missing=
for ((i = 0; i < ${#K_HOME[@]}; i += 4)); do grep -q "^${K_HOME[i]}\(\.day\|\.cloud\)\?$" <<<"$drawn" || missing+="${K_HOME[i]} "; done
for ((i = 0; i < ${#K_THINGS[@]}; i += 2)); do grep -qx "${K_THINGS[i]}" <<<"$drawn" || missing+="${K_THINGS[i]} "; done
check "everything the room holds has a drawing" "$missing" ""
K_STATE="$tmp/state" K_TTY="$tmp/tty" K_COLS=120 K_CW=8 K_CH=18 BARW=8 K_SEED=1
mkdir -p "$K_STATE"
kitty_blank
cell=$'\xf4\x8e\xbb\xae'
cells() { grep -o "$cell" <<<"$1" | wc -l; }
size() { stat -c %s "$1"; }
sent() { grep -o "a=$1" "$K_STATE/queue" | wc -l; }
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
# scene [CTX]: the bar's one repaint, a chart of the context and the picture about it
scene() {
	: >"$K_STATE/gauges.art"
	: >"$K_STATE/gauges.at"
	K_N=0 K_GX=1 K_PAL='' K_REDX=''
	kitty_gauge CTX "${1:-45}" "$CYAN" "$GREEN"
	kitty_scene "${TOPW:-60}" "${1:-45}"
}

kitty_gauge CTX 40 "$CYAN" "$GREEN"
check "a chart is as many art pixels as its bar's cells, a row of cells high" \
	"$(awk 'NR > 1 { print length($0) }' "$K_STATE/gauges.art" | sort -u) by $(($(wc -l <"$K_STATE/gauges.art") - 1))" "32 by 9"
check "its name is before it and its reading after, in the picture's letters" \
	"$(cut -d' ' -f1 "$K_STATE/gauges.at" | tr '\n' ' ')" "ch.C ch.T ch.X gauge.0 ch.4 ch.0 ch.% "
K_RESET[5h]=$((EPOCHSECONDS + 9000))
kitty_gauge 5H 50 "$VIOLET" "$AMBER" 2h30m
spent5h() { tail -n +2 "$XDG_STATE_HOME/ficciones/usage/5h.log" | cut -d' ' -f2 | tr '\n' ' '; }
check "a window's chart keeps what was spent when" "$(spent5h)" "50 "
kitty_gauge 5H 12 "$VIOLET" "$GREEN"
kitty_gauge 5H 53 "$VIOLET" "$AMBER"
check "an idle session's older reading is not kept: what is spent only grows" "$(spent5h)" "50 53 "
K_RESET[5h]=$((EPOCHSECONDS - 9000))
kitty_gauge 5H 70 "$VIOLET" "$AMBER"
check "nor is a reading of the window before" "$(spent5h)" "50 53 "
K_RESET[5h]=$((EPOCHSECONDS + 9000 + 18000))
kitty_gauge 5H 4 "$VIOLET" "$GREEN"
check "a new window forgets the one before" "$(spent5h)" "4 "
check "a window's chart runs from its start to the moment: its last columns are the last reading" \
	"$(printf 'reset 2000\n1100 50\n' | awk -v W=10 -v H=10 -v mode=time -v start=1000 -v len=1000 -v at=1120 -v fill=F -v line=L -v track=t -v pace=p -f "$here/statusline-kitty/gauge.awk" | sed -n 6p)" ".......LLL"
check "no chart is in the red" "$K_REDX" ""
kitty_gauge WK 91 "$PINK" "$AMBER"
check "one at 80% or over is" "$([ -n "$K_REDX" ] && echo red)" red

kitty_blank
scene
check "the second row is all picture, four columns short of the edge" "$(cells "$ROOM2")" 116
check "the first row's is what its text leaves" "$(cells "$ROOM1")" 56
# shellcheck disable=SC2059  # the format is the mark's escape
check "and starts at the picture's column under it" "$(grep -c "$(printf "\\U$(sed -n 61p "$here/statusline-kitty/columns.txt")")" <<<"$ROOM1")" 1
check "the picture is two rows of cells" "$(size "$K_STATE/scene.rgba")" $((116 * 8 * 2 * 18 * 4))
built=$(queue)
check "its frames are well formed" "${built#* files, }" "bad=0"
check "it is sent whole, once" "$(sent T)" 1
scene
check "the same picture is not sent again" "$(queue)" "$built"
scene 47
check "a reading that moves writes over the room alone: she walks on" "$(sent T) $(grep -c 'X=1' "$K_STATE/queue")" "1 1"
check "and that is well formed" "$(queue)" "$((${built% files*} + 1)) files, bad=0"

# she is where frame 50 of what is playing puts her
read -r at x < <(sed -n 51p "$K_STATE/walk")
read -r began <"$K_STATE/walk"
K_NOW=$((began + at))
K_OID=abc1234 scene 47
check "nothing happens at the first commit she sees" "$(sent T)" 1
K_OID=def5678 scene 47
check "a new commit is a new plan" "$(sent T)" 2
read -r _ began < <(sed -n 2p "$K_STATE/walk")
check "which starts from where she was" "$((began - x < 6 && x - began < 6))" 1

for plan in "sit nap zoom patrol eat window scratch" "ball mouse fish glare alarm greet party"; do
	kitty_blank
	rm -f "$K_STATE/scene.key"
	K_REDX=40 K_PLAN=$plan kitty_scene 20 45
	check "she can $plan" "$(queue | cut -d' ' -f3) $(grep -c . "$K_STATE/walk" | awk '{ print ($1 > 50) }')" "bad=0 1"
done

placed() { grep -c "^$1 " "$K_STATE/places"; }
kitty_blank
K_AHEAD=3 scene
check "a paw print for every commit not yet pushed, and the window clear with no weather known" "$(placed paw) $(placed 'window.clear.\(day\|night\)')" "3 1"
mkdir -p "$tmp/cache/astal-shell"
echo "{\"code\": 63, \"at\": ${EPOCHSECONDS}000}" >"$tmp/cache/astal-shell/weather.json"
scene
check "a push wipes them, and the shell's rain is at the window" "$(placed paw) $(placed window.rain)" "0 1"
echo '{"code": 63, "at": 1000}' >"$tmp/cache/astal-shell/weather.json"
scene
check "a reading hours old is no weather" "$(placed window.rain)" 0
check "no mouse while the limits are barely spent" "$(placed mouse)" 0
spent() { # PERCENT: the picture with a limit that far spent; where the mouse is, from the hole
	: >"$K_STATE/gauges.art"
	: >"$K_STATE/gauges.at"
	K_N=0 K_GX=1 K_PAL='' K_REDX='' K_SPENT=0
	kitty_gauge WK "$1" "$PINK" "$AMBER"
	kitty_scene 20 45
	awk '$1 == "mouse" { m = $2 } $1 == "hole" { h = $2 } END { print (m == "" ? "none" : h - m) }' "$K_STATE/places"
}
check "the mouse comes further out the more of a limit is spent" "$(spent 40) $(spent 55) $(spent 75) $(($(spent 90) > 14))" "none 2 14 1"
kitty_blank
rm -f "$K_STATE/scene.key"
K_PLAN="eat sit nap" kitty_scene 20 45
check "her bowl is empty after she eats, and is filled again" "$(grep -c "$(printf '%s' "$K_STATE/s.bowl.empty.rgba" | base64 -w0)" "$K_STATE/queue" | awk '{ print ($1 > 0) }') $(tail -c 400 "$K_STATE/queue" | grep -c "$(printf '%s' "$K_STATE/s.bowl.empty.rgba" | base64 -w0 | cut -c1-60)")" "1 0"

kitty_blank
scene 95
check "at 90% she is on her back" "$(grep -c flopa <<<"$(ls "$K_STATE")") $(queue | cut -d' ' -f3)" "1 bad=0"
K_COLS=10 scene
check "no picture in a terminal too narrow for one" "$ROOM1$ROOM2" ""
exit $fail
