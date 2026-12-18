@tool
extends RefCounted
## Themewright core (Lite and Full): background removal for single UI images, 9-slice margin
## detection, a 9-slice renderer for previews, and the StyleBoxTexture writer.
##
## Margins: a UI panel or button has a border (corners, frame, ornaments) that must not stretch, and
## a middle that can. Columns in the middle look like their neighbours; columns in the border don't.
## The stretchable run of columns (and rows) through the middle gives the margins.


## A pixel differs from the middle line when the difference (0..255, colour + opacity) is above
## this, or above 1.3 x the strongest (99th percentile) change near the middle.
const SIGNIFICANT: float = 24.0
## A line may stretch when at most this share of its pixels differ (noise, a stray speck).
const ODD_SHARE: float = 0.012
## Average neighbour difference in the middle above which it counts as textured (tile, not stretch).
const TEXTURED: float = 4.0
## Margins this close (share of the larger) are made equal: generated art is almost symmetric.
const SYMMETRY: float = 0.3
## ...or this close in pixels (thin frames, where a shadow line or highlight tips the share).
const SYMMETRY_PX: int = 4
## Darkest shade of a coloured background still removed as shadow (share of its brightness).
const SHADE_MIN: float = 0.3
## A step with at least this many clearly changing pixels is never stretched, however big the image
## (thin ornament tips).
const ODD_PIXELS: int = 3
## Art counts as noisy (JPEG, upscaled, grainy) when this share of the middle steps is not exactly
## calm; it is then smoothed before measuring.
const NOISY: float = 0.015
## Noisy art with at least this much detail in the middle is tiled, not stretched.
const NOISY_DETAIL: float = 1.5
## A textured middle is tiled along an axis only when it is at least this long there.
const TILE_MIN: int = 12


## Image with its background made transparent, if it has one: when the border pixels share one
## colour, everything connected to the border within [param tolerance] of it is removed (with a
## soft edge). Images that are already transparent are returned as they are.
static func remove_background(img: Image, tolerance: float = 0.12) -> Image:
	var src := rgba(img)
	var w := src.get_width()
	var h := src.get_height()
	var d := src.get_data()
	# already transparent somewhere: it has been cut out, leave it
	for i in range(3, d.size(), 4):
		if d[i] < 128:
			return src
	var border: Array[Vector2i] = []
	for x in w:
		border.append_array([Vector2i(x, 0), Vector2i(x, h - 1)])
	for y in range(1, h - 1):
		border.append_array([Vector2i(0, y), Vector2i(w - 1, y)])
	var sum := Vector3.ZERO
	for p in border:
		var i := (p.y * w + p.x) * 4
		sum += Vector3(d[i], d[i + 1], d[i + 2])
	var bg := sum / border.size()
	var spread := 0.0
	for p in border:
		var i := (p.y * w + p.x) * 4
		spread += absf(d[i] - bg.x) + absf(d[i + 1] - bg.y) + absf(d[i + 2] - bg.z)
	if spread / border.size() > 255.0 * tolerance:
		return src  # no single background colour

	var limit := 255.0 * 3.0 * tolerance
	# a strongly coloured background (magenta, green screen): its darker and lighter shades are
	# shadows and glows, and go too. Not for white or grey, where every grey would count.
	var shades := maxf(bg.x, maxf(bg.y, bg.z)) - minf(bg.x, minf(bg.y, bg.z)) > 100.0
	var bg_len2 := bg.dot(bg)
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack: Array[int] = []
	for p in border:
		stack.append(p.y * w + p.x)
	while not stack.is_empty():
		var k: int = stack.pop_back()
		if seen[k] == 1:
			continue
		var i := k * 4
		var dist := absf(d[i] - bg.x) + absf(d[i + 1] - bg.y) + absf(d[i + 2] - bg.z)
		if shades and dist > limit:
			var c := Vector3(d[i], d[i + 1], d[i + 2])
			var shade := c.dot(bg) / bg_len2
			if shade >= SHADE_MIN and shade <= 1.3:
				var s := bg * shade
				dist = minf(dist, absf(c.x - s.x) + absf(c.y - s.y) + absf(c.z - s.z))
		if dist > limit * 2.0:
			continue
		seen[k] = 1
		# soft edge: fully clear near the background colour, fading out up to twice the tolerance
		var a := clampf((dist - limit) / limit, 0.0, 1.0)
		d[i + 3] = int(d[i + 3] * a)
		if dist > limit:
			continue  # edge pixel: keep it, don't spread past it
		var x := k % w
		var y := k / w
		if x > 0: stack.append(k - 1)
		if x < w - 1: stack.append(k + 1)
		if y > 0: stack.append(k - w)
		if y < h - 1: stack.append(k + w)
	if shades:
		_unmix_rim(d, w, h, bg)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, d)


