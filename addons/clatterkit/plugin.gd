@tool
extends EditorPlugin

signal transfer_finished(reply: Array)

const CACHE_LIMIT := 16 * 1024 * 1024
const SITE := "https://clatterkit.com"
const FOLDER := "res://audio/clatterkit"
const PAGE_SIZE := 20
const INK := Color("#f5f6fa")
const MUTED := Color("#a6afbd")
const SURFACE := Color("#262932")
const BASE := Color("#181a20")
const ACCENT := Color("#ff4768")
const MINT := Color("#8de2ba")

var cache := {}
var cache_bytes := 0
var downloading := false
var restore_focus := false
var card: PanelContainer
var panel: PanelContainer
var query: LineEdit
var results: Tree
var info: Label
var meta: Label
var status: Label
var count: Label
var previous: Button
var next: Button
var preview: Button
var save: Button
var assign: Button
var page: Button
var star: Button
var favorites_button: Button
var search_button: Button
var chips: Array[Button] = []
var wave: Control
var clock: Label
var volume: HSlider
var empty: Label
var http: HTTPRequest
var player: AudioStreamPlayer
var timer: Timer
var scale: float
var favorites: Dictionary
var saved_view := false
var peaks := PackedFloat32Array()
var rows: Array[TreeItem] = []
var current := -1
var term := ""
var offset := 0
var more := false
var sound := {}
var audio := PackedByteArray()
var busy := false
var target: Node
var scene: Node
var deadline: int


func _box(color: Color, radius := 7, x := 8, y := 4) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(roundi(radius * scale))
	box.content_margin_left = x * scale
	box.content_margin_right = x * scale
	box.content_margin_top = y * scale
	box.content_margin_bottom = y * scale
	return box


func _icon(key: String) -> Texture2D:
	return EditorInterface.get_base_control().get_theme_icon(key, "EditorIcons")


func _label(parent: Control, title: String, size := 13, color := MUTED) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", roundi(size * scale))
	label.add_theme_color_override("font_color", color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label


func _button(parent: Control, title: String, action: Callable, tip := "", primary := false) -> Button:
	var button := Button.new()
	button.text = title
	button.tooltip_text = tip
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	button.add_theme_font_size_override("font_size", roundi(13 * scale))
	button.add_theme_stylebox_override("normal", _box(INK if primary else SURFACE))
	button.add_theme_stylebox_override("hover", _box(Color.WHITE if primary else Color("#404452")))
	button.add_theme_stylebox_override("pressed", _box(Color("#cbd1dd") if primary else Color("#484e60")))
	button.add_theme_stylebox_override("disabled", _box(SURFACE))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, BASE if primary else INK)
	button.add_theme_color_override("font_disabled_color", MUTED)
	parent.add_child(button)
	return button


func _bar(parent: Control, gap := 7) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", int(gap * scale))
	parent.add_child(bar)
	return bar


