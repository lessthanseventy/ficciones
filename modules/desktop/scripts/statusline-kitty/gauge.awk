# A sparkline as raw RGBA on stdout: W by H art pixels of k screen pixels, padded to the cells
# with `top` clear rows and `right` clear columns. mode=cols reads one percentage a line, the
# newest in the last column; mode=time reads "epoch percentage" lines of a window that began at
# `start` and is `len` seconds long, draws up to the moment `at` and dots the line an even
# spend would follow.
function px(c,    q, s, j) {
	split(c, q, ",")
	s = sprintf("%c%c%c%c", q[1], q[2], q[3], q[4])
	for (j = 1; j < k; j++) s = s sprintf("%c%c%c%c", q[1], q[2], q[3], q[4])
	return s
}
function rep(s, n,    r) { r = ""; while (n-- > 0) r = r s; return r }
{ n++; X[n] = (mode == "time") ? ($1 - start) / len : 0; P[n] = (mode == "time") ? $2 : $1 }
END {
	now = (mode == "time") ? (at - start) / len : 1
	FILL = px(fill); LINE = px(line); TRACK = px(track); PACE = px(pace); CLEAR = px("0,0,0,0")
	for (c = 0; c < W; c++) {
		v[c] = -1
		if (mode == "time") {
			xf = (c + 0.5) / W
			if (xf > now) continue
			x0 = 0; p0 = 0; v[c] = (n ? P[n] : 0)
			for (i = 1; i <= n; i++) {
				if (X[i] >= xf) { v[c] = (X[i] > x0) ? p0 + (P[i] - p0) * (xf - x0) / (X[i] - x0) : P[i]; break }
				x0 = X[i]; p0 = P[i]
			}
		} else if (c >= W - n) v[c] = P[n - (W - 1 - c)]
	}
	printf "%s", rep(sprintf("%c", 0), top * (W * k + right) * 4)
	pad = rep(sprintf("%c", 0), right * 4)
	for (y = H - 1; y >= 0; y--) {
		row = ""
		for (c = 0; c < W; c++) {
			h = (v[c] <= 0) ? 0 : int(v[c] * H / 100 + 0.5)
			if (v[c] > 0 && h < 1) h = 1
			if (h > H) h = H
			if (mode == "time" && y == int((c + 0.5) * H / W) && c % 2 == 0 && y >= h) row = row PACE
			else if (y < h - 1) row = row FILL
			else if (y == h - 1) row = row LINE
			else if (y == 0) row = row TRACK
			else row = row CLEAR
		}
		for (j = 0; j < k; j++) printf "%s%s", row, pad
	}
}
