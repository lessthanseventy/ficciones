# shellcheck shell=bash
# The bar's pictures, where the terminal is kitty: each gauge a sparkline and, in the columns the
# bar leaves free, a room a tiger walks about in. The tiger fattens and the room fills with
# things as the context does. Claude Code passes none of kitty's own escape codes on, so a
# picture is sent to the terminal itself and placed by the Unicode placeholder cells the bar
# prints (kitty's graphics protocol, "Unicode placeholders"); kitty runs the animation.
# Sourced by statusline-bar.sh, whose palette and input it reads.

KDIR=$(dirname "${BASH_SOURCE[0]}")
K_CELL=$'\xf4\x8e\xbb\xae'
K_ROW=($'\xcc\x85' $'\xcc\x8d')
# image ids are the 256-colour foregrounds of the cells
declare -A K_ID=([room]=201 [ctx]=202 [5h]=203 [wk]=204 [fab]=205)
declare -A K_LEN=([5h]=18000 [wk]=604800 [fab]=604800)
# when each window ends, in epoch seconds: the bar fills it in
declare -A K_RESET=()

rgba() {
	local h="${1#\#}"
	printf '%d,%d,%d,%d' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}" "${2:-255}"
}
gfx() { printf '\033_G%s\033\134' "$1"; }
# kitty_cells ID COLUMNS ROW
kitty_cells() {
	local s=$K_CELL${K_ROW[$3]} i
	for ((i = 1; i < $2; i++)); do s+=$K_CELL; done
	printf '\033[38;5;%dm%s\033[39m' "$1" "$s"
}