## The outermost pixels of the art are part background (anti-aliasing, JPEG): a reddish or lilac
## rim on magenta. Each rim pixel is taken as a mix of the art next to it (an opaque neighbour,
## further from the background) and the background, and is split back: the art's colour with the
## art's share as opacity. Opacity is only ever lowered.
static func _unmix_rim(d: PackedByteArray, w: int, h: int, bg: Vector3) -> void:
	var src := d.duplicate()
	for y in h:
		for x in w:
			var i := (y * w + x) * 4
			if src[i + 3] == 0:
				continue
			# only the rim: next to a (partly) clear pixel
			var rim := false
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx := x + o.x
				var ny := y + o.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h or src[(ny * w + nx) * 4 + 3] < 250:
					rim = true
			if not rim:
				continue
			var c := Vector3(src[i], src[i + 1], src[i + 2])
			# the art beside it: opaque pixels within 2 px that are not themselves on the rim side
			var f := Vector3.ZERO
			var n := 0
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var nx := x + dx
					var ny := y + dy
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					var j := (ny * w + nx) * 4
					if src[j + 3] < 250:
						continue
					var fc := Vector3(src[j], src[j + 1], src[j + 2])
					if fc.distance_to(bg) > c.distance_to(bg) + 8.0:
						f += fc
						n += 1
			if n == 0:
				continue
			f /= n
			var span := bg - f
			var len2 := span.dot(span)
			if len2 < 60.0 * 60.0:
				continue
			var t := clampf((c - f).dot(span) / len2, 0.0, 1.0)
			# not a mix with the background (a colour of its own, e.g. a highlight): leave it
			if (c - (f + span * t)).length() > 40.0:
				continue
			d[i] = int(roundf(f.x))
			d[i + 1] = int(roundf(f.y))
			d[i + 2] = int(roundf(f.z))
			var a := (1.0 - t) * 255.0
			d[i + 3] = int(minf(src[i + 3], a)) if a >= 13.0 else 0


## The image cut to its visible content (alpha above 8).
static func trim(img: Image) -> Image:
	var src := rgba(img)
	var used := src.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return src
	return src.get_region(used)


