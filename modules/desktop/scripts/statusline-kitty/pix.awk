# One named drawing of art.txt as raw RGBA on stdout, each art pixel k screen pixels square.
# pal is "c=R,G,B,A …"; flip=1 mirrors it; its size in art pixels goes to the file dims.
BEGIN {
	n = split(pal, e, " ")
	for (i = 1; i <= n; i++) {
		split(substr(e[i], 3), q, ",")
		px = sprintf("%c%c%c%c", q[1], q[2], q[3], q[4])
		s = ""
		for (j = 0; j < k; j++) s = s px
		col[substr(e[i], 1, 1)] = s
	}
	clear = sprintf("%c%c%c%c", 0, 0, 0, 0)
	for (j = 0; j < k; j++) none = none clear
}
/^== / { on = ($2 == name); next }
on && NF {
	w = length($0)
	h++
	row = ""
	for (i = 1; i <= w; i++) {
		c = substr($0, flip ? w + 1 - i : i, 1)
		row = row (c in col ? col[c] : none)
	}
	for (j = 0; j < k; j++) printf "%s", row
}
END { if (dims) print w, h > dims }