func _enter_tree() -> void:
	scale = EditorInterface.get_editor_scale()
	favorites = EditorInterface.get_editor_settings().get_project_metadata("clatterkit", "favorites", {})
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(BASE, 9, 12, 10))
	panel.custom_minimum_size.y = 282 * scale
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", int(9 * scale))
	panel.add_child(layout)
	var top := _bar(layout)
	var brand := _label(top, "Clatterkit ", 18, INK)
	brand.add_theme_font_override("font", EditorInterface.get_base_control().get_theme_font("bold", "EditorFonts"))
	brand.custom_minimum_size.x = 100 * scale
	query = LineEdit.new()
	query.placeholder_text = "Search sound effects and music"
	query.clear_button_enabled = true
	query.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	query.add_theme_stylebox_override("normal", _box(SURFACE, 8, 11, 6))
	query.add_theme_color_override("font_color", INK)
	query.add_theme_color_override("font_placeholder_color", MUTED)
	query.text_submitted.connect(func(_text): _search(0))
	top.add_child(query)
	search_button = _button(top, "Search", _search_or_cancel, "Search Clatterkit (Enter)")
	for topic in ["Footsteps", "Rain", "UI", "Impacts", "Ambience"]:
		chips.append(_button(top, topic, _topic.bind(topic)))
	favorites_button = _button(top, "Favorites", _show_favorites, "Sounds saved for this project")
	favorites_button.icon = _icon("Favorites")
	var body := _bar(layout, 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	_build_results(left)
	_build_player(body)
	var footer := _bar(left)
	status = _label(footer, "")
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count = _label(footer, "")
	count.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	previous = _button(footer, "‹", func(): _search(offset - PAGE_SIZE), "Previous page")
	next = _button(footer, "›", func(): _search(offset + PAGE_SIZE), "Next page")
	http = HTTPRequest.new()
	http.timeout = 30
	http.max_redirects = 0
	http.body_size_limit = 32 * 1024 * 1024
	http.request_completed.connect(func(result, code, _headers, bytes): transfer_finished.emit([result, code, bytes]))
	panel.add_child(http)
	player = AudioStreamPlayer.new()
	player.volume_linear = volume.value
	panel.add_child(player)
	player.finished.connect(_stop_preview)
	timer = Timer.new()
	timer.wait_time = 0.2
	panel.add_child(timer)
	timer.timeout.connect(_check_import)
	panel.resized.connect(_resize)
	panel.visibility_changed.connect(_visibility)
	EditorInterface.get_selection().selection_changed.connect(_refresh)
	add_control_to_bottom_panel(panel, "Clatterkit")
	_reset()
	_finish("Choose a topic or enter a search.")
	_resize()


func _build_results(left: Control) -> void:
	results = Tree.new()
	results.hide_root = true
	results.columns = 5
	results.select_mode = Tree.SELECT_ROW
	results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	results.add_theme_stylebox_override("panel", _box(BASE, 0, 0, 0))
	var outline := _box(Color.TRANSPARENT, 7, 0, 0)
	outline.set_border_width_all(maxi(1, roundi(scale)))
	outline.border_color = Color("#57627b")
	results.add_theme_stylebox_override("focus", outline)
	for key in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		results.add_theme_stylebox_override(key, _box(Color("#343949"), 6, 0, 0))
	results.add_theme_stylebox_override("hovered", _box(SURFACE, 6, 0, 0))
	results.add_theme_constant_override("v_separation", roundi(9 * scale))
	results.add_theme_constant_override("inner_item_margin_left", roundi(5 * scale))
	results.add_theme_font_size_override("font_size", roundi(14 * scale))
	for i in [0, 2, 3, 4]:
		results.set_column_expand(i, false)
	results.set_column_custom_minimum_width(0, roundi(38 * scale))
	results.set_column_custom_minimum_width(3, roundi(66 * scale))
	results.item_selected.connect(_select)
	results.item_activated.connect(_listen)
	results.gui_input.connect(_result_input)
	left.add_child(results)
	empty = _label(results, "Find your first sound\nTry “footsteps on gravel” or “soft menu click”.", 15)
	empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_player(body: Control) -> void:
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(Color("#20232b"), 9, 12, 9))
	card.custom_minimum_size.x = 320 * scale
	body.add_child(card)
	var right := VBoxContainer.new()
	card.add_child(right)
	var title := _bar(right, 4)
	info = _label(title, "", 16, INK)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_override("font", EditorInterface.get_base_control().get_theme_font("bold", "EditorFonts"))
	star = _button(title, "☆", _favorite, "Add to favorites")
	star.add_theme_font_size_override("font_size", roundi(18 * scale))
	page = _button(title, "↗", _open_page, "Open sound page and license")
	meta = _label(right, "")
	wave = Control.new()
	wave.custom_minimum_size.y = 44 * scale
	wave.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wave.draw.connect(_draw_wave)
	wave.gui_input.connect(_seek)
	wave.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	wave.tooltip_text = "Click to play from this position"
	right.add_child(wave)
	var transport := _bar(right)
	preview = _button(transport, "", _listen, "Play or stop (Space in results)", true)
	preview.add_theme_color_override("icon_normal_color", BASE)
	preview.add_theme_color_override("icon_hover_color", BASE)
	preview.add_theme_color_override("icon_focus_color", BASE)
	clock = _label(transport, "", 13, INK)
	clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var speaker := TextureRect.new()
	speaker.texture = _icon("AudioStreamPlayer")
	speaker.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	transport.add_child(speaker)
	volume = HSlider.new()
	volume.custom_minimum_size.x = 84 * scale
	volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume.max_value = 1.0
	volume.step = 0.01
	volume.value = EditorInterface.get_editor_settings().get_project_metadata("clatterkit", "volume", 0.55)
	volume.tooltip_text = "Preview volume"
	volume.value_changed.connect(func(value): player.volume_linear = value)
	transport.add_child(volume)
	var actions := _bar(right)
	save = _button(actions, "Import", _save_or_show, FOLDER, true)
	assign = _button(actions, "Assign", _import.bind(true))
	assign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	assign.clip_text = true