## 9-slice margins for [param img] (already trimmed): {"left", "top", "right", "bottom": int,
## "found": bool, "textured": bool}. "found" is false when no stretchable middle exists (an ornament
## across the whole middle); then thirds are used. "textured" means the middle has visible texture
## (wood grain, noise), which looks better tiled than stretched.
static func detect_margins(img: Image, symmetric: bool = true) -> Dictionary:
	var src := rgba(img)
	var cols := _profile(src, true)
	var rows := _profile(src, false)
	var noisy := _is_noisy(cols) or _is_noisy(rows)
	var measured := src
	if noisy:
		measured = blur(src, 2)
		cols = _profile(measured, true, true)
		rows = _profile(measured, false, true)
	var mx := _stretch_run(cols)
	var my := _stretch_run(rows)
	var w := src.get_width()
	var h := src.get_height()
	# pill shapes (round ends as tall as the bar): every row crosses the round ends, so no row
	# looks calm. Measure the rows only between the side margins then (and columns likewise):
	# the ends get stretched a little in a taller control, instead of a 2 px sliver of the middle
	# being stretched into streaks.
	if mx.x >= 0 and my.y - my.x < h / 3:
		var band := measured.get_region(Rect2i(mx.x, 0, mx.y - mx.x + 1, h))
		var my2 := _stretch_run(_profile(band, false, noisy))
		if my2.x >= 0 and my2.y - my2.x > (my.y - my.x) * 3 / 2 + 2:
			my = my2
	if my.x >= 0 and mx.y - mx.x < w / 3:
		var band := measured.get_region(Rect2i(0, my.x, w, my.y - my.x + 1))
		var mx2 := _stretch_run(_profile(band, true, noisy))
		if mx2.x >= 0 and mx2.y - mx2.x > (mx.y - mx.x) * 3 / 2 + 2:
			mx = mx2
	var result := {"found": mx.x >= 0 and my.x >= 0, "textured": false, "noisy": noisy}
	if mx.x < 0:
		mx = Vector2i(w / 3, w - 1 - w / 3)
	if my.x < 0:
		my = Vector2i(h / 3, h - 1 - h / 3)
	var left := mx.x
	var right := w - 1 - mx.y
	var top := my.x
	var bottom := h - 1 - my.y
	if noisy:
		# smoothing spreads edges by a pixel or two: keep them out of the stretched part
		left += 2
		right += 2
		top += 2
		bottom += 2
	if symmetric:
		if absi(left - right) <= maxi(left, right) * SYMMETRY or absi(left - right) <= SYMMETRY_PX:
			left = maxi(left, right)
			right = left
		if absi(top - bottom) <= maxi(top, bottom) * SYMMETRY or absi(top - bottom) <= SYMMETRY_PX:
			top = maxi(top, bottom)
			bottom = top
	# keep at least 2 px to stretch
	left = mini(left, (w - 2) / 2)
	right = mini(right, (w - 2) / 2)
	top = mini(top, (h - 2) / 2)
	bottom = mini(bottom, (h - 2) / 2)
	result["width"] = w
	result["height"] = h
	result["left"] = left
	result["right"] = right
	result["top"] = top
	result["bottom"] = bottom
	# grainy art (JPEG, noise) counts as textured too: a small grainy middle stretched across a
	# wide bar turns into streaks, tiled it stays grain
	var detail := _middle_detail(src, Rect2i(left, top, w - left - right, h - top - bottom))
	result["textured"] = detail > TEXTURED or (noisy and detail > NOISY_DETAIL)
	return result


## For every step from one column (or row) to the next: the share of pixels that clearly change.
## "Clearly" adapts to the art: at least SIGNIFICANT, more for textured middles. Smooth gradients
## change every pixel a little and pass; borders, rounded corners and ornaments change a few pixels
## a lot, which is enough to stop them stretching.
## With [param counts_only] (smoothed noisy art), a step is odd only with ODD_PIXELS or more:
## leftover specks of one or two pixels are ignored.
static func _profile(img: Image, columns: bool, counts_only: bool = false) -> PackedFloat32Array:
	var w := img.get_width()
	var h := img.get_height()
	var d := img.get_data()
	var n := (w if columns else h) - 1
	var m := h if columns else w
	var diffs := PackedFloat32Array()
	diffs.resize(maxi(0, n * m))
	for k in n:
		for j in m:
			var p := ((j * w + k) if columns else (k * w + j)) * 4
			var q := ((j * w + k + 1) if columns else ((k + 1) * w + j)) * 4
			var aa := d[p + 3] / 255.0
			var ab := d[q + 3] / 255.0
			diffs[k * m + j] = (absf(d[p] * aa - d[q] * ab) + absf(d[p + 1] * aa - d[q + 1] * ab) + absf(d[p + 2] * aa - d[q + 2] * ab)) / 3.0 + absf(d[p + 3] - d[q + 3])
	var out := PackedFloat32Array()
	out.resize(maxi(0, n))
	if n < 1:
		return out
	# texture level: how much neighbours differ near the middle
	var near := PackedFloat32Array()
	for k in range(n * 2 / 5, maxi(n * 2 / 5 + 1, n * 3 / 5)):
		for j in m:
			near.append(diffs[k * m + j])
	near.sort()
	var sig := maxf(SIGNIFICANT, 1.3 * near[mini(near.size() - 1, int(near.size() * 0.99))])
	for k in n:
		var count := 0
		for j in m:
			if diffs[k * m + j] > sig:
				count += 1
		if count >= ODD_PIXELS:
			out[k] = 1.0
		else:
			out[k] = 0.0 if counts_only else float(count) / m
	return out


