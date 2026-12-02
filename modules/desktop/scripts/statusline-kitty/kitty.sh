# shellcheck shell=bash
# The bar's picture, where the terminal is kitty: under the bar's first row and beside it, the
# room of Nina, a black cat in a tiara, as wide as the terminal. Each gauge is a chart on its
# back wall; Nina fattens and the room fills with things as the context does, the window and the
# lamp keep the hour, and what she does is a plan drawn again every quarter of an hour and
# broken into by what happens (a commit, a conflict, a chart going red). Its wall and floor are
# the theme's violet and pink: a black cat needs a wall that is not. Claude Code passes none of
# kitty's own escape codes on, so the picture is sent to the terminal itself and placed by the
# Unicode placeholder cells the bar prints (kitty's graphics protocol, "Unicode placeholders");
# kitty runs the animation.
# Sourced by statusline-bar.sh, whose palette and input it reads.

KDIR=$(dirname "${BASH_SOURCE[0]}")
K_CELL=$'\xf4\x8e\xbb\xae'
K_ROW=($'\xcc\x85' $'\xcc\x8d')
# the image id is the 256-colour foreground of the cells
K_ID=201
declare -A K_LEN=([5h]=18000 [wk]=604800 [fab]=604800)
# when each window ends, in epoch seconds: the bar fills it in
declare -A K_RESET=()
# what the bar knows that she answers to: the commit and the state of the checkout, the lines
# changed, the commits not yet pushed
K_OID='' K_GIT='' K_LINES=0 K_AHEAD=0
# what the room always has, where it is at least MIN art pixels wide: THING PERCENT-ACROSS MIN
# and whether it stands on the floor, lies in it, hangs on the wall or from the ceiling
K_HOME=(rug 46 160 in bed 24 40 floor bowl 57 70 floor window 46 100 wall hole 100 100 floor
	post 80 140 floor ball 38 150 floor lamp 4 180 floor chandelier 62 200 ceiling tank 65 220 floor
	shelf 72 240 wall bookcase 10 280 floor frame 17 300 wall vanity 33 340 floor palm 93 360 floor
	clock 54 200 wall calendar 40 300 wall)
# where the clock's hand ends at each hour, across and down its face
K_HAND_X=(3 4 5 5 5 4 3 2 1 1 1 2)
K_HAND_Y=(1 1 2 3 4 5 5 5 4 3 2 1)
# what gathers in it, in the order it arrives: THING PERCENT-ACROSS
K_THINGS=(box 75 books 15 mug 52 paper 36 plant 88 crumple 7 yarn 61 bottle 20 pizza 42)