func _resize() -> void:
	var width := panel.size.x / scale
	card.custom_minimum_size.x = (270 if width < 735 else 320) * scale
	results.set_column_custom_minimum_width(3, roundi(66 * scale) if width > 700 else 0)
	for i in chips.size():
		chips[i].visible = width > 680 + i * 95
	favorites_button.text = "Favorites" if width > 650 else ""
	info.add_theme_font_size_override("font_size", roundi((14 if width < 735 else 16) * scale))
	results.set_column_custom_minimum_width(2, roundi(105 * scale) if width > 940 else 0)
	results.set_column_custom_minimum_width(4, roundi(117 * scale) if width > 795 else 0)
	for row in rows:
		_columns(row, width)


func _visibility() -> void:
	if not panel.is_visible_in_tree():
		if player.playing:
			_stop_preview()
		if downloading:
			_search_or_cancel()


func _exit_tree() -> void:
	EditorInterface.get_editor_settings().set_project_metadata("clatterkit", "volume", volume.value)
	EditorInterface.get_selection().selection_changed.disconnect(_refresh)
	http.cancel_request()
	player.stop()
	timer.stop()
	panel.visibility_changed.disconnect(_visibility)
	remove_control_from_bottom_panel(panel)
	panel.free()
	rows.clear()
	chips.clear()
	cache.clear()
	cache_bytes = 0
	downloading = false
	sound = {}
	audio = PackedByteArray()
	busy = false
	saved_view = false
	target = null
	scene = null


func _selected_player() -> Node:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	if nodes.size() == 1:
		var node := nodes[0]
		if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
			return node
	return null


func _refresh() -> void:
	search_button.disabled = busy and not downloading
	search_button.text = "Cancel" if downloading else "Search"
	search_button.tooltip_text = "Cancel download" if downloading else "Search Clatterkit (Enter)"
	favorites_button.disabled = busy
	for chip in chips:
		chip.disabled = busy
	previous.visible = more or offset > 0
	next.visible = previous.visible
	previous.disabled = busy or offset == 0
	next.disabled = busy or not more
	results.mouse_filter = Control.MOUSE_FILTER_IGNORE if busy else Control.MOUSE_FILTER_STOP
	results.focus_mode = Control.FOCUS_NONE if busy else Control.FOCUS_ALL
	preview.icon = _icon("Stop" if player.playing else "Play")
	preview.disabled = busy or sound.is_empty()
	page.disabled = sound.is_empty()
	star.disabled = preview.disabled
	var liked := favorites.has(sound.get("id", ""))
	star.text = "★" if liked else "☆"
	star.tooltip_text = "Remove favorite" if liked else "Add to favorites"
	star.add_theme_color_override("font_color", Color("#ffcc68") if liked else MUTED)
	save.disabled = preview.disabled
	save.text = "Show file" if not sound.is_empty() and FileAccess.file_exists(_path()) else "Import"
	var node := _selected_player()
	assign.disabled = save.disabled or node == null
	assign.text = "Assign to " + str(node.name) if node else "Select an audio player"
	assign.tooltip_text = "Import and assign to " + str(node.name) if node else "Select an AudioStreamPlayer, AudioStreamPlayer2D or AudioStreamPlayer3D in the scene."
	if current >= 0:
		rows[current].set_button(0, 0, preview.icon)
	_tick()


func _finish(message: String) -> void:
	busy = false
	downloading = false
	status.text = message
	status.tooltip_text = message
	_refresh()
	if restore_focus and panel.is_visible_in_tree() and not rows.is_empty():
		results.grab_focus()
	restore_focus = false