## True when many steps around the middle have a few clearly changing pixels: noise, not shapes.
static func _is_noisy(profile: PackedFloat32Array) -> bool:
	var n := profile.size()
	if n < 10:
		return false
	var busy := 0
	var total := 0
	for k in range(n / 4, n * 3 / 4):
		total += 1
		if profile[k] > 0.0:
			busy += 1
	return float(busy) / maxi(1, total) >= NOISY


## Box blur, [param passes] times, radius 1, edges clamped. Alpha is blurred too.
static func blur(img: Image, passes: int = 1) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var d := rgba(img).get_data()
	var a := PackedFloat32Array()
	a.resize(d.size())
	for i in d.size():
		a[i] = d[i]
	var b := PackedFloat32Array()
	b.resize(a.size())
	for _p in passes:
		for horizontal: bool in [true, false]:
			for y in h:
				for x in w:
					var i := (y * w + x) * 4
					var i0 := (y * w + maxi(0, x - 1)) * 4 if horizontal else (maxi(0, y - 1) * w + x) * 4
					var i1 := (y * w + mini(w - 1, x + 1)) * 4 if horizontal else (mini(h - 1, y + 1) * w + x) * 4
					for c in 4:
						b[i + c] = (a[i0 + c] + a[i + c] + a[i1 + c]) / 3.0
			var tmp := a
			a = b
			b = tmp
	var out := PackedByteArray()
	out.resize(d.size())
	for i in d.size():
		out[i] = clampi(roundi(a[i]), 0, 255)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)


## The calm steps through the middle: (first, last) line of the stretchable part, or (-1, -1).
static func _stretch_run(profile: PackedFloat32Array) -> Vector2i:
	var n := profile.size()
	if n < 3:
		return Vector2i(-1, -1)
	# the calm step nearest the centre
	var c := -1
	for off in n / 5 + 1:
		for k: int in [n / 2 - off, n / 2 + off]:
			if c == -1 and k >= 0 and k < n and profile[k] <= ODD_SHARE:
				c = k
	if c == -1:
		return Vector2i(-1, -1)
	var a := c
	while a > 0 and profile[a - 1] <= ODD_SHARE:
		a -= 1
	var b := c
	while b < n - 1 and profile[b + 1] <= ODD_SHARE:
		b += 1
	# steps a..b are calm: lines a..b+1 look alike. Keep the outermost of them in the border.
	return Vector2i(a + 1, b)


static func _middle_detail(img: Image, rect: Rect2i) -> float:
	if rect.size.x < 3 or rect.size.y < 3:
		return 0.0
	var region := img.get_region(rect)
	# average difference between neighbouring pixels in the middle, both directions
	var d := region.get_data()
	var w := region.get_width()
	var h := region.get_height()
	var s := 0.0
	var count := 0
	for y in h - 1:
		for x in w - 1:
			var p := (y * w + x) * 4
			var r := p + 4
			var b := p + w * 4
			s += (absf(d[p] - d[r]) + absf(d[p + 1] - d[r + 1]) + absf(d[p + 2] - d[r + 2])) / 3.0
			s += (absf(d[p] - d[b]) + absf(d[p + 1] - d[b + 1]) + absf(d[p + 2] - d[b + 2])) / 3.0
			count += 2
	return s / maxi(1, count)


