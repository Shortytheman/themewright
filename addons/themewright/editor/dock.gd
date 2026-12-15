@tool
extends ScrollContainer
## Themewright editor dock: pick UI art, press Make styles, see real controls wearing it.

const Pipeline := preload("../core/pipeline.gd")
const SETTINGS := "themewright"
const IMAGE_EXTENSIONS: Array[String] = ["png", "jpg", "jpeg", "webp"]

var _box: VBoxContainer
var _sources: LineEdit
var _output: LineEdit
var _prefix: LineEdit
var _sheet: CheckBox
var _scale: SpinBox
var _symmetric: CheckBox
var _states: CheckBox
var _tile: CheckBox
var _theme: CheckBox
var _log: RichTextLabel
var _live: PanelContainer
var _live_controls: Dictionary = {}
var _margins: TextureRect
var _file_dialog: EditorFileDialog
var _full_only: Array[Control] = []
var _remembered: Dictionary = {}


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)

	_sources = _path_row("UI image(s)", "", _pick_sources)
	_sources.placeholder_text = "drag one or more images here"
	_sources.tooltip_text = "One image per element, or (Full) a sheet with many. Separate several with commas."
	_sources.set_drag_forwarding(Callable(), _can_drop.bind(true), _drop.bind(_sources, true))
	_output = _path_row("Output folder", "res://ui", Callable())
	_output.set_drag_forwarding(Callable(), _can_drop.bind(false), _drop.bind(_output, false))
	_prefix = LineEdit.new()
	_prefix.placeholder_text = "default: the image's name"
	_labeled("Name", _prefix)

	_sheet = _check("Sheet with many elements (split it)", false)
	_full_only.append(_sheet)
	_scale = SpinBox.new()
	_scale.min_value = 0.1
	_scale.max_value = 4.0
	_scale.step = 0.05
	_scale.value = 1.0
	_scale.tooltip_text = "Generated UI art is often 2-4x too big. 0.5 halves it."
	_labeled("Scale", _scale)
	_symmetric = _check("Equal margins on opposite sides", true)
	_states = _check("Make hover / pressed / disabled buttons", true)
	_tile = _check("Tile textured middles", true)
	_theme = _check("Theme (.tres) for the whole UI", true)
	_full_only.append_array([_states, _tile, _theme])

	if not Pipeline.is_full():
		for c in _full_only:
			c.visible = false
		var upsell := Label.new()
		upsell.text = "Themewright Lite. Full adds: splitting whole UI sheets, guessing what each element is, generated button states, tiled textured middles, a ready Theme, and a command line."
		upsell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		upsell.modulate = Color(1, 1, 1, 0.7)
		_box.add_child(upsell)

	var run := Button.new()
	run.text = "Make styles"
	run.pressed.connect(_run)
	_box.add_child(run)

	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.fit_content = true
	_log.custom_minimum_size = Vector2(0, 50)
	_log.selection_enabled = true
	_box.add_child(_log)

	_build_live_preview()
	_margins = TextureRect.new()
	_margins.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_margins.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	_margins.custom_minimum_size = Vector2(0, 160)
	_margins.tooltip_text = "Each element at several sizes; the blue lines are the 9-slice margins"
	_margins.visible = false
	_box.add_child(_margins)

	_remembered = {"sources": _sources, "output": _output, "prefix": _prefix, "sheet": _sheet, "scale": _scale,
		"symmetric": _symmetric, "states": _states, "tile": _tile, "theme": _theme}
	_load_settings()


## Real controls that wear the new styles as soon as they are made (before importing).
func _build_live_preview() -> void:
	_live = PanelContainer.new()
	_live.visible = false
	_box.add_child(_live)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_live.add_child(v)
	var title := Label.new()
	title.text = "Live preview"
	v.add_child(title)
	var play := Button.new()
	play.text = "Play"
	v.add_child(play)
	var locked := Button.new()
	locked.text = "Locked"
	locked.disabled = true
	v.add_child(locked)
	var field := LineEdit.new()
	field.placeholder_text = "Your name"
	v.add_child(field)
	var bar := ProgressBar.new()
	bar.value = 65
	bar.custom_minimum_size = Vector2(0, 18)
	v.add_child(bar)
	_live_controls = {"panel": _live, "title": title, "play": play, "locked": locked, "field": field, "bar": bar}


func _run() -> void:
	var opts := Pipeline.Options.new()
	for part in _sources.text.split(",", false):
		if not part.strip_edges().is_empty():
			opts.sources.append(part.strip_edges())
	opts.output_dir = _output.text.strip_edges()
	if opts.sources.is_empty() or opts.output_dir.is_empty():
		_log.text = "Pick one or more UI images and an output folder."
		return
	opts.prefix = _prefix.text.strip_edges()
	opts.scale = _scale.value
	opts.symmetric = _symmetric.button_pressed
	var full := Pipeline.is_full()
	opts.sheet = _sheet.button_pressed and full
	opts.states = _states.button_pressed and full
	opts.tile_textured = _tile.button_pressed and full
	opts.theme = _theme.button_pressed and full
	_save_settings()
	_log.text = "Working…"
	var report := Pipeline.run(opts)

	var lines := PackedStringArray()
	for w: String in report["warnings"]:
		lines.append("[color=orange]%s[/color]" % w)
	if report["elements"].is_empty():
		lines.append("[color=red][b]Nothing was made.[/b][/color] Check the image paths.")
	else:
		lines.append("[color=green][b]Done:[/b][/color] %d styles in [b]%s[/b]" % [report["elements"].size(), opts.output_dir])
		for e: Dictionary in report["elements"]:
			var m: Dictionary = e["margins"]
			lines.append("  %s: margins %d, %d, %d, %d" % [e["name"], m["left"], m["top"], m["right"], m["bottom"]])
		if not report["theme"].is_empty():
			lines.append("Theme: %s  (set it as the [b]theme[/b] of your top Control, or as the project's custom theme)" % report["theme"])
	_log.text = "\n".join(lines)
	_apply_live(report)

	if not report["preview"].is_empty():
		var img := Image.load_from_file(ProjectSettings.globalize_path(report["preview"]))
		if img != null and not img.is_empty():
			_margins.texture = ImageTexture.create_from_image(img)
			_margins.custom_minimum_size = Vector2(0, minf(420.0, img.get_height() * 0.5))
			_margins.visible = true
	var target: String = report["theme"] if not report["theme"].is_empty() else opts.output_dir
	var fs := EditorInterface.get_resource_filesystem()
	if opts.output_dir.begins_with("res://"):
		fs.filesystem_changed.connect(func() -> void: EditorInterface.get_file_system_dock().navigate_to_path(target), CONNECT_ONE_SHOT)
	fs.scan()


