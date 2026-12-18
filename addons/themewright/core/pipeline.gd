@tool
extends RefCounted
## Themewright: UI images in, 9-sliced StyleBoxTextures out (Lite and Full); in Full also a whole
## sheet split into elements, generated button states and a Theme. Used by the dock and the CLI.

const Slice := preload("slice.gd")
const Edition := preload("edition.gd")
const CORE_DIR := "res://addons/themewright/core/"
const FULL_NOTE := "is in Themewright Full"
const ROLES: Array[String] = ["panel", "button", "button_hover", "button_pressed", "button_disabled", "field", "bar_bg", "bar_fill", "element"]


class Options:
	## One or more images. With [member sheet], each is a sheet of many elements.
	var sources: PackedStringArray = PackedStringArray()
	var output_dir: String = "res://ui"
	## File name prefix, e.g. "fantasy" -> fantasy_button.png. Empty: the first source's name.
	var prefix: String = ""
	## Full: each source is a sheet with many elements.
	var sheet: bool = false
	## A role per element in order (see ROLES); empty or "auto" = guess (Full) / "element" (Lite).
	var roles: PackedStringArray = PackedStringArray()
	## Resize the art first (AI art is often 2-4x too big for UI). 1 = keep.
	var scale: float = 1.0
	## Make left/right and top/bottom margins equal when they are close.
	var symmetric: bool = true
	## Full: make hover, pressed and disabled buttons when the art has only the normal one.
	var states: bool = true
	## Full: tile textured middles instead of stretching them.
	var tile_textured: bool = true
	## Full: write <prefix>_theme.tres.
	var theme: bool = true
	## Write <prefix>_preview.png (every element at several sizes, with its margin lines).
	var preview: bool = true


static func is_full() -> bool:
	return Edition.FULL


static func _full_script(file: String) -> Script:
	return load(CORE_DIR + file) as Script


## Result: {"elements": [{"role", "png", "style", "margins", "textured", "image": Image}],
## "theme": path or "", "preview": path or "", "files": [...], "warnings": [...],
## "styles": {role: StyleBoxTexture in memory, for live previews}, "colors": {theme colour key: Color}}
static func run(opts: Options) -> Dictionary:
	var report := {"elements": [], "theme": "", "preview": "", "files": [], "warnings": [], "styles": {}, "colors": {}}
	var sheet := opts.sheet
	if not Edition.FULL:
		for wanted: Array in [[opts.sheet, "Splitting sheets"]]:
			if wanted[0]:
				report["warnings"].append("%s %s; each image is used as one element." % [wanted[1], FULL_NOTE])
		sheet = false

	var images: Array[Image] = []
	for src in opts.sources:
		var img := _load(src)
		if img == null:
			report["warnings"].append("Could not load " + src)
			continue
		if sheet:
			for e: Dictionary in _full_script("sheet.gd").call("split", img):
				images.append(Slice.trim(e["image"]))
		else:
			images.append(Slice.trim(Slice.remove_background(img)))
	if images.is_empty():
		return report
	if opts.scale > 0.0 and not is_equal_approx(opts.scale, 1.0):
		for i in images.size():
			var s := images[i].get_size()
			images[i].resize(maxi(1, roundi(s.x * opts.scale)), maxi(1, roundi(s.y * opts.scale)), Image.INTERPOLATE_LANCZOS)

	var roles := _roles(images, opts, report)
	var prefix := opts.prefix if not opts.prefix.is_empty() else opts.sources[0].get_file().get_basename()
	DirAccess.make_dir_recursive_absolute(Slice.abs_path(opts.output_dir))

	# Full: missing button states from the normal button
	var generated_from := images.size()
	if Edition.FULL and opts.states and "button" in roles:
		var normal := images[roles.find("button")]
		var states := _full_script("states.gd")
		for pair: Array in [["button_hover", "hover"], ["button_pressed", "pressed"], ["button_disabled", "disabled"]]:
			if not pair[0] in roles:
				images.append(states.call(pair[1], normal))
				roles.append(pair[0])

	var used := {}
	var styles_paths := {}
	var button_margins := {}
	for i in images.size():
		var role := roles[i]
		var name := role
		if used.has(role):
			used[role] += 1
			name = "%s_%d" % [role, used[role]]
		else:
			used[role] = 1
		var img := images[i]
		var m := Slice.detect_margins(img, opts.symmetric)
		# generated states have the normal button's shape: same margins (no repeat notches)
		if role in ["button_hover", "button_pressed", "button_disabled"] and i >= generated_from and button_margins.size() > 0 and img.get_size() == images[roles.find("button")].get_size():
			var keep_textured: bool = m["textured"]
			m = button_margins.duplicate()
			m["textured"] = keep_textured
		if role == "button":
			button_margins = m
		if not m["found"]:
			report["warnings"].append("%s: no plain middle to stretch; margins set to thirds." % name)
		var tile: bool = Edition.FULL and opts.tile_textured and m["textured"]
		if tile:
			img = Slice.even_middle(img, m)
		var png := opts.output_dir.path_join("%s_%s.png" % [prefix, name])
		var style := opts.output_dir.path_join("%s_%s.tres" % [prefix, name])
		img.save_png(Slice.abs_path(png))
		var extra := PackedStringArray()
		if role == "button_pressed":
			# the label moves down a little when pressed
			extra.append("content_margin_top = %d.0" % (int(m["top"]) + 2))
			extra.append("content_margin_bottom = %d.0" % maxi(0, int(m["bottom"]) - 2))
		Slice.write_stylebox(style, png, m, tile, extra)
		report["files"].append_array([png, style])
		report["elements"].append({"role": role, "name": name, "png": png, "style": style, "margins": m, "textured": m["textured"], "image": img})
		if used[role] == 1:
			styles_paths[role] = style
			report["styles"][role] = _memory_style(img, m, tile, role)

	report["colors"] = _colors(report["elements"])
	if Edition.FULL and opts.theme:
		var focus := {}
		if styles_paths.has("button"):
			var b: Dictionary = report["elements"][roles.find("button")]
			focus = {"color": _full_script("states.gd").call("accent", b["image"]),
				"radius": mini(int(b["margins"]["left"]), int(b["margins"]["top"])) / 2}
		var theme_path := opts.output_dir.path_join(prefix + "_theme.tres")
		_full_script("theme_writer.gd").call("write_theme", theme_path, styles_paths, report["colors"], focus)
		report["theme"] = theme_path
		report["files"].append(theme_path)

	if opts.preview:
		var prev_path := opts.output_dir.path_join(prefix + "_preview.png")
		_preview_sheet(report["elements"]).save_png(Slice.abs_path(prev_path))
		report["preview"] = prev_path
	return report