## Draws [param img] 9-sliced to [param size], like StyleBoxTexture does (stretch, or tile when
## [param tile] is set).
static func render_nine(img: Image, m: Dictionary, size: Vector2i, tile: bool = false) -> Image:
	var src := rgba(img)
	var w := src.get_width()
	var h := src.get_height()
	var l: int = m["left"]
	var t: int = m["top"]
	var r: int = m["right"]
	var b: int = m["bottom"]
	size = Vector2i(maxi(size.x, l + r + 1), maxi(size.y, t + b + 1))
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var src_x := [0, l, w - r, w]
	var src_y := [0, t, h - b, h]
	var dst_x := [0, l, size.x - r, size.x]
	var dst_y := [0, t, size.y - b, size.y]
	var axes := tile_axes(m) if tile else Vector2i.ZERO
	for j in 3:
		for i in 3:
			var s := Rect2i(src_x[i], src_y[j], src_x[i + 1] - src_x[i], src_y[j + 1] - src_y[j])
			var dsz := Vector2i(dst_x[i + 1] - dst_x[i], dst_y[j + 1] - dst_y[j])
			if s.size.x <= 0 or s.size.y <= 0 or dsz.x <= 0 or dsz.y <= 0:
				continue
			var piece := src.get_region(s)
			if piece.get_size() != dsz:
				var tile_x := i == 1 and axes.x == 1
				var tile_y := j == 1 and axes.y == 1
				# stretch the axes that are not tiled, then repeat along the others
				piece.resize(piece.get_width() if tile_x else dsz.x, piece.get_height() if tile_y else dsz.y, Image.INTERPOLATE_BILINEAR)
				if tile_x or tile_y:
					piece = _tile_to(piece, dsz)
			out.blit_rect(piece, Rect2i(Vector2i.ZERO, dsz), Vector2i(dst_x[i], dst_y[j]))
	return out


static func _tile_to(piece: Image, size: Vector2i) -> Image:
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var pw := piece.get_width()
	var ph := piece.get_height()
	for y in range(0, size.y, ph):
		for x in range(0, size.x, pw):
			out.blit_rect(piece, Rect2i(0, 0, mini(pw, size.x - x), mini(ph, size.y - y)), Vector2i(x, y))
	return out


## Preview: the element at its own size and stretched to a few others, with the margin lines on
## the first copy, on a dark background.
static func preview(img: Image, m: Dictionary, tile: bool = false) -> Image:
	var src := rgba(img)
	var w := src.get_width()
	var h := src.get_height()
	var sizes: Array[Vector2i] = [src.get_size(), Vector2i(w * 2, h), Vector2i(w, h * 2), Vector2i(w * 3, h * 3 / 2)]
	var gap := 12
	var width := gap
	var height := 0
	for s in sizes:
		width += s.x + gap
		height = maxi(height, s.y)
	var out := Image.create(width, height + gap * 2, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.13, 0.13, 0.16))
	var x := gap
	for k in sizes.size():
		var piece := render_nine(src, m, sizes[k], tile)
		out.blend_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), Vector2i(x, gap))
		if k == 0:
			var guide := Color(0.2, 0.9, 1.0, 0.9)
			for yy in h:
				out.set_pixel(x + int(m["left"]), gap + yy, guide)
				out.set_pixel(x + w - 1 - int(m["right"]), gap + yy, guide)
			for xx in w:
				out.set_pixel(x + xx, gap + int(m["top"]), guide)
				out.set_pixel(x + xx, gap + h - 1 - int(m["bottom"]), guide)
		x += sizes[k].x + gap
	return out


## Writes a StyleBoxTexture for [param texture_path] with margins [param m]. [param extra]: more
## properties as "name = value" lines (content margins, modulate colour...).
static func write_stylebox(tres_path: String, texture_path: String, m: Dictionary, tile: bool = false, extra: PackedStringArray = PackedStringArray()) -> void:
	var lines := PackedStringArray([
		'[gd_resource type="StyleBoxTexture" format=3]',
		"",
		'[ext_resource type="Texture2D" path="%s" id="1_tex"]' % texture_path,
		"",
		"[resource]",
		'texture = ExtResource("1_tex")',
	])
	lines.append_array(stylebox_body(m, tile))
	lines.append_array(extra)
	save_text(tres_path, "\n".join(lines) + "\n")