func _search_or_cancel() -> void:
	if downloading:
		http.cancel_request()
		transfer_finished.emit([])
	else:
		_search(0)


func _fetch(url: String) -> PackedByteArray:
	restore_focus = results.has_focus()
	downloading = true
	busy = true
	_refresh()
	if http.request(url, ["User-Agent: Clatterkit-Godot/1.1"]) != OK:
		_finish("Could not start request. Try again.")
		return PackedByteArray()
	var reply: Array = await transfer_finished
	downloading = false
	if reply.is_empty():
		_finish("Canceled")
		return PackedByteArray()
	if reply[1] == 429:
		_finish("Search limit reached. Try again in five minutes.")
	elif reply[1] == 403:
		_finish("Open the sound page to check download access.")
	elif reply[0] != HTTPRequest.RESULT_SUCCESS or reply[1] != 200 or reply[2].is_empty():
		_finish("Request failed (HTTP %d). Check your connection and retry." % reply[1])
	else:
		return reply[2]
	return PackedByteArray()


func _reset() -> void:
	player.stop()
	player.stream = null
	peaks.clear()
	audio = PackedByteArray()
	sound = {}
	current = -1
	rows.clear()
	results.clear()
	results.create_item()
	more = false
	offset = 0
	count.text = ""
	info.tooltip_text = ""
	meta.tooltip_text = ""
	info.text = "Sound preview"
	meta.text = "Choose a sound to listen"
	empty.show()


func _topic(topic: String) -> void:
	query.text = topic
	_search(0)


func _search(start: int) -> void:
	if busy:
		return
	if start == 0:
		term = query.text.strip_edges()
	query.text = term
	saved_view = false
	_reset()
	if term.is_empty():
		empty.text = "Try “footsteps on gravel” or “soft menu click”."
		_finish("Enter a search term.")
		return
	empty.text = "Searching for “%s”…" % term
	status.text = "Searching Clatterkit…"
	var url := SITE + "/api/search?free=1&q=%s&limit=%d&offset=%d" % [term.uri_encode(), PAGE_SIZE, start]
	var body := await _fetch(url)
	empty.text = "Search canceled." if status.text == "Canceled" else "Search unavailable. Try again."
	if body.is_empty():
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary or not data.get("results") is Array:
		_finish("Unexpected search response. Try again.")
		return
	offset = start
	more = data.has("next_offset")
	_populate(data.results, int(data.total))


func _show_favorites() -> void:
	_reset()
	saved_view = true
	query.clear()
	_populate(favorites.values(), favorites.size())


func _favorite() -> void:
	if favorites.has(sound.id):
		favorites.erase(sound.id)
	else:
		favorites[sound.id] = sound
	EditorInterface.get_editor_settings().set_project_metadata("clatterkit", "favorites", favorites)
	if saved_view:
		_show_favorites()
	else:
		_finish("Added to favorites" if favorites.has(sound.id) else "Removed from favorites")


func _populate(items: Array, total: int) -> void:
	for item in items:
		if not item is Dictionary or item.get("access") != "free" or item.get("format") not in ["mp3", "wav"]:
			continue
		var slug := str(item.get("id", ""))
		if slug.is_empty() or not ("s" + slug.replace("-", "_")).is_valid_ascii_identifier():
			continue
		var row := results.create_item()
		row.set_metadata(0, item)
		row.add_button(0, _icon("Play"), 0, false, "Play or stop")
		row.set_text(1, item.name)
		row.set_custom_color(1, INK)
		row.set_tooltip_text(1, item.name + "\n" + str(item.get("description", "")))
		row.set_custom_color(3, MUTED)
		row.set_custom_color(2, MUTED)
		row.set_custom_color(4, MINT if _license(item) == "CC0" else Color("#ffcd8b"))
		row.set_tooltip_text(4, str(item.get("license", {}).get("summary", "")))
		_columns(row, panel.size.x / scale)
		rows.append(row)
	empty.visible = rows.is_empty()
	if rows.is_empty():
		empty.text = "Click ☆ on a sound to save it here." if saved_view else "No matches. Try fewer words."
		_finish("Favorites" if saved_view else "No results")
		return
	count.text = "%d favorites" % total if saved_view else "%d–%d of %d" % [offset + 1, offset + rows.size(), total]
	busy = false
	rows[0].select(1)
	results.scroll_to_item(rows[0])
	if panel.is_visible_in_tree():
		results.grab_focus()


