# The bar's whole picture as raw RGBA on stdout: W by H art pixels of k screen pixels, a wall of
# the colour `wall`, dotted in `dot` above the row `dado`, and a floor of the colour `floor`
# along the bottom, padded to the cells with `top` rows and `right` columns of wall.
# Reads drawings of art.txt's kind, then the file `places`, "NAME X UP LETTER" a line: the
# drawing X from the left and UP above the floor, over what came before, every pixel of it in
# the colour LETTER unless that is "-". pal is "c=R,G,B,A …".
function rep(s, n,    r) { r = ""; while (n-- > 0) r = r s; return r }
BEGIN {
	n = split(pal, e, " ")
	for (i = 1; i <= n; i++) {
		split(substr(e[i], 3), q, ",")
		col[substr(e[i], 1, 1)] = rep(sprintf("%c%c%c%c", q[1], q[2], q[3], q[4]), k)
	}
	for (x = 0; x < W; x++) {
		at[x, 0] = floor
		for (y = dado + 2; y < H - 1; y += 4) if (x % 12 == (y % 8 < 4 ? 3 : 9)) at[x, y] = dot
	}
}
FILENAME != places {
	if ($1 == "==") name = $2
	else if (name != "" && NF) art[name, ++tall[name]] = $0
	next
}
{
	for (r = 1; r <= tall[$1]; r++) {
		y = $3 + 1 + tall[$1] - r
		for (i = 1; i <= length(art[$1, r]); i++) {
			c = substr(art[$1, r], i, 1)
			x = $2 + i - 1
			if (c != "." && x >= 0 && x < W && y >= 0 && y < H) at[x, y] = ($4 == "-" ? c : $4)
		}
	}
}
END {
	px = substr(col[wall], 1, 4)
	printf "%s", rep(px, top * (W * k + right))
	pad = rep(px, right)
	for (y = H - 1; y >= 0; y--) {
		row = ""
		for (x = 0; x < W; x++) row = row (((x, y) in at) && (at[x, y] in col) ? col[at[x, y]] : col[wall])
		for (j = 0; j < k; j++) printf "%s%s", row, pad
	}
}