static func _roles(images: Array[Image], opts: Options, report: Dictionary) -> PackedStringArray:
	var roles := PackedStringArray()
	var given := opts.roles.size() > 0 and not (opts.roles.size() == 1 and opts.roles[0] == "auto")
	if given:
		for i in images.size():
			var r := opts.roles[i].strip_edges() if i < opts.roles.size() else "element"
			if not r in ROLES:
				report["warnings"].append("Unknown role '%s'; using element." % r)
				r = "element"
			roles.append(r)
	elif Edition.FULL:
		roles = _full_script("sheet.gd").call("guess_roles", images)
		# a file name that names a role wins (button_hover.png)
		if not opts.sheet:
			for i in mini(images.size(), opts.sources.size()):
				var named := _role_from_name(opts.sources[i])
				if not named.is_empty():
					roles[i] = named
	else:
		for i in images.size():
			var named := _role_from_name(opts.sources[i]) if i < opts.sources.size() else ""
			roles.append(named if not named.is_empty() else "element")
	return roles


## The longest role name in the file name, e.g. "fantasy_button_hover.png" -> "button_hover".
static func _role_from_name(path: String) -> String:
	var base := path.get_file().get_basename().to_lower()
	var best := ""
	for r in ROLES:
		if r != "element" and base.contains(r) and r.length() > best.length():
			best = r
	return best


## Text colours that read well on the art: light on dark, dark on light.
static func _colors(elements: Array) -> Dictionary:
	var colors := {}
	for e: Dictionary in elements:
		var lum := _middle_luminance(e["image"])
		var text := Color(0.96, 0.95, 0.92) if lum < 0.55 else Color(0.1, 0.09, 0.12)
		match e["role"]:
			"button":
				colors["Button/colors/font_color"] = text
				colors["Button/colors/font_hover_color"] = text
				colors["Button/colors/font_focus_color"] = text
				colors["Button/colors/font_pressed_color"] = text.darkened(0.1) if lum < 0.55 else text
				colors["Button/colors/font_disabled_color"] = Color(text, 0.5)
				colors["OptionButton/colors/font_color"] = text
			"panel":
				# tooltips sit on the panel; plain Labels may sit anywhere (a HUD on a dark game), so a
				# dark text colour goes on the PanelLabel variation, not on every Label
				colors["TooltipLabel/colors/font_color"] = text
				colors["PanelLabel/colors/font_color"] = text
			"field":
				colors["LineEdit/colors/font_color"] = text
				colors["LineEdit/colors/font_placeholder_color"] = Color(text, 0.5)
				colors["TextEdit/colors/font_color"] = text
	return colors


static func _middle_luminance(img: Image) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var sum := 0.0
	var n := 0
	for y in range(h / 4, maxi(h / 4 + 1, h * 3 / 4)):
		for x in range(w / 4, maxi(w / 4 + 1, w * 3 / 4)):
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				sum += c.get_luminance()
				n += 1
	return sum / maxi(1, n)


static func _memory_style(img: Image, m: Dictionary, tile: bool, role: String) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	sb.texture_margin_left = m["left"]
	sb.texture_margin_top = m["top"]
	sb.texture_margin_right = m["right"]
	sb.texture_margin_bottom = m["bottom"]
	if tile:
		var axes := Slice.tile_axes(m)
		if axes.x:
			sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		if axes.y:
			sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	if role == "button_pressed":
		sb.content_margin_top = int(m["top"]) + 2
		sb.content_margin_bottom = maxi(0, int(m["bottom"]) - 2)
	return sb


## Every element's preview strip, stacked, with a 1-line gap.
static func _preview_sheet(elements: Array) -> Image:
	var strips: Array[Image] = []
	var w := 0
	var h := 0
	for e: Dictionary in elements:
		var s := Slice.preview(e["image"], e["margins"], e["textured"] and Edition.FULL)
		strips.append(s)
		w = maxi(w, s.get_width())
		h += s.get_height()
	var out := Image.create(maxi(1, w), maxi(1, h), false, Image.FORMAT_RGBA8)
	out.fill(Color(0.13, 0.13, 0.16))
	var y := 0
	for s in strips:
		out.blit_rect(s, Rect2i(Vector2i.ZERO, s.get_size()), Vector2i(0, y))
		y += s.get_height()
	return out


static func _load(path: String) -> Image:
	if path.is_empty():
		return null
	var img := Image.load_from_file(Slice.abs_path(path))
	if img == null or img.is_empty():
		return null
	return Slice.rgba(img)