rgba() {
	local h="${1#\#}"
	printf '%d,%d,%d,%d' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}" "${2:-255}"
}
gfx() { printf '\033_G%s\033\134' "$1"; }
# mix HEX OVER-HEX PERCENT: that much of the first colour over the second
mix() {
	local a="${1#\#}" b="${2#\#}" i s=''
	for i in 0 2 4; do printf -v s '%s%02X' "$s" $(((0x${a:i:2} * $3 + 0x${b:i:2} * (100 - $3)) / 100)); done
	printf '%s' "$s"
}
K_WALL=$(mix "$VIOLET" 000000 42)
# rnd N: R, a number under N, the next of a series K_RND seeds
rnd() {
	K_RND=$(((K_RND * 1103515245 + 12345) & 0x7fffffff))
	R=$(((K_RND >> 16) % $1))
}
# clock: NOW, the moment in milliseconds, or the one a test gives as K_NOW
clock() {
	NOW=${EPOCHREALTIME/[.,]/}
	NOW=${K_NOW:-$((NOW / 1000))}
}
# kitty_cells COLUMNS ROW [FROM]: that many of the picture's cells in one of its rows, from its
# column FROM. columns.txt is kitty's table of the marks that number a cell's column.
kitty_cells() {
	local s=$K_CELL${K_ROW[$2]} i
	# shellcheck disable=SC2059  # the format is the mark's escape
	[ "${3:-0}" -gt 0 ] && s+=$(printf "\\U$(sed -n "$(($3 + 1))p" "$KDIR/columns.txt")")
	for ((i = 1; i < $1; i++)); do s+=$K_CELL; done
	printf '\033[38;5;%dm%s\033[39m' "$K_ID" "$s"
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
		rm -f "${K_STATE:?}"/*.rgba "${K_STATE:?}/scene.key" "${K_STATE:?}/walk"
		kitty +runpy 'import fcntl, termios, struct; print(*struct.unpack("HHHH", fcntl.ioctl(0, termios.TIOCGWINSZ, bytes(8))))' \
			<"$K_TTY" >"$K_STATE/geom" 2>/dev/null || return 1
		printf '%s\n' "$geom" >"$K_STATE/term"
	fi
	read -r rows cols xp yp <"$K_STATE/geom" || return 1
	[ "${cols:-0}" -gt 0 ] && [ "${xp:-0}" -gt 0 ] || return 1
	K_COLS=$cols K_CW=$((xp / cols)) K_CH=$((yp / rows))
	[ "$K_CW" -gt 0 ] && [ "$K_CH" -gt 0 ] || return 1
	kitty_blank
}

# kitty_blank: nothing queued, no chart on the wall
kitty_blank() {
	K_N=0 K_GX=1 K_PAL='' K_REDX='' K_SPENT=0
	: >"$K_STATE/queue" && : >"$K_STATE/gauges.art" && : >"$K_STATE/gauges.at"
}

# text STRING X UP LETTER: the string in the picture's own letters, in that colour; K_X is where it ends
text() {
	local i c
	K_X=$2
	for ((i = 0; i < ${#1}; i++)); do
		c=${1:i:1}
		[ "$c" = " " ] || printf 'ch.%s %d %d %s\n' "$c" "$K_X" "$3" "$4" >>"$K_STATE/${K_OUT:-gauges.at}"
		K_X=$((K_X + 4))
		[ "$c" = m ] && K_X=$((K_X + 2))
	done
	return 0
}

# kitty_gauge LABEL PCT LABEL-HEX LEVEL-HEX [TIME-LEFT]: the next chart on the wall, its name
# before it and its reading after
kitty_gauge() {
	local name=${1,,} p=$2 log k w mode=cols start=0 len f was i=$K_N fills=ABCD
	len=${K_LEN[$name]:-}
	if [ "$name" = ctx ]; then
		log=$K_STATE/ctx.log
	else
		log=${XDG_STATE_HOME:-$HOME/.local/state}/ficciones/usage/$name.log
		mkdir -p "${log%/*}"
	fi
	k=$((K_CH / 8))
	[ "$k" -lt 1 ] && k=1
	w=$((BARW * K_CW / k))
	if [ -n "$len" ] && [ -n "${K_RESET[$name]:-}" ]; then
		mode=time start=$((${K_RESET[$name]} - len))
		# The log is one window's, its first line when that ends. Every session writes it, and one
		# left idle still holds an old reading: what is spent in a window only grows, so a reading
		# under the last, or of a window before, is such a one and is not kept. The hour is for a
		# window's end told a second apart.
		f=0
		[ -r "$log" ] && read -r was f <"$log" && [ "$was" = reset ] || f=0
		if [ "${K_RESET[$name]}" -gt $((f + 3600)) ]; then
			printf 'reset %s\n%s %s\n' "${K_RESET[$name]}" "$EPOCHSECONDS" "$p" >"$log"
		elif [ "${K_RESET[$name]}" -ge $((f - 3600)) ] && [ "$p" -gt "$(tail -n1 "$log" | cut -d' ' -f2)" ]; then
			printf '%s %s\n' "$EPOCHSECONDS" "$p" >>"$log"
		fi
	else
		[ "$(tail -n1 "$log" 2>/dev/null)" = "$p" ] || printf '%s\n' "$p" >>"$log"
		f=$(tail -n "$w" "$log") && printf '%s\n' "$f" >"$log"
	fi
	# the chart's own letters: its name's colour, its level's, and the level's under the line
	K_PAL+=" $((i + 1))=$(rgba "$3") $((i + 5))=$(rgba "$4") ${fills:i:1}=$(rgba "$(mix "$4" "$K_WALL" 43)")"
	{
		echo "== gauge.$i"
		LC_ALL=C awk -v W="$w" -v H=$((K_CH / k)) -v mode="$mode" -v start="$start" -v len="${len:-1}" -v at="$EPOCHSECONDS" \
			-v fill="${fills:i:1}" -v line=$((i + 5)) -v track=f -v pace=b -f "$KDIR/gauge.awk" "$log"
	} >>"$K_STATE/gauges.art"
	text "$1" "$K_GX" 1 $((i + 1))
	# the first chart in the red is the one she glares at
	[ "$p" -ge 80 ] && [ -z "$K_REDX" ] && K_REDX=$((K_X + 1))
	# the most spent of the limits is what emboldens the mouse
	[ "$name" != ctx ] && [ "$p" -gt "$K_SPENT" ] && K_SPENT=$p
	# its track is the floor
	printf 'gauge.%d %d -1 -\n' "$i" $((K_X + 1)) >>"$K_STATE/gauges.at"
	text "$(printf '%3d%%' "$p")" $((K_X + w + 3)) 1 $((i + 5))
	# as wide as the longest time left, so the room does not shift as one shortens
	[ -n "${5:-}" ] && text "$5" $((K_X + 2)) 1 b && K_X=$((K_X - ${#5} * 4 + 22))
	K_N=$((i + 1)) K_GX=$((K_X + 6))
}

# kitty_scene WIDTH CTX: ROOM1 and ROOM2, what follows the bar's first row, WIDTH columns of
# text, and what is its second, to show the picture. The picture is sent where it would look
# different: all of it where what Nina does would, else only what she walks in front of.
# shellcheck disable=SC2034  # ROOM1 and ROOM2 are the bar's to read
kitty_scene() {
	local from=$1 ctx=${2:-0} rc k aw ah ax rs rw fat things mood=walk sky=day hour slot key i name x up pal
	local react='' start='' pw ph bunting=PV R=0 code weather=clear dull=''
	local -a hangs=(hang.star hang.heart hang.gem flag)
	local -a was is
	local -A SW SH AT
	ROOM1='' ROOM2=''
	# two columns are Claude Code's margin, two are kept clear of the edge
	rc=$((K_COLS - 4))
	[ "$rc" -ge 8 ] || return 0
	k=$((K_CH / 8))
	[ "$k" -lt 1 ] && k=1
	aw=$((rc * K_CW / k)) ah=$((2 * K_CH / k)) pw=$((rc * K_CW)) ph=$((2 * K_CH))
	# the bar's first row hides the picture's as far as ax; the room is what is right of that and of the charts
	ax=$(((from * K_CW + k - 1) / k))
	rs=$((K_GX > ax ? K_GX : ax)) rw=$((aw - rs))
	[ "$rw" -lt 0 ] && rw=0
	fat=$((ctx / 25))
	[ "$fat" -gt 3 ] && fat=3
	[ "$ctx" -ge 90 ] && mood=flop
	things=$((ctx / 10))
	[ "$things" -gt 9 ] && things=9
	printf -v hour '%(%-H)T' -1

	{ [ "$hour" -lt 7 ] || [ "$hour" -ge 19 ]; } && sky=night
	{ [ "$hour" -lt 6 ] || [ "$hour" -ge 23 ]; } && [ "$mood" = walk ] && mood=asleep
	slot=${K_SEED:-$((EPOCHSECONDS / 900))}
	# the weather out of the window is the desktop shell's last reading, a WMO code, while it is fresh
	code=$(jq -r 'select(now - (.at // 0) / 1000 < 10800) | .code // empty' "${XDG_CACHE_HOME:-$HOME/.cache}/astal-shell/weather.json" 2>/dev/null)
	case ${code:-0} in
	2 | 3 | 4[0-9]) weather=cloud ;;
	7[0-9] | 85 | 86) weather=snow ;;
	5[0-9] | 6[0-9] | 8[0-9] | 9[0-9]) weather=rain ;;
	esac
	[ "$weather" = clear ] && weather=clear.$sky || dull=1
	while read -r name x up; do SW[$name]=$x SH[$name]=$up; done < <(awk '
		$1 == "==" { n = $2; next } n != "" && NF { w[n] = length($0); h[n]++ } END { for (n in w) print n, w[n], h[n] }' "$KDIR/art.txt")

	cp "$K_STATE/gauges.at" "$K_STATE/places" || return 1
	# place NAME PERCENT [UP] [AS]: that far across the room, where it is remembered as AS
	place() {
		AT[${4:-$1}]=$((rs + (rw - SW[$1]) * $2 / 100))
		printf '%s %d %d -\n' "$1" "${AT[${4:-$1}]}" "${3:-0}" >>"$K_STATE/places"
	}
	# a moulding along the top of what the bar's first row leaves to see, and what hangs from it:
	# the same from one repaint to the next, and no two stretches of it alike
	for ((x = ax; x < aw; x += 10)); do printf 'string %d %d q\n' "$x" $((ah - 2)) >>"$K_STATE/places"; done
	K_RND=11
	for ((x = ax + 6; x < aw - 16; x += 14 + R)); do
		rnd 4
		name=${hangs[R]}
		rnd 2
		if [ "$name" = flag ]; then
			for i in 0 5 10; do printf 'flag %d %d %s\n' $((x + i)) $((ah - 5)) "${bunting:R:1}" >>"$K_STATE/places"; done
		else
			printf '%s %d %d %s\n' "$name" "$x" $((ah - 2 - SH[$name])) "${bunting:R:1}" >>"$K_STATE/places"
		fi
		rnd 34
	done
	# a paw print for every commit not yet pushed: a push wipes the floor
	for ((i = 0; i < K_AHEAD && i < 30 && i < rw / 9 - 1; i++)); do
		printf 'paw %d %d q\n' $((rs + 6 + i * 9)) $((i % 2)) >>"$K_STATE/places"
	done
	for ((i = 0; i < ${#K_HOME[@]}; i += 4)); do
		name=${K_HOME[i]} up=0
		[ "$rw" -ge "${K_HOME[i + 2]}" ] || continue
		case $name in
		lamp) name=lamp.$sky ;;
		window) name=window.$weather ;;
		esac
		case ${K_HOME[i + 3]} in
		in) up=-1 ;;
		wall) up=$((ah - 6 - SH[$name])) ;;
		ceiling) up=$((ah - 2 - SH[$name])) ;;
		esac
		[ "$up" -lt -1 ] && up=0
		place "$name" "${K_HOME[i + 1]}" "$up" "${K_HOME[i]}"
	done
	if [ -n "${AT[clock]:-}" ]; then
		up=$((ah - 6 - SH[clock])) i=$((hour % 12))
		printf 'dot %d %d x\n' $((AT[clock] + K_HAND_X[i])) $((up + 6 - K_HAND_Y[i])) \
			$((AT[clock] + (3 + K_HAND_X[i] + (K_HAND_X[i] > 3)) / 2)) $((up + 6 - (3 + K_HAND_Y[i] + (K_HAND_Y[i] > 3)) / 2)) >>"$K_STATE/places"
	fi
	# the mouse: at its hole from half a limit spent, out of it from 70%, at her bowl from 85%
	if [ -n "${AT[hole]:-}" ] && [ "$K_SPENT" -ge 50 ]; then
		if [ "$K_SPENT" -ge 85 ] && [ -n "${AT[bowl]:-}" ]; then
			printf 'mouse %d 0 -\n' $((AT[bowl] + SW[bowl] + 1)) >>"$K_STATE/places"
		elif [ "$K_SPENT" -ge 70 ]; then
			printf 'mouse %d 0 -\n' $((AT[hole] - 14)) >>"$K_STATE/places"
		else
			printf 'mouse %d 0 -\nhole %d 0 -\n' $((AT[hole] - 2)) "${AT[hole]}" >>"$K_STATE/places"
		fi
	fi
	if [ -n "${AT[calendar]:-}" ]; then
		printf -v name '%(%d)T' -1
		K_OUT=places text "$name" $((AT[calendar] + 2)) $((ah - 6 - SH[calendar] + 1)) x
	fi
	for ((i = 0; i < things; i++)); do place "${K_THINGS[i * 2]}" "${K_THINGS[i * 2 + 1]}"; done
	[ "$things" -ge 7 ] && printf 'web %d %d -\n' "$ax" $((ah - 1 - SH[web])) >>"$K_STATE/places"

	pal="o=$(rgba "$AMBER") x=$(rgba "$INK") e=$(rgba "$GREEN") w=$(rgba "${PALETTE_GREY:-C7C7C7}") n=$(rgba "$PINK")"
	pal+=" z=$(rgba "$CYAN") b=$(rgba "${PALETTE_DIM:-BB9D53}") d=$(rgba "${PALETTE_AMBERDIM:-7A5500}") p=$(rgba "$PINK")"
	pal+=" c=$(rgba "$CYAN") g=$(rgba "$GREEN") v=$(rgba "$VIOLET") t=$(rgba "${PALETTE_GREY:-C7C7C7}")"
	pal+=" W=$(rgba "$K_WALL") f=$(rgba "$PINK") q=$(rgba "$(mix "$PINK" "$K_WALL" 35)")"
	pal+=" a=$(rgba "$(mix "$CYAN" FFFFFF 55)")"
	# the sky: a night's, a dull day's, a clear day's
	if [ "$sky" = night ]; then
		pal+=" s=$(rgba "$(mix "$CYAN" 000000 28)")"
	elif [ -n "$dull" ]; then
		pal+=" s=$(rgba "$(mix "$CYAN" 707070 30)")"
	else
		pal+=" s=$(rgba "$(mix "$CYAN" FFFFFF 55)")"
	fi
	pal+=" P=$(rgba "$(mix "$PINK" "$K_WALL" 55)") V=$(rgba "$(mix "$VIOLET" "$K_WALL" 45)")"
	LC_ALL=C awk -v W="$aw" -v H="$ah" -v k="$k" -v top=$((ph - ah * k)) -v right=$((pw - aw * k)) \
		-v floor=f -v wall=W -v dot=q -v dado=$((K_CH / k)) \
		-v pal="$pal$K_PAL" -v places="$K_STATE/places" -f "$KDIR/scene.awk" \
		"$KDIR/art.txt" "$K_STATE/gauges.art" "$K_STATE/places" >"$K_STATE/scene.new" || return 1

	# what has happened since the bar was last drawn, and what she makes of it
	is=("${K_OID:--}" "${K_GIT:--}" "${K_REDX:+red}" "$K_LINES" "$EPOCHSECONDS")
	is[2]=${is[2]:--}
	if [ -r "$K_STATE/last" ] && read -r -a was <"$K_STATE/last" && [ "${#was[@]}" = 5 ]; then
		if [ "${is[1]}" != - ] && [ "${was[1]}" = - ]; then
			react=alarm
		elif [ "${is[0]}" != "${was[0]}" ] && [ "${is[0]}" != - ] && [ "${was[0]}" != - ] && [ "${is[1]}" = - ]; then
			react=party
		elif [ "${is[2]}" = red ] && [ "${was[2]}" = - ]; then
			react=glare
		elif [ $((is[3] - was[3])) -ge 50 ]; then
			react=ball
		elif [ $((is[4] - was[4])) -ge 600 ]; then
			react=greet
		fi
	fi
	printf '%s\n' "${is[*]}" >"$K_STATE/last"

	key="$rc $K_CW $K_CH $fat $mood $ax $rs $slot ${is[2]} $pal"
	if [ -n "$react" ] || [ "$(cat "$K_STATE/scene.key" 2>/dev/null)" != "$key" ]; then
		# where she is by now in what kitty is playing: the next plan starts from there
		if [ -s "$K_STATE/walk" ]; then
			clock
			start=$(awk -v now="$NOW" 'NR == 1 { t0 = $1; next } { T[NR] = $1; X[NR] = $2 }
				END { if (NR < 2) exit; e = (now - t0) % (T[NR] + 200); for (i = 2; i <= NR && T[i] <= e; i++) x = X[i]; print x }' "$K_STATE/walk")
		fi
		mv -f "$K_STATE/scene.new" "$K_STATE/scene.rgba"
		nina_build >>"$K_STATE/queue" && printf '%s\n' "$key" >"$K_STATE/scene.key"
	elif ! cmp -s "$K_STATE/scene.new" "$K_STATE/scene.rgba"; then
		mv -f "$K_STATE/scene.new" "$K_STATE/scene.rgba"
		# frame 1 alone, written over: Nina's frames are drawn over it and she carries on
		gfx "a=f,q=2,i=$K_ID,f=32,s=$pw,v=$ph,r=1,X=1,t=f;$(printf '%s' "$K_STATE/scene.rgba" | base64 -w0)" >>"$K_STATE/queue"
	fi
	ROOM2=$(kitty_cells "$rc" 1)
	[ "$from" -lt "$rc" ] && [ "$from" -lt "$(wc -l <"$KDIR/columns.txt")" ] && ROOM1=$(kitty_cells $((rc - from)) 0 "$from")
	return 0
}

# The picture and its frames, as graphics commands on stdout. Frame 1 is the room with nobody
# in it; every other frame is frame 1 with Nina, and what she is after, drawn over it. The file
# walk keeps when it began and where she is at each moment of it.
# shellcheck disable=SC2329  # what she does is called by its name
nina_build() {
	local top=$((ph - ah * k)) n=1 gh=$((K_CH / k)) T=0 X=0 F='' SX step=0 fed=0 coat s
	local -A SF
	# her coat: the letters her drawings share with the room's are black on her
	coat="o=$(rgba "$INK") u=$(rgba "$(mix "$GREEN" "$INK" 22)") e=$(rgba "$GREEN") n=$(rgba "$PINK")"
	coat+=" y=$(rgba "$AMBER") p=$(rgba "$PINK") z=$(rgba "$CYAN") v=$(rgba "$VIOLET") t=$(rgba "${PALETTE_GREY:-C7C7C7}") W=$(rgba "$K_WALL")"
	# draw NAME [FLIP]: the drawing as a file kitty reads, its path remembered
	draw() {
		local f="$K_STATE/s.$1${2:+.flip}.rgba"
		LC_ALL=C awk -v name="$1" -v pal="$coat" -v k="$k" -v flip="${2:-0}" -f "$KDIR/pix.awk" "$KDIR/art.txt" >"$f" || return 1
		SF[$1${2:+.flip}]=$(printf '%s' "$f" | base64 -w0)
	}
	# put HOW NAME X [UP]: the drawing X art pixels across and UP above the floor, as a new frame or over one
	put() {
		local s=${2%.flip} up=${4:-0}
		[ "$up" -gt $((ah - 1 - SH[$s])) ] && up=$((ah - 1 - SH[$s]))
		gfx "a=f,q=2,i=$K_ID,f=32,s=$((SW[$s] * k)),v=$((SH[$s] * k)),x=$(($3 * k)),y=$((top + (ah - 1 - SH[$s] - up) * k)),$1,t=f;${SF[$2]}"
	}
	# frame MS NAME X [UP]: the next frame, shown that long
	frame() {
		put "c=1,z=$1" "${@:2}"
		n=$((n + 1))
		printf '%d %d\n' "$T" "$X" >>"$K_STATE/walk.new"
		T=$((T + $1))
		[ "$fed" = 0 ] || put "r=$n" bowl.empty "${AT[bowl]}"
	}
	# over NAME X [UP]: drawn over the frame just made
	over() { put "r=$n" "$@"; }

	clock
	printf '%d\n' "$NOW" >"$K_STATE/walk.new"
	gfx "a=T,U=1,q=2,i=$K_ID,f=32,s=$pw,v=$ph,c=$rc,r=2,t=f;$(printf '%s' "$K_STATE/scene.rgba" | base64 -w0)"
	for s in z zs heart bang blink mouse ball unball bowl.empty; do draw "$s" || return 1; done
	if [ "$mood" = flop ]; then
		# too full to get up: on her back, breathing
		draw flopa && draw flopb || return 1
		X=$((rw >= SW[flopa] + 4 ? rs : 0))
		X=$((X + (aw - X - SW[flopa]) / 2))
		frame 1100 flopa "$X"
		frame 1100 flopb "$X"
		over zs $((X + SW[flopa])) $((SH[flopa] + 1))
		frame 1100 flopa "$X"
		frame 1100 flopb "$X"
		over z $((X + SW[flopa] + 2)) $((SH[flopa] + 2))
	else
		local a=walka.$fat b=walkb.$fat sit=sit.$fat sleep=sleep.$((fat / 2 * 2)) lo=1 open far gap nap bunk=0 i j act
		local -a acts
		draw "$a" && draw "$b" && draw "$a" 1 && draw "$b" 1 && draw "$sit" && draw "$sleep" 1 || return 1
		far=$((aw - SW[$a] - 1))
		# too tall to pass under the bar's first row, she keeps to what is right of it, where that is room
		# enough; sitting, she is too tall for it at any size
		open=$((ax + 1))
		[ "$open" -gt "$far" ] && open=$far
		[ $((SH[$a] + 1)) -gt "$gh" ] && [ $((aw - ax)) -ge 60 ] && lo=$open
		# a fatter cat is a slower one
		gap=$((130 + fat * 35))
		# her bed where the room has one, on its mattress
		nap=$((rs + rw * 28 / 100))
		[ -n "${AT[bed]:-}" ] && nap=$((AT[bed] + (SW[bed] - SW[$sleep]) / 2)) bunk=3
		[ "$nap" -gt "$far" ] && nap=$far
		[ "$nap" -lt "$open" ] && nap=$open

		# go TO [MS STEP]: she walks there, a frame every STEP art pixels
		go() {
			local to=$1 d=${3:-2}
			[ "$to" -lt "$lo" ] && to=$lo
			[ "$to" -gt "$far" ] && to=$far
			[ "$to" = "$X" ] && return
			F=
			[ "$to" -lt "$X" ] && F=1 d=$((-d))
			while [ "$X" != "$to" ]; do
				X=$((X + d))
				[ $(((to - X) * d)) -lt 0 ] && X=$to
				step=$((1 - step))
				if [ "$step" = 1 ]; then frame "${2:-$gap}" "$a${F:+.flip}" "$X"; else frame "${2:-$gap}" "$b${F:+.flip}" "$X"; fi
			done
		}
		# stand TIMES MS: on the spot, her legs going
		stand() {
			for ((j = 0; j < $1; j++)); do
				step=$((1 - step))
				if [ "$step" = 1 ]; then frame "$2" "$a${F:+.flip}" "$X"; else frame "$2" "$b${F:+.flip}" "$X"; fi
			done
		}
		# seat: SX, where she sits when she stops at X, clear of the bar's first row
		seat() {
			[ "$X" -lt "$open" ] && go "$open"
			SX=$X
			[ -z "$F" ] && SX=$((X + SW[$a] - SW[$sit]))
			return 0
		}
		# rest MS [THING]: sitting that long, a blink in the middle, the thing rising over her head
		rest() {
			seat
			for j in 1 2 3; do
				frame $((j == 2 ? 160 : $1 / 2)) "$sit" "$SX"
				[ "$j" = 2 ] && over blink $((SX + (fat < 2 ? 2 : fat + 1))) $((SH[$sit] - 4))
				[ -n "${2:-}" ] && over "$2" $((SX + SW[$sit] / 2 - 1)) $((SH[$sit] + j))
			done
			return 0
		}
		act_sit() { rest 3000; }
		act_nap() { # [TIMES]
			go "$nap"
			for ((i = 0; i < ${1:-2}; i++)); do
				frame 900 "$sleep.flip" "$nap" "$bunk"
				frame 900 "$sleep.flip" "$nap" "$bunk"
				over zs "$nap" $((bunk + SH[$sleep] + 1))
				frame 900 "$sleep.flip" "$nap" "$bunk"
				over zs "$nap" $((bunk + SH[$sleep] + 1))
				over z $((nap + 3)) $((bunk + SH[$sleep] + 4))
			done
		}
		act_fish() {
			go $((AT[tank] - SW[$a] - 1))
			rest 2400
			rest 2400
		}
		act_eat() {
			go $((AT[bowl] - SW[$a] - 6))
			go $((AT[bowl] - SW[$a]))
			stand 8 260
			# the bowl stays empty through what she does next, and the thing after
			fed=3
			rest 1400 heart
		}
		act_window() {
			local wide=${SW[window.cloud]}
			go $((AT[window] + (wide - SW[$a]) / 2))
			rest 2600
			rest 2600
		}
		act_scratch() {
			go $((AT[post] - SW[$a] - 6))
			go $((AT[post] - SW[$a] + 2))
			stand 12 110
		}
		act_zoom() {
			rnd "$((far - lo + 1))"
			go $((lo + R)) 45 5
			rnd "$((far - lo + 1))"
			go $((lo + R)) 45 5
			rest 1200
		}
		act_patrol() {
			go "$lo"
			go "$far"
		}
		# she bats the ball along, and it rolls back to where it lies
		act_ball() {
			local from=$((AT[ball] - SW[$a] - 1)) reach
			go $((from - 6))
			go "$from"
			reach=$((far - from < 44 ? far - from : 44))
			for ((i = 2; i <= reach; i += 2)); do
				X=$((from + i))
				stand 1 90
				over unball "${AT[ball]}"
				over ball $((X + SW[$a] + 1)) $((i % 4))
			done
			seat
			for ((i = reach; i > 0; i -= 3)); do
				frame 80 "$sit" "$SX"
				over unball "${AT[ball]}"
				over ball $((AT[ball] + i))
			done
			rest 1200
		}
		# a mouse looks out of its hole, and is back in it before she gets there
		act_mouse() {
			[ "$X" -gt $((AT[hole] - 90)) ] && go $((AT[hole] - 90 - SW[$a]))
			F=
			seat
			draw mouse 1 || return 1
			for ((i = 1; i <= 8; i++)); do
				frame 110 "$sit" "$SX"
				over bang $((SX + SW[$sit] / 2)) $((SH[$sit] + 1))
				over mouse.flip $((AT[hole] - i * 4))
			done
			for ((i = AT[hole] - 32; X < AT[hole] - SW[$a] - 2; i += 4)); do
				X=$((X + 5))
				[ "$X" -gt "$far" ] && X=$far && break
				stand 1 55
				[ "$i" -lt "${AT[hole]}" ] && over mouse "$i"
			done
			rest 2600
		}
		# a chart in the red: she goes and looks at it
		act_glare() {
			go $((K_REDX - SW[$a]))
			F=
			for ((i = 0; i < 8; i++)); do
				stand 1 350
				over bang $((X + SW[$a] / 2)) $((SH[$a] + 1))
			done
		}
		act_alarm() { rest 1600 bang; }
		act_greet() { rest 1600 heart; }
		act_party() {
			go "$far" 45 5
			go "$lo" 45 5
			rest 1600 heart
			rest 1600 heart
		}

		acts=(sit nap zoom patrol)
		[ -n "${AT[bowl]:-}" ] && acts+=(eat)
		[ -n "${AT[window]:-}" ] && acts+=(window)
		[ -n "${AT[post]:-}" ] && acts+=(scratch)
		[ -n "${AT[ball]:-}" ] && acts+=(ball)
		[ -n "${AT[hole]:-}" ] && acts+=(mouse)
		[ -n "${AT[tank]:-}" ] && acts+=(fish)
		[ -n "$K_REDX" ] && acts+=(glare)
		K_RND=$((slot * 7919 + fat))
		for ((i = ${#acts[@]} - 1; i > 0; i--)); do
			rnd $((i + 1))
			act=${acts[i]} acts[i]=${acts[R]} acts[R]=$act
		done
		# at night she sleeps, and gets up once
		[ "$mood" = asleep ] && acts=("nap 12" "${acts[0]}" "nap 12")
		[ "$react" = ball ] && [ -z "${AT[ball]:-}" ] && react=zoom
		# a test's own plan
		[ -n "${K_PLAN:-}" ] && read -r -a acts <<<"$K_PLAN"

		X=${start:-$nap}
		[ "$X" -lt "$lo" ] && X=$lo
		[ "$X" -gt "$far" ] && X=$far
		start=$X
		[ -n "$react" ] && "act_$react"
		# shellcheck disable=SC2086  # an act and what it is given
		for act in "${acts[@]:0:6}"; do
			[ "$fed" = 0 ] || fed=$((fed - 1))
			act_$act || return 1
		done
		fed=0
		# it ends where it began, to go round again
		go "$start"
	fi
	mv -f "$K_STATE/walk.new" "$K_STATE/walk"
	# frame 1 is the room with nobody in it: never shown
	gfx "a=a,q=2,i=$K_ID,r=1,z=-1"
	gfx "a=a,q=2,i=$K_ID,s=3,v=1"
}

# one write, so that nothing Claude Code writes lands inside a command
kitty_flush() { [ -s "$K_STATE/queue" ] && dd if="$K_STATE/queue" of="$K_TTY" bs=8M conv=notrunc status=none; }