## The property lines of a StyleBoxTexture (without the texture).
static func stylebox_body(m: Dictionary, tile: bool) -> PackedStringArray:
	var lines := PackedStringArray()
	for side: String in ["left", "top", "right", "bottom"]:
		lines.append("texture_margin_%s = %d.0" % [side, m[side]])
	if tile:
		# 2 = TILE_FIT: repeat, scaled so whole copies fit
		var axes := tile_axes(m)
		if axes.x:
			lines.append("axis_stretch_horizontal = 2")
		if axes.y:
			lines.append("axis_stretch_vertical = 2")
	return lines


## Before a middle is repeated, its slow light change (parchment darker at the bottom, wood lighter
## on one side) is evened out along each tiled axis, or every repeat starts with a hard step.
## Whole lines are scaled (sides included, they repeat too); the middle line keeps its brightness.
static func even_middle(img: Image, m: Dictionary) -> Image:
	var src := rgba(img)
	var axes := tile_axes(m)
	var w := src.get_width()
	var h := src.get_height()
	var l: int = m["left"]
	var r: int = m["right"]
	var t: int = m["top"]
	var b: int = m["bottom"]
	var d := src.get_data()
	for axis in 2:
		if (axes.x if axis == 0 else axes.y) == 0:
			continue
		# axis 0: columns l..w-r-1 repeat; axis 1: rows t..h-b-1
		var a0 := l if axis == 0 else t
		var a1 := (w - r) if axis == 0 else (h - b)
		var n := a1 - a0
		if n < 4:
			continue
		var means := PackedFloat32Array()
		means.resize(n)
		for k in n:
			var s := 0.0
			var c := 0
			var across := range(t, h - b) if axis == 0 else range(l, w - r)
			for j: int in across:
				var p := ((j * w + a0 + k) if axis == 0 else ((a0 + k) * w + j)) * 4
				s += 0.2126 * d[p] + 0.7152 * d[p + 1] + 0.0722 * d[p + 2]
				c += 1
			means[k] = s / maxi(1, c)
		# least-squares line through the line means
		var mk := (n - 1) / 2.0
		var mv := 0.0
		for k in n:
			mv += means[k]
		mv /= n
		var num := 0.0
		var den := 0.0
		for k in n:
			num += (k - mk) * (means[k] - mv)
			den += (k - mk) * (k - mk)
		var slope := num / maxf(den, 1e-6)
		if mv < 1.0 or absf(slope * n) < 0.02 * mv:
			continue
		for k in n:
			var f := mv / maxf(1.0, mv + slope * (k - mk))
			var count := h if axis == 0 else w
			for j in count:
				var p := ((j * w + a0 + k) if axis == 0 else ((a0 + k) * w + j)) * 4
				for ch in 3:
					d[p + ch] = clampi(roundi(d[p + ch] * f), 0, 255)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, d)


## Which axes of a textured middle to tile (x, y): only an axis with a middle of at least
## TILE_MIN px, and not across a long thin element (a bar or wide button repeats its texture
## along its length; across it, repeating a short middle shows as stacked copies).
static func tile_axes(m: Dictionary) -> Vector2i:
	var w: int = m.get("width", 0)
	var h: int = m.get("height", 0)
	var mid_w := w - int(m["left"]) - int(m["right"])
	var mid_h := h - int(m["top"]) - int(m["bottom"])
	if w == 0 or h == 0:
		return Vector2i(1, 1)
	var across_x := 1 if mid_w >= TILE_MIN and h < w * 3 else 0
	var across_y := 1 if mid_h >= TILE_MIN and w < h * 3 else 0
	return Vector2i(across_x, across_y)


static func save_text(path: String, text: String) -> void:
	var file := FileAccess.open(abs_path(path), FileAccess.WRITE)
	file.store_string(text)
	file.close()


static func abs_path(path: String) -> String:
	return ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path


static func rgba(img: Image) -> Image:
	if img.get_format() == Image.FORMAT_RGBA8 and not img.is_compressed():
		return img
	var out := img.duplicate() as Image
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	return out