func _columns(row: TreeItem, width: float) -> void:
	var item: Dictionary = row.get_metadata(0)
	row.set_text(3, "%.1f s" % _duration(item) if width > 700 else "")
	row.set_text(2, str(item.get("type", "")).capitalize() if width > 940 else "")
	row.set_text(4, _license(item) if width > 795 else "")


func _license(item: Dictionary) -> String:
	if item.get("license", {}).get("id") == "CC0-1.0":
		return "CC0"
	return "Free in beta" if item.get("free_during_beta", false) else "See license"


func _duration(item: Dictionary) -> float:
	return float(item.length_seconds) if item.get("length_seconds") else 0.0


func _result_input(event: InputEvent) -> void:
	if busy:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		results.accept_event()
		_listen()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var row := results.get_item_at_position(event.position)
		if row and results.get_column_at_position(event.position) == 0:
			results.accept_event()
			row.select(1)
			_listen()


func _select() -> void:
	var index := rows.find(results.get_selected())
	if index < 0 or current == index or busy:
		return
	player.stop()
	if current >= 0:
		rows[current].set_button(0, 0, _icon("Play"))
	player.stream = null
	audio = PackedByteArray()
	peaks.clear()
	current = index
	sound = rows[index].get_metadata(0)
	info.text = sound.name
	info.tooltip_text = sound.name
	meta.text = "%s   ·   %s   ·   %s" % [sound.format.to_upper(), str(sound.get("type", "")).capitalize(), "Beta · Paid license" if sound.get("free_during_beta", false) else _license(sound)]
	meta.tooltip_text = str(sound.get("license", {}).get("summary", ""))
	_finish("Space to play   ·   ↑ ↓ to browse")


func _open_page() -> void:
	OS.shell_open(SITE + "/sound/" + sound.id)


func _save_or_show() -> void:
	if FileAccess.file_exists(_path()):
		EditorInterface.get_file_system_dock().navigate_to_path(_path())
	else:
		_import(false)


func _stop_preview() -> void:
	player.stop()
	_finish("Space to play   ·   ↑ ↓ to browse")


func _process(_delta: float) -> void:
	if is_instance_valid(player) and player.playing:
		_tick()


func _tick() -> void:
	var length := player.stream.get_length() if player.stream else _duration(sound)
	var pos := player.get_playback_position() if player.playing else 0.0
	clock.text = "%.1f / %.1f s" % [pos, length]
	wave.queue_redraw()


func _draw_wave() -> void:
	var middle := wave.size.y / 2
	var width := wave.size.x
	var progress := player.get_playback_position() / player.stream.get_length() if player.playing else 0.0
	if peaks.is_empty():
		wave.draw_line(Vector2(0, middle), Vector2(width, middle), Color("#525965"), 2 * scale)
		wave.draw_line(Vector2(0, middle), Vector2(width * progress, middle), ACCENT, 2 * scale)
	else:
		var step := width / peaks.size()
		for i in peaks.size():
			var x := (i + 0.5) * step
			var h := maxf(scale, middle * peaks[i] * 0.93)
			wave.draw_line(Vector2(x, middle - h), Vector2(x, middle + h), ACCENT if x < width * progress else MUTED, step * 0.66)
	if player.playing:
		wave.draw_line(Vector2(width * progress, 0), Vector2(width * progress, wave.size.y), ACCENT, 2 * scale)


