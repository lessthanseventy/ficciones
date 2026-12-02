# A sparkline as a drawing of art.txt's kind on stdout, W by H letters: `line` the level, `fill`
# what is under it, `track` the floor, `pace` the dots. mode=cols reads one percentage a line,
# the newest in the last column; mode=time reads "epoch percentage" lines of a window that began
# at `start` and is `len` seconds long, after a first line that is not one; its columns run from
# the window's start to the moment `at`, so the last is the reading now, and it dots the line an
# even spend would have followed to here.
$1 == "reset" { next }
{ n++; X[n] = (mode == "time") ? ($1 - start) / len : 0; P[n] = (mode == "time") ? $2 : $1 }
END {
	now = (mode == "time") ? (at - start) / len : 1
	for (c = 0; c < W; c++) {
		v[c] = -1
		if (mode == "time") {
			xf = (c + 0.5) / W * now
			x0 = 0; p0 = 0; v[c] = (n ? P[n] : 0)
			for (i = 1; i <= n; i++) {
				if (X[i] >= xf) { v[c] = (X[i] > x0) ? p0 + (P[i] - p0) * (xf - x0) / (X[i] - x0) : P[i]; break }
				x0 = X[i]; p0 = P[i]
			}
		} else if (c >= W - n) v[c] = P[n - (W - 1 - c)]
	}
	for (y = H - 1; y >= 0; y--) {
		row = ""
		for (c = 0; c < W; c++) {
			h = (v[c] <= 0) ? 0 : int(v[c] * H / 100 + 0.5)
			if (v[c] > 0 && h < 1) h = 1
			if (h > H) h = H
			if (y == h - 1) row = row line
			else if (mode == "time" && y == int((c + 0.5) / W * now * H) && c % 2 == 0) row = row pace
			else if (y < h - 1) row = row fill
			else if (y == 0) row = row track
			else row = row "."
		}
		print row
	}
}