func _apply_live(report: Dictionary) -> void:
	var styles: Dictionary = report["styles"]
	var colors: Dictionary = report["colors"]
	if styles.is_empty():
		_live.visible = false
		return
	var c := _live_controls
	if styles.has("panel"):
		(c["panel"] as Control).add_theme_stylebox_override("panel", styles["panel"])
	var base: StyleBox = styles.get("button", styles.get("element"))
	for key: String in ["play", "locked"]:
		var b: Button = c[key]
		if base != null:
			for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
				var role := "button" if state == "normal" or state == "focus" else "button_" + state
				var s: StyleBox = styles.get(role, base)
				if state == "focus":
					s = StyleBoxEmpty.new()
				b.add_theme_stylebox_override(state, s)
		for key_color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color"]:
			if colors.has("Button/colors/" + key_color):
				b.add_theme_color_override(key_color, colors["Button/colors/" + key_color])
	if styles.has("field"):
		var f: LineEdit = c["field"]
		f.add_theme_stylebox_override("normal", styles["field"])
		f.add_theme_stylebox_override("focus", styles["field"])
		if colors.has("LineEdit/colors/font_color"):
			f.add_theme_color_override("font_color", colors["LineEdit/colors/font_color"])
			f.add_theme_color_override("font_placeholder_color", colors["LineEdit/colors/font_placeholder_color"])
	if styles.has("bar_bg"):
		(c["bar"] as ProgressBar).add_theme_stylebox_override("background", styles["bar_bg"])
	if styles.has("bar_fill"):
		(c["bar"] as ProgressBar).add_theme_stylebox_override("fill", styles["bar_fill"])
	if colors.has("Label/colors/font_color"):
		(c["title"] as Label).add_theme_color_override("font_color", colors["Label/colors/font_color"])
	(c["field"] as Control).visible = styles.has("field")
	(c["bar"] as Control).visible = styles.has("bar_bg") or styles.has("bar_fill")
	_live.visible = true


func _first_drops(data: Variant, want_file: bool) -> PackedStringArray:
	var out := PackedStringArray()
	if typeof(data) != TYPE_DICTIONARY or not (data as Dictionary).has("files"):
		return out
	for p: String in data["files"]:
		if want_file and p.get_extension().to_lower() in IMAGE_EXTENSIONS:
			out.append(p)
		if not want_file and p.ends_with("/"):
			out.append(p.trim_suffix("/") if p != "res://" else p)
			break
	return out


func _can_drop(_at: Vector2, data: Variant, want_file: bool) -> bool:
	return not _first_drops(data, want_file).is_empty()


func _drop(_at: Vector2, data: Variant, edit: LineEdit, want_file: bool) -> void:
	edit.text = ", ".join(_first_drops(data, want_file))


func _save_settings() -> void:
	var s := EditorInterface.get_editor_settings()
	for key: String in _remembered:
		s.set_project_metadata(SETTINGS, key, _value_of(_remembered[key]))


func _load_settings() -> void:
	var s := EditorInterface.get_editor_settings()
	for key: String in _remembered:
		var c: Control = _remembered[key]
		var v: Variant = s.get_project_metadata(SETTINGS, key, _value_of(c))
		if c is LineEdit:
			(c as LineEdit).text = str(v)
		elif c is CheckBox:
			(c as CheckBox).button_pressed = bool(v)
		elif c is Range:
			(c as Range).value = float(v)


func _value_of(c: Control) -> Variant:
	if c is LineEdit:
		return (c as LineEdit).text
	if c is CheckBox:
		return (c as CheckBox).button_pressed
	return (c as Range).value


func _pick_sources() -> void:
	if _file_dialog == null:
		_file_dialog = EditorFileDialog.new()
		_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
		_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images"])
		_file_dialog.files_selected.connect(func(paths: PackedStringArray) -> void:
			var local := PackedStringArray()
			for p in paths:
				local.append(ProjectSettings.localize_path(p))
			_sources.text = ", ".join(local))
		_box.add_child(_file_dialog)
	_file_dialog.popup_file_dialog()


func _path_row(label: String, value: String, on_browse: Callable) -> LineEdit:
	var row := HBoxContainer.new()
	var edit := LineEdit.new()
	edit.text = value
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	if on_browse.is_valid():
		var b := Button.new()
		b.text = "…"
		b.pressed.connect(on_browse)
		row.add_child(b)
	_labeled(label, row)
	return edit


func _labeled(label: String, control: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	var l := Label.new()
	l.text = label
	box.add_child(l)
	box.add_child(control)
	_box.add_child(box)
	return box


func _check(text: String, on: bool) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	_box.add_child(c)
	return c