# kitty_start SESSION: the terminal, its cells in pixels, and this session's scratch directory.
# The status line has no terminal of its own: the nearest ancestor's is Claude Code's.
kitty_start() {
	local pid=$PPID t="?" size geom rows cols xp yp
	while [ "$t" = "?" ] && [ "${pid:-0}" -gt 1 ]; do
		K_PID=$pid
		read -r t pid < <(ps -o tty=,ppid= -p "$pid") || return 1
	done
	K_TTY=/dev/$t
	[ "$t" != "?" ] && [ -w "$K_TTY" ] || return 1
	K_STATE=${XDG_RUNTIME_DIR:-/tmp}/statusline-kitty/${1:-none}
	mkdir -p "$K_STATE" || return 1
	size=$(stty size <"$K_TTY" 2>/dev/null) || return 1
	geom="$K_TTY $K_PID $size"
	if [ "$(cat "$K_STATE/term" 2>/dev/null)" != "$geom" ]; then
		# another terminal, or another size of this one: nothing sent before is known to be there
		rm -f "$K_STATE"/*.rgba "$K_STATE"/room.key
		kitty +runpy 'import fcntl, termios, struct; print(*struct.unpack("HHHH", fcntl.ioctl(0, termios.TIOCGWINSZ, bytes(8))))' \
			<"$K_TTY" >"$K_STATE/geom" 2>/dev/null || return 1
		printf '%s\n' "$geom" >"$K_STATE/term"
	fi
	read -r rows cols xp yp <"$K_STATE/geom" || return 1
	[ "${cols:-0}" -gt 0 ] && [ "${xp:-0}" -gt 0 ] || return 1
	K_COLS=$cols K_CW=$((xp / cols)) K_CH=$((yp / rows))
	[ "$K_CW" -gt 0 ] && [ "$K_CH" -gt 0 ] || return 1
	: >"$K_STATE/queue"
}

# kitty_gauge LABEL PCT LEVEL-HEX: the cells of the gauge's sparkline, its picture queued where it changed
kitty_gauge() {
	local name=${1,,} p=$2 id log k w h mode=cols start=0 len f
	id=${K_ID[$name]} len=${K_LEN[$name]:-}
	if [ "$name" = ctx ]; then
		log=$K_STATE/ctx.log
	else
		log=${XDG_STATE_HOME:-$HOME/.local/state}/ficciones/usage/$name.log
		mkdir -p "${log%/*}"
	fi
	k=$((K_CH / 8))
	[ "$k" -lt 1 ] && k=1
	w=$((BARW * K_CW / k)) h=$((K_CH / k))
	if [ -n "$len" ] && [ -n "${K_RESET[$name]:-}" ]; then
		mode=time start=$((${K_RESET[$name]} - len))
		# a line from before this window is the last window's
		[ -r "$log" ] && read -r f _ <"$log" && [ "${f:-0}" -lt "$start" ] && : >"$log"
		[ "$(tail -n1 "$log" 2>/dev/null | cut -d' ' -f2)" = "$p" ] || printf '%s %s\n' "$EPOCHSECONDS" "$p" >>"$log"
	else
		[ "$(tail -n1 "$log" 2>/dev/null)" = "$p" ] || printf '%s\n' "$p" >>"$log"
		f=$(tail -n "$w" "$log") && printf '%s\n' "$f" >"$log"
	fi
	LC_ALL=C awk -v W="$w" -v H="$h" -v k="$k" -v top=$((K_CH - h * k)) -v right=$((BARW * K_CW - w * k)) \
		-v mode="$mode" -v start="$start" -v len="${len:-1}" -v at="$EPOCHSECONDS" \
		-v fill="$(rgba "$3" 110)" -v line="$(rgba "$3")" -v track="$(rgba "${PALETTE_AMBERDIM:-7A5500}")" -v pace="$(rgba "${PALETTE_DIM:-BB9D53}")" \
		-f "$KDIR/gauge.awk" "$log" >"$K_STATE/$name.new"
	if ! cmp -s "$K_STATE/$name.new" "$K_STATE/$name.rgba"; then
		mv -f "$K_STATE/$name.new" "$K_STATE/$name.rgba"
		gfx "a=T,U=1,q=2,i=$id,f=32,s=$((BARW * K_CW)),v=$K_CH,c=$BARW,r=1,t=f;$(printf '%s' "$K_STATE/$name.rgba" | base64 -w0)" >>"$K_STATE/queue"
	fi
	kitty_cells "$id" "$BARW" 0
}

# what gathers in the room, in the order it arrives: THING PERCENT-ACROSS
K_THINGS=(box 78 books 14 mug 52 paper 33 plant 90 crumple 6 yarn 64 bottle 24 pizza 42)

# kitty_room WIDTH1 WIDTH2 CTX: ROOM1 and ROOM2, what follows the bar's two rows to show the
# room at the right edge; the room is built again and queued where it would look different
# shellcheck disable=SC2034  # ROOM1 and ROOM2 are the bar's to read
kitty_room() {
	local wide=$(($1 > $2 ? $1 : $2)) ctx=${3:-0} rc k aw ah fat things mood=walk key
	ROOM1='' ROOM2=''
	# two columns are Claude Code's margin, two are kept clear of the edge, two part bar and room
	rc=$(((K_COLS - 6 - wide) / 4 * 4))
	[ "$rc" -gt 48 ] && rc=48
	[ "$rc" -ge 8 ] || return 0
	k=$((K_CH / 8))
	[ "$k" -lt 1 ] && k=1
	aw=$((rc * K_CW / k)) ah=$((2 * K_CH / k))
	fat=$((ctx / 25))
	[ "$fat" -gt 3 ] && fat=3
	[ "$ctx" -ge 90 ] && mood=flop
	things=$((ctx / 10))
	[ "$things" -gt 9 ] && things=9
	key="$rc $K_CW $K_CH $fat $mood $things ${PALETTE_AMBER:-} ${PALETTE_INK:-}"
	if [ "$(cat "$K_STATE/room.key" 2>/dev/null)" != "$key" ]; then
		room_build >>"$K_STATE/queue" && printf '%s\n' "$key" >"$K_STATE/room.key"
	fi
	printf -v ROOM1 '%*s%s' $((K_COLS - 4 - rc - $1)) '' "$(kitty_cells "${K_ID[room]}" "$rc" 0)"
	printf -v ROOM2 '%*s%s' $((K_COLS - 4 - rc - $2)) '' "$(kitty_cells "${K_ID[room]}" "$rc" 1)"
}

# The room's picture and its frames, as graphics commands on stdout. Frame 1 is the room and
# what is in it; every other frame is frame 1 with the tiger drawn over it.
room_build() {
	local id=${K_ID[room]} pw=$((rc * K_CW)) ph=$((2 * K_CH)) top pal n=1 x i name gap
	local -A SW SH SF
	top=$((ph - ah * k))
	pal="o=$(rgba "$AMBER") x=$(rgba "$INK") e=$(rgba "$GREEN") w=$(rgba "${PALETTE_GREY:-C7C7C7}") n=$(rgba "$PINK")"
	pal+=" z=$(rgba "$CYAN") b=$(rgba "${PALETTE_DIM:-BB9D53}") d=$(rgba "${PALETTE_AMBERDIM:-7A5500}") p=$(rgba "$PINK")"
	pal+=" c=$(rgba "$CYAN") g=$(rgba "$GREEN") v=$(rgba "$VIOLET") t=$(rgba "${PALETTE_AMBERDIM:-7A5500}")"
	# draw NAME [FLIP]: the drawing as a file kitty reads, its size and its path remembered
	draw() {
		local f="$K_STATE/s.$1${2:+.flip}.rgba"
		LC_ALL=C awk -v name="$1" -v pal="$pal" -v k="$k" -v flip="${2:-0}" -v dims="$K_STATE/dims" -f "$KDIR/pix.awk" "$KDIR/art.txt" >"$f"
		read -r "SW[$1]" "SH[$1]" <"$K_STATE/dims" || return 1
		SF[$1${2:+.flip}]=$(printf '%s' "$f" | base64 -w0)
	}
	# put HOW NAME X [UP]: the drawing X art pixels across and UP above the floor, as a new frame or over one
	put() {
		local s=${2%.flip}
		gfx "a=f,q=2,i=$id,f=32,s=$((SW[$s] * k)),v=$((SH[$s] * k)),x=$(($3 * k)),y=$((top + (ah - 1 - SH[$s] - ${4:-0}) * k)),$1,t=f;${SF[$2]}"
	}
	frame() {
		put "c=1,z=$1" "${@:2}"
		n=$((n + 1))
	}

	LC_ALL=C awk -v w="$pw" -v h="$ph" -v floor="$k" -v c="$(rgba "${PALETTE_AMBERDIM:-7A5500}")" 'BEGIN {
		split(c, q, ","); for (i = 0; i < w; i++) { air = air sprintf("%c%c%c%c", 0, 0, 0, 0); ground = ground sprintf("%c%c%c%c", q[1], q[2], q[3], q[4]) }
		for (y = 0; y < h; y++) printf "%s", (y >= h - floor ? ground : air) }' >"$K_STATE/room.rgba"
	gfx "a=T,U=1,q=2,i=$id,f=32,s=$pw,v=$ph,c=$rc,r=2,t=f;$(printf '%s' "$K_STATE/room.rgba" | base64 -w0)"
	for ((i = 0; i < things; i++)); do
		name=${K_THINGS[i * 2]}
		draw "$name" || return 1
		put r=1 "$name" $(((aw - SW[$name]) * K_THINGS[i * 2 + 1] / 100))
	done
	if [ "$things" -ge 7 ]; then
		draw web || return 1
		put r=1 web 0 $((ah - 1 - SH[web]))
	fi

	draw z && draw zs || return 1
	if [ "$mood" = flop ]; then
		# too full to get up: on its back, breathing
		draw flopa && draw flopb || return 1
		x=$(((aw - SW[flopa]) / 2))
		frame 1100 flopa "$x"
		frame 1100 flopb "$x"
		put "r=$n" zs $((x + SW[flopa])) $((SH[flopa] + 1))
		frame 1100 flopa "$x"
		frame 1100 flopb "$x"
		put "r=$n" z $((x + SW[flopa] + 2)) $((SH[flopa] + 2))
	else
		local a=walka.$fat b=walkb.$fat sit=sit.$fat sleep=sleep.$((fat / 2 * 2)) step=0 far nap
		draw "$a" && draw "$b" && draw "$a" 1 && draw "$b" 1 && draw "$sit" && draw "$sleep" 1 || return 1
		# a fatter tiger is a slower one
		gap=$((130 + fat * 35)) far=$((aw - SW[$a] - 1)) nap=$((aw * 35 / 100))
		walk() { # FROM TO [FLIP]
			local d=$(($2 > $1 ? 2 : -2))
			for ((x = $1; d > 0 ? x <= $2 : x >= $2; x += d)); do
				step=$((1 - step))
				if [ "$step" = 1 ]; then frame "$gap" "$a${3:+.flip}" "$x"; else frame "$gap" "$b${3:+.flip}" "$x"; fi
			done
		}
		walk 1 "$far"
		frame 1800 "$sit" $((far + SW[$a] - SW[$sit]))
		walk "$far" "$nap" 1
		for i in 1 2; do
			frame 900 "$sleep.flip" "$nap"
			frame 900 "$sleep.flip" "$nap"
			put "r=$n" zs "$nap" $((SH[$sleep] + 1))
			frame 900 "$sleep.flip" "$nap"
			put "r=$n" zs "$nap" $((SH[$sleep] + 1))
			put "r=$n" z $((nap + 3)) $((SH[$sleep] + 4))
		done
		walk "$nap" 1 1
		frame 1200 "$sit" 1
	fi
	# frame 1 is the room with nobody in it: never shown
	gfx "a=a,q=2,i=$id,r=1,z=-1"
	gfx "a=a,q=2,i=$id,s=3,v=1"
}

kitty_flush() { [ -s "$K_STATE/queue" ] && cat "$K_STATE/queue" >"$K_TTY"; }