func _seek(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not busy and not sound.is_empty():
		var fraction := clampf(event.position.x / wave.size.x, 0, 0.999)
		if await _load_audio():
			player.play(player.stream.get_length() * fraction)
			_finish("Click the waveform to seek")


# Sample short clips in small batches. Long tracks use a simple seek bar.
func _measure(stream: AudioStream) -> void:
	if stream.get_length() > 30:
		return
	var playback := stream.instantiate_playback()
	playback.start()
	var frames := maxi(1, int(stream.get_length() * AudioServer.get_mix_rate() / 80))
	var values := PackedFloat32Array()
	var peak := 0.001
	for i in 80:
		if i % 20 == 0:
			await get_tree().process_frame
			if not is_instance_valid(player) or player.stream != stream:
				return
		var samples := playback.mix_audio(1.0, frames)
		var level := 0.0
		for j in range(0, samples.size(), maxi(1, int(frames * 0.01))):
			level = maxf(level, maxf(absf(samples[j].x), absf(samples[j].y)))
		peak = maxf(peak, level)
		values.append(level)
	playback.stop()
	for i in values.size():
		values[i] = sqrt(values[i] / peak)
	peaks = values
	wave.queue_redraw()


func _load_audio() -> bool:
	if not audio.is_empty():
		return true
	if cache.has(_path()):
		return _decode(cache[_path()])
	status.text = "Loading sound…"
	var bytes := await _fetch(SITE + "/dl/" + sound.id + "." + sound.format)
	if bytes.is_empty():
		return false
	if not _decode(bytes):
		return false
	if bytes.size() <= CACHE_LIMIT:
		while cache_bytes + bytes.size() > CACHE_LIMIT:
			var oldest: String = cache.keys()[0]
			cache_bytes -= cache[oldest].size()
			cache.erase(oldest)
		cache[_path()] = bytes
		cache_bytes += bytes.size()
	return true


func _decode(bytes: PackedByteArray) -> bool:
	var stream: AudioStream
	if sound.format == "wav":
		stream = AudioStreamWAV.load_from_buffer(bytes)
	else:
		stream = AudioStreamMP3.load_from_buffer(bytes)
	if not stream or stream.get_length() <= 0:
		_finish("Could not decode this sound.")
		return false
	audio = bytes
	player.stream = stream
	_measure(stream)
	return true


func _listen() -> void:
	if busy or sound.is_empty():
		return
	if player.playing:
		_stop_preview()
	elif await _load_audio():
		player.play()
		_finish("Click the waveform to seek")


func _path() -> String:
	return FOLDER + "/" + sound.id + "." + sound.format


func _import(bind_player: bool) -> void:
	if busy or sound.is_empty():
		return
	target = _selected_player() if bind_player else null
	scene = EditorInterface.get_edited_scene_root()
	player.stop()
	if not await _load_audio():
		return
	var path := _path()
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_bytes(path) != audio:
			_finish("A different file already exists at " + path)
			return
	else:
		if DirAccess.make_dir_recursive_absolute(FOLDER) != OK:
			_finish("Cannot create " + FOLDER)
			return
		var file := FileAccess.open(path, FileAccess.WRITE)
		if not file:
			_finish("Cannot write " + path)
			return
		file.store_buffer(audio)
		file.close()
		if FileAccess.get_file_as_bytes(path) != audio:
			DirAccess.remove_absolute(path)
			_finish("Incomplete write. Check disk space.")
			return
	busy = true
	_refresh()
	status.text = "Waiting for Godot to import…"
	deadline = Time.get_ticks_msec() + 30000
	EditorInterface.get_resource_filesystem().scan()
	timer.start()


func _check_import() -> void:
	var path := _path()
	if Time.get_ticks_msec() >= deadline:
		timer.stop()
		_finish("Saved " + path + ". Check Godot’s import log before assigning.")
		return
	if EditorInterface.get_resource_filesystem().is_scanning() or not FileAccess.file_exists(path + ".import"):
		return
	timer.stop()
	var stream := ResourceLoader.load(path) as AudioStream
	if not stream:
		_finish("Godot could not import " + path)
		return
	if not is_instance_valid(target) or target != _selected_player() or scene != EditorInterface.get_edited_scene_root():
		_finish("Imported " + path)
		return
	var undo := get_undo_redo()
	undo.create_action("Assign Clatterkit sound", UndoRedo.MERGE_DISABLE, target)
	undo.add_do_property(target, "stream", stream)
	undo.add_undo_property(target, "stream", target.get("stream"))
	undo.commit_action()
	_finish("Assigned %s to %s" % [sound.name, target.name])
