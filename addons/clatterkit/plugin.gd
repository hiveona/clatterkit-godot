@tool
extends EditorPlugin

signal transfer_finished(reply: Array)

const VERSION := "1.2.0"
const CACHE_LIMIT := 16 * 1024 * 1024
const SITE := "https://clatterkit.com"
const FOLDER := "res://audio/clatterkit"
const PAGE_SIZE := 20
const REDIRECT := "http://127.0.0.1/callback"
const FORMATS := ["ogg", "wav", "mp3"]
const FORMAT_NAMES := ["OGG · game-ready", "WAV · game-ready", "MP3 · original"]
const INK := Color("#f5f6fa")
const MUTED := Color("#a6afbd")
const SURFACE := Color("#262932")
const BASE := Color("#181a20")
const ACCENT := Color("#ff4768")
const MINT := Color("#8de2ba")
const GOLD := Color("#ffcd8b")

var cache := {}
var cache_bytes := 0
var downloading := false
var canceled := false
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
var kits_button: Button
var kits_menu: PopupMenu
var account_button: Button
var account_menu: PopupMenu
var search_button: Button
var free_only: CheckBox
var format_pick: OptionButton
var kit_import: Button
var chips: Array[Button] = []
var wave: Control
var clock: Label
var volume: HSlider
var empty: Label
var http: HTTPRequest
var auth_http: HTTPRequest
var player: AudioStreamPlayer
var timer: Timer
var scale: float
var favorites: Dictionary
var view := "search"
var kit := {}
var kit_list: Array = []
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
var import_path := ""
# Account: OAuth 2.1 with PKCE through the browser, back to a loopback port.
var auth := ConfigFile.new()
var listener: TCPServer
var callback: StreamPeerTCP
var callback_text := ""
var sign_in_until := 0
var verifier := ""
var state := ""
var redirect_uri := ""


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


func _setting(key: String, fallback: Variant) -> Variant:
	return EditorInterface.get_editor_settings().get_project_metadata("clatterkit", key, fallback)


func _remember(key: String, value: Variant) -> void:
	EditorInterface.get_editor_settings().set_project_metadata("clatterkit", key, value)


func _enter_tree() -> void:
	scale = EditorInterface.get_editor_scale()
	favorites = _setting("favorites", {})
	auth.load(_auth_file())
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
	for topic in ["Footsteps", "UI", "Impacts", "Ambience"]:
		chips.append(_button(top, topic, _topic.bind(topic)))
	kits_button = _button(top, "Game kits", _open_kits, "Ready-made sets: platformer, RPG combat, UI and more")
	kits_menu = PopupMenu.new()
	kits_menu.id_pressed.connect(_show_kit)
	panel.add_child(kits_menu)
	favorites_button = _button(top, "Favorites", _show_favorites, "Sounds saved for this project")
	favorites_button.icon = _icon("Favorites")
	account_button = _button(top, "Sign in", _account, "Sign in to download every free sound, or every sound with Pro")
	account_menu = PopupMenu.new()
	account_menu.id_pressed.connect(_account_action)
	panel.add_child(account_menu)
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
	kit_import = _button(footer, "Import kit", _import_kit, "Import one sound for every slot of this kit")
	free_only = CheckBox.new()
	free_only.text = "Free only"
	free_only.tooltip_text = "Only CC0 sounds. Pro has the whole library."
	free_only.add_theme_font_size_override("font_size", roundi(13 * scale))
	free_only.button_pressed = _setting("free_only", not auth.get_value("account", "pro", false))
	free_only.toggled.connect(_free_toggled)
	footer.add_child(free_only)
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
	auth_http = HTTPRequest.new()
	auth_http.timeout = 30
	auth_http.max_redirects = 0
	panel.add_child(auth_http)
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
	_finish("Choose a topic or a game kit, or enter a search.")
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
	volume.value = _setting("volume", 0.55)
	volume.tooltip_text = "Preview volume"
	volume.value_changed.connect(func(value): player.volume_linear = value)
	transport.add_child(volume)
	var actions := _bar(right)
	format_pick = OptionButton.new()
	for i in FORMATS.size():
		format_pick.add_item(FORMAT_NAMES[i], i)
	format_pick.tooltip_text = "File type to import. Game-ready takes have silence trimmed and even loudness."
	format_pick.select(maxi(0, FORMATS.find(_setting("format", "ogg"))))
	format_pick.item_selected.connect(func(i): _remember("format", FORMATS[i]); _refresh())
	format_pick.add_theme_font_size_override("font_size", roundi(13 * scale))
	actions.add_child(format_pick)
	save = _button(actions, "Import", _save_or_show, FOLDER, true)
	assign = _button(actions, "Assign", _import.bind(true))
	assign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	assign.clip_text = true


func _resize() -> void:
	var width := panel.size.x / scale
	card.custom_minimum_size.x = (300 if width < 735 else 350) * scale
	results.set_column_custom_minimum_width(3, roundi(66 * scale) if width > 700 else 0)
	for i in chips.size():
		chips[i].visible = width > 900 + i * 95
	favorites_button.text = "Favorites" if width > 650 else ""
	kits_button.text = "Game kits" if width > 560 else "Kits"
	info.add_theme_font_size_override("font_size", roundi((14 if width < 735 else 16) * scale))
	results.set_column_custom_minimum_width(2, roundi(105 * scale) if width > 940 else 0)
	results.set_column_custom_minimum_width(4, roundi(90 * scale) if width > 795 else 0)
	for row in rows:
		_columns(row, width)


func _visibility() -> void:
	if not panel.is_visible_in_tree():
		if player.playing:
			_stop_preview()
		if downloading:
			_search_or_cancel()


func _exit_tree() -> void:
	_remember("volume", volume.value)
	EditorInterface.get_selection().selection_changed.disconnect(_refresh)
	_stop_listening()
	http.cancel_request()
	auth_http.cancel_request()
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
	target = null
	scene = null


func _selected_player() -> Node:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	if nodes.size() == 1:
		var node := nodes[0]
		if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
			return node
	return null


func _paid(item: Dictionary) -> bool:
	return item.get("access", "free") != "free"


func _locked() -> bool:
	return _paid(sound) and not auth.get_value("account", "pro", false)


func _refresh() -> void:
	search_button.disabled = busy and not downloading
	search_button.text = "Cancel" if downloading else "Search"
	search_button.tooltip_text = "Cancel download" if downloading else "Search Clatterkit (Enter)"
	favorites_button.disabled = busy
	kits_button.disabled = busy
	free_only.disabled = busy
	for chip in chips:
		chip.disabled = busy
	kit_import.visible = view == "kit" and not rows.is_empty()
	kit_import.disabled = busy
	free_only.visible = view != "favorites"
	previous.visible = view == "search" and (more or offset > 0)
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
	format_pick.disabled = preview.disabled or _locked()
	save.disabled = preview.disabled
	var existing := _existing()
	save.text = "Get Pro" if _locked() and existing.is_empty() else ("Show file" if not existing.is_empty() else "Import")
	save.tooltip_text = existing if not existing.is_empty() else ("This sound comes with Pro" if _locked() else FOLDER)
	var node := _selected_player()
	assign.disabled = save.disabled or node == null or (_locked() and existing.is_empty())
	assign.text = "Assign to " + str(node.name) if node else "Select an audio player"
	assign.tooltip_text = "Import and assign to " + str(node.name) if node else "Select an AudioStreamPlayer, AudioStreamPlayer2D or AudioStreamPlayer3D in the scene."
	var who: String = auth.get_value("account", "name", "")
	account_button.text = ("Sign in…" if sign_in_until > 0 else "Sign in") if who.is_empty() else who + (" · Pro" if auth.get_value("account", "pro", false) else "")
	account_button.icon = _icon("Lock") if who.is_empty() else null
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
		canceled = true
		http.cancel_request()
		transfer_finished.emit([])
	else:
		_search(0)


# One request on the main HTTPRequest. Returns the body, or an empty array after showing why.
# api: send the account's token (only to clatterkit.com/api).
func _fetch(url: String, api := false) -> PackedByteArray:
	restore_focus = results.has_focus() or restore_focus
	downloading = true
	busy = true
	canceled = false
	_refresh()
	var headers := ["User-Agent: Clatterkit-Godot/" + VERSION]
	if api:
		var token := await _access_token()
		if not token.is_empty():
			headers.append("Authorization: Bearer " + token)
		if canceled:
			_finish("Canceled")
			return PackedByteArray()
	if http.request(url, headers) != OK:
		_finish("Could not start request. Try again.")
		return PackedByteArray()
	var reply: Array = await transfer_finished
	downloading = false
	if reply.is_empty():
		_finish("Canceled")
		return PackedByteArray()
	var code: int = reply[1]
	if api and code == 401 and auth.has_section_key("account", "refresh"):
		auth.set_value("account", "expires", 0)
		if not (await _access_token()).is_empty():
			return await _fetch(url, true)
		_finish("Signed out. Sign in again to download.")
		return PackedByteArray()
	if reply[0] == HTTPRequest.RESULT_SUCCESS and code == 200 and not reply[2].is_empty():
		return reply[2]
	var said = JSON.parse_string(reply[2].get_string_from_utf8()) if not reply[2].is_empty() else null
	var message: String = str(said.get("error", "")) if said is Dictionary else ""
	if message.is_empty():
		match code:
			429:
				message = "Too many requests. Try again in five minutes."
			403:
				message = "Open the sound page to check download access."
			_:
				message = "Request failed (HTTP %d). Check your connection and retry." % code
	if said is Dictionary and said.has("wall") and auth.get_value("account", "name", "").is_empty():
		message += " Use Sign in at the top right."
	_finish(message)
	return PackedByteArray()


func _json(body: PackedByteArray) -> Variant:
	return JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null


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


func _free_toggled(on: bool) -> void:
	_remember("free_only", on)
	if view == "kit":
		_show_kit(kit_list.find(kit))
	elif not term.is_empty():
		_search(0)


func _search(start: int) -> void:
	if busy:
		return
	if start == 0:
		term = query.text.strip_edges()
	query.text = term
	view = "search"
	_reset()
	if term.is_empty():
		empty.text = "Try “footsteps on gravel” or “soft menu click”."
		_finish("Enter a search term.")
		return
	empty.text = "Searching for “%s”…" % term
	status.text = "Searching Clatterkit…"
	var url := SITE + "/api/search?q=%s&limit=%d&offset=%d%s" % [term.uri_encode(), PAGE_SIZE, maxi(0, start), "&free=1" if free_only.button_pressed else ""]
	var body := await _fetch(url, true)
	empty.text = "Search canceled." if status.text == "Canceled" else "Search unavailable. Try again."
	if body.is_empty():
		return
	var data = _json(body)
	if not data is Dictionary or not data.get("results") is Array:
		_finish("Unexpected search response. Try again.")
		return
	offset = maxi(0, start)
	more = data.has("next_offset")
	_populate(data.results, int(data.total))


func _open_kits() -> void:
	if busy:
		return
	if kit_list.is_empty():
		status.text = "Loading game kits…"
		var data = _json(await _fetch(SITE + "/api/sets", true))
		if not data is Dictionary or not data.get("sets") is Array:
			if not busy:
				_finish("Game kits are unavailable. Try again.")
			return
		kit_list = data.sets
		kits_menu.clear()
		for i in kit_list.size():
			kits_menu.add_item("%s   (%d sounds)" % [kit_list[i].get("title", kit_list[i].get("set")), kit_list[i].get("slots", []).size()], i)
		_finish("Pick a game kit.")
	var spot := kits_button.get_screen_position() + Vector2(0, kits_button.size.y)
	kits_menu.popup(Rect2i(Vector2i(spot), Vector2i.ZERO))


func _show_kit(index: int) -> void:
	if busy or index < 0 or index >= kit_list.size():
		return
	kit = kit_list[index]
	view = "kit"
	term = ""
	query.clear()
	_reset()
	empty.text = "Loading the %s kit…" % kit.get("title", "")
	status.text = "Loading kit…"
	var url := SITE + "/api/sets/%s?per_slot=1&used_for=Godot%s" % [str(kit.set).uri_encode(), "&free=1" if free_only.button_pressed else ""]
	var data = _json(await _fetch(url, true))
	if not data is Dictionary or not data.get("slots") is Array:
		if not busy:
			_finish("This kit is unavailable. Try again.")
		return
	var items := []
	for slot in data.slots:
		for item in slot.get("sounds", []):
			if item is Dictionary:
				item["slot"] = str(slot.get("slot", "")).replace("_", " ").capitalize()
				items.append(item)
	_populate(items, items.size())


func _show_favorites() -> void:
	_reset()
	view = "favorites"
	query.clear()
	_populate(favorites.values(), favorites.size())


func _favorite() -> void:
	if favorites.has(sound.id):
		favorites.erase(sound.id)
	else:
		var keep := sound.duplicate()
		keep.erase("download_url")
		favorites[sound.id] = keep
	_remember("favorites", favorites)
	if view == "favorites":
		_show_favorites()
	else:
		_finish("Added to favorites" if favorites.has(sound.id) else "Removed from favorites")


func _populate(items: Array, total: int) -> void:
	for item in items:
		if not item is Dictionary or item.get("format") not in FORMATS:
			continue
		var slug := str(item.get("id", ""))
		if slug.is_empty() or not ("s" + slug.replace("-", "_")).is_valid_ascii_identifier():
			continue
		var row := results.create_item()
		row.set_metadata(0, item)
		row.add_button(0, _icon("Play"), 0, false, "Play or stop")
		row.set_text(1, (item.slot + "  ·  " if item.has("slot") else "") + item.name)
		row.set_custom_color(1, INK)
		row.set_tooltip_text(1, item.name + "\n" + str(item.get("description", "")))
		row.set_custom_color(3, MUTED)
		row.set_custom_color(2, MUTED)
		row.set_custom_color(4, MINT if not _paid(item) else GOLD)
		row.set_tooltip_text(4, str(item.get("license", {}).get("summary", "")))
		_columns(row, panel.size.x / scale)
		rows.append(row)
	empty.visible = rows.is_empty()
	if rows.is_empty():
		empty.text = {"favorites": "Click ☆ on a sound to save it here.", "kit": "No sounds in this kit yet."}.get(view, "No matches. Try fewer words.")
		_finish({"favorites": "Favorites", "kit": "Empty kit"}.get(view, "No results"))
		return
	match view:
		"favorites":
			count.text = "%d favorites" % total
		"kit":
			count.text = "%s · %d sounds" % [kit.get("title", "Kit"), rows.size()]
		_:
			count.text = "%d–%d of %d" % [offset + 1, offset + rows.size(), total]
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
	return "Pro" if _paid(item) else "CC0"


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
	var notes := [str(sound.get("type", "")).capitalize(), "CC0 · free" if not _paid(sound) else "Pro license"]
	if sound.get("preview_has_voice_tag", false):
		notes.append("preview has a voice tag")
	if sound.get("preview_is_excerpt", false):
		notes.append("30 s preview")
	meta.text = "   ·   ".join(PackedStringArray(notes.filter(func(n): return not n.is_empty())))
	meta.tooltip_text = str(sound.get("license", {}).get("summary", ""))
	_finish("Space to play   ·   ↑ ↓ to browse")


func _open_page() -> void:
	OS.shell_open(SITE + "/sound/" + sound.id)


func _save_or_show() -> void:
	var existing := _existing()
	if not existing.is_empty():
		EditorInterface.get_file_system_dock().navigate_to_path(existing)
	elif _locked():
		OS.shell_open(SITE + "/pricing.php?src=godot")
		_finish("Pro has every sound. " + ("Sign in after you subscribe." if auth.get_value("account", "name", "").is_empty() else "Click your name and Refresh after you subscribe."))
	else:
		_import(false)


func _stop_preview() -> void:
	player.stop()
	_finish("Space to play   ·   ↑ ↓ to browse")


func _process(_delta: float) -> void:
	if is_instance_valid(player) and player.playing:
		_tick()
	if listener:
		_poll_sign_in()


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


# Previews stream from the sound's page player: they never count as downloads.
func _preview_url() -> String:
	var url := str(sound.get("preview_url", ""))
	return url if url.begins_with(SITE + "/") else SITE + "/dl/" + sound.id + "." + sound.format


func _load_audio() -> bool:
	if not audio.is_empty():
		return true
	var url := _preview_url()
	if cache.has(url):
		return _decode(cache[url])
	status.text = "Loading preview…"
	var bytes := await _fetch(url)
	if bytes.is_empty():
		return false
	if not _decode(bytes):
		return false
	if bytes.size() <= CACHE_LIMIT:
		while cache_bytes + bytes.size() > CACHE_LIMIT:
			var oldest: String = cache.keys()[0]
			cache_bytes -= cache[oldest].size()
			cache.erase(oldest)
		cache[url] = bytes
		cache_bytes += bytes.size()
	return true


func _stream(bytes: PackedByteArray) -> AudioStream:
	var magic := bytes.slice(0, 4).get_string_from_ascii()
	if magic == "RIFF":
		return AudioStreamWAV.load_from_buffer(bytes)
	if magic == "OggS":
		return AudioStreamOggVorbis.load_from_buffer(bytes)
	return AudioStreamMP3.load_from_buffer(bytes)


func _decode(bytes: PackedByteArray) -> bool:
	var stream := _stream(bytes)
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


func _format_for(item: Dictionary) -> String:
	var want: String = FORMATS[format_pick.selected]
	return want if want in item.get("formats", [item.get("format")]) else str(item.get("format"))


func _path_for(item: Dictionary, format: String) -> String:
	return FOLDER + "/" + item.id + "." + format


# The imported file for the selected sound in the chosen format, or any format already in the project.
func _existing() -> String:
	if sound.is_empty():
		return ""
	var path := _path_for(sound, _format_for(sound))
	if FileAccess.file_exists(path):
		return path
	for format in FORMATS:
		if FileAccess.file_exists(_path_for(sound, format)):
			return _path_for(sound, format)
	return ""


# Asks the API for a download link (it checks the account and the daily limits), then fetches it and saves it.
# Returns the saved path, or "" after showing why.
func _download(item: Dictionary) -> String:
	var want := _format_for(item)
	if FileAccess.file_exists(_path_for(item, want)):
		return _path_for(item, want)
	var game := "&game_ready=1" if want != "mp3" else ""
	var reply = _json(await _fetch(SITE + "/api/sounds/%s/download?format=%s%s&used_for=Godot" % [item.id, want, game], true))
	if not reply is Dictionary:
		return ""
	var link := str(reply.get("download_url", ""))
	var format := str(reply.get("format", want))
	if not link.begins_with(SITE + "/") or format not in FORMATS:
		_finish("Unexpected download response. Try again.")
		return ""
	var path := _path_for(item, format)
	if FileAccess.file_exists(path):
		return path
	var bytes := await _fetch(link)
	if bytes.is_empty():
		return ""
	var stream := _stream(bytes)
	if not stream or stream.get_length() <= 0:
		_finish("The downloaded file could not be decoded.")
		return ""
	if DirAccess.make_dir_recursive_absolute(FOLDER) != OK:
		_finish("Cannot create " + FOLDER)
		return ""
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		_finish("Cannot write " + path)
		return ""
	file.store_buffer(bytes)
	file.close()
	if FileAccess.get_file_as_bytes(path) != bytes:
		DirAccess.remove_absolute(path)
		_finish("Incomplete write. Check disk space.")
		return ""
	return path


func _import(bind_player: bool) -> void:
	if busy or sound.is_empty():
		return
	target = _selected_player() if bind_player else null
	scene = EditorInterface.get_edited_scene_root()
	player.stop()
	var path := _existing()
	if path.is_empty():
		if _locked():
			_save_or_show()
			return
		status.text = "Downloading…"
		path = await _download(sound)
		if path.is_empty():
			return
	_wait_for_import(path)


func _wait_for_import(path: String) -> void:
	import_path = path
	busy = true
	_refresh()
	status.text = "Waiting for Godot to import…"
	deadline = Time.get_ticks_msec() + 30000
	EditorInterface.get_resource_filesystem().scan()
	timer.start()


func _import_kit() -> void:
	if busy or view != "kit":
		return
	var done := 0
	var skipped := 0
	var pro: bool = auth.get_value("account", "pro", false)
	for row in rows:
		var item: Dictionary = row.get_metadata(0)
		if _paid(item) and not pro:
			skipped += 1
			continue
		status.text = "Importing %d of %d: %s…" % [done + 1, rows.size(), item.name]
		var saved := await _download(item)
		if saved.is_empty():
			if canceled:
				break
			if done > 0:
				EditorInterface.get_resource_filesystem().scan()
			return
		done += 1
	target = null
	EditorInterface.get_resource_filesystem().scan()
	_finish("Imported %d sounds to %s%s" % [done, FOLDER, (". %d need Pro." % skipped) if skipped else ""])


func _check_import() -> void:
	var path := import_path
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


# ---------- Account ----------
# Tokens live in the editor's own settings folder, never in the project, so they are not committed.

func _auth_file() -> String:
	return EditorInterface.get_editor_paths().get_config_dir().path_join("clatterkit_account.cfg")


func _account() -> void:
	if sign_in_until > 0:
		_stop_listening()
		_finish("Sign-in canceled.")
		return
	if auth.get_value("account", "name", "").is_empty():
		_sign_in()
		return
	account_menu.clear()
	account_menu.add_item("Signed in as " + str(auth.get_value("account", "name")), 0)
	account_menu.set_item_disabled(0, true)
	account_menu.add_item("Pro: every sound" if auth.get_value("account", "pro", false) else "Free account: every free sound", 1)
	account_menu.set_item_disabled(1, true)
	account_menu.add_separator()
	if not auth.get_value("account", "pro", false):
		account_menu.add_item("Get Pro…", 2)
	account_menu.add_item("Refresh account", 3)
	account_menu.add_item("Manage account…", 4)
	account_menu.add_item("Sign out", 5)
	var spot := account_button.get_screen_position() + Vector2(0, account_button.size.y)
	account_menu.popup(Rect2i(Vector2i(spot), Vector2i.ZERO))


func _account_action(id: int) -> void:
	match id:
		2:
			OS.shell_open(SITE + "/pricing.php?src=godot")
		3:
			if await _load_account():
				_finish("Account refreshed.")
		4:
			OS.shell_open(SITE + "/account/")
		5:
			_sign_out()


func _auth_post(url: String, form: Dictionary, json := false) -> Variant:
	var body := JSON.stringify(form) if json else _query(form)
	var headers := ["User-Agent: Clatterkit-Godot/" + VERSION, "Content-Type: " + ("application/json" if json else "application/x-www-form-urlencoded")]
	if auth_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		auth_http.cancel_request()
	if auth_http.request(url, headers, HTTPClient.METHOD_POST, body) != OK:
		return null
	var reply: Array = await auth_http.request_completed
	if reply[0] != HTTPRequest.RESULT_SUCCESS:
		return null
	var data = _json(reply[3])
	return data if data is Dictionary else null


func _keep_tokens(data: Variant) -> bool:
	if not data is Dictionary or not str(data.get("access_token", "")).begins_with("ckp_at_"):
		return false
	auth.set_value("account", "access", data.access_token)
	auth.set_value("account", "expires", int(Time.get_unix_time_from_system()) + int(data.get("expires_in", 3600)) - 60)
	if data.has("refresh_token"):
		auth.set_value("account", "refresh", data.refresh_token)
	auth.save(_auth_file())
	return true


# A fresh access token, refreshed when it has run out. "" when signed out.
func _access_token() -> String:
	if not auth.has_section_key("account", "refresh"):
		return ""
	if int(auth.get_value("account", "expires", 0)) > Time.get_unix_time_from_system():
		return auth.get_value("account", "access", "")
	var data = await _auth_post(SITE + "/account/token", {"grant_type": "refresh_token", "refresh_token": auth.get_value("account", "refresh"), "client_id": auth.get_value("client", "id", "")})
	if _keep_tokens(data):
		return auth.get_value("account", "access")
	if data is Dictionary and data.get("error") == "invalid_grant":
		_forget()
	return ""


func _sign_in() -> void:
	if not auth.has_section_key("client", "id"):
		status.text = "Connecting to Clatterkit…"
		var made = await _auth_post(SITE + "/account/register", {"client_name": "Clatterkit for Godot", "redirect_uris": [REDIRECT]}, true)
		if not made is Dictionary or not str(made.get("client_id", "")).begins_with("ckp_client_"):
			_finish("Could not reach Clatterkit to sign in. Try again.")
			return
		auth.set_value("client", "id", made.client_id)
		auth.save(_auth_file())
	listener = TCPServer.new()
	if listener.listen(0, "127.0.0.1") != OK:
		listener = null
		_finish("Could not open a local port for sign-in.")
		return
	redirect_uri = "http://127.0.0.1:%d/callback" % listener.get_local_port()
	var crypto := Crypto.new()
	verifier = _base64url(crypto.generate_random_bytes(32))
	state = crypto.generate_random_bytes(16).hex_encode()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(verifier.to_ascii_buffer())
	var params := {"response_type": "code", "client_id": auth.get_value("client", "id"), "redirect_uri": redirect_uri, "scope": "sounds",
		"code_challenge": _base64url(digest.finish()), "code_challenge_method": "S256", "state": state}
	OS.shell_open(SITE + "/account/authorize?" + _query(params))
	sign_in_until = Time.get_ticks_msec() + 300000
	_finish("Finish signing in in your browser. Click “Sign in…” to cancel.")


func _query(form: Dictionary) -> String:
	var parts := PackedStringArray()
	for key in form:
		parts.append(key + "=" + str(form[key]).uri_encode())
	return "&".join(parts)


func _base64url(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")


func _stop_listening() -> void:
	if callback:
		callback.disconnect_from_host()
	callback = null
	callback_text = ""
	if listener:
		listener.stop()
	listener = null
	sign_in_until = 0


# The browser comes back to http://127.0.0.1:<port>/callback?code=…&state=…
func _poll_sign_in() -> void:
	if Time.get_ticks_msec() > sign_in_until:
		_stop_listening()
		_finish("Sign-in timed out. Try again.")
		return
	if not callback and listener.is_connection_available():
		callback = listener.take_connection()
		callback_text = ""
	if not callback:
		return
	callback.poll()
	if callback.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		callback = null
		return
	var waiting := callback.get_available_bytes()
	if waiting > 0:
		callback_text += callback.get_utf8_string(waiting)
	if not "\r\n" in callback_text:
		if callback_text.length() > 8192:
			callback.disconnect_from_host()
			callback = null
		return
	var line := callback_text.get_slice("\r\n", 0).split(" ")
	var target_path := line[1] if line.size() > 1 else ""
	var got := {}
	if target_path.begins_with("/callback?"):
		for pair in target_path.get_slice("?", 1).split("&"):
			got[pair.get_slice("=", 0)] = pair.get_slice("=", 1).uri_decode()
	if not target_path.begins_with("/callback"):
		_reply(callback, 404, "Not found.")
		callback = null
		return
	var ok: bool = got.get("state", "") == state and got.has("code")
	_reply(callback, 200, "Done. You can close this tab and go back to Godot." if ok else "Sign-in didn’t finish. Go back to Godot and try again.")
	var code: String = got.get("code", "")
	_stop_listening()
	if not ok:
		_finish("Sign-in canceled." if got.get("error") == "access_denied" else "Sign-in didn’t finish. Try again.")
		return
	status.text = "Signing in…"
	var data = await _auth_post(SITE + "/account/token", {"grant_type": "authorization_code", "code": code, "redirect_uri": redirect_uri,
		"client_id": auth.get_value("client", "id"), "code_verifier": verifier})
	if not _keep_tokens(data):
		_finish("Sign-in failed. Try again.")
		return
	if await _load_account():
		_finish("Signed in as %s. %s" % [auth.get_value("account", "name"), "Every sound is yours to use." if auth.get_value("account", "pro", false) else "Every free sound downloads freely."])


func _reply(peer: StreamPeerTCP, code: int, message: String) -> void:
	var page := "<!doctype html><meta charset=utf-8><title>Clatterkit</title><body style=\"font:16px system-ui;background:#181a20;color:#f5f6fa;display:grid;place-items:center;height:90vh\"><p>%s</p>" % message
	var bytes := page.to_utf8_buffer()
	var head := "HTTP/1.1 %d OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n" % [code, bytes.size()]
	peer.put_data(head.to_ascii_buffer() + bytes)


func _load_account() -> bool:
	var token := await _access_token()
	if token.is_empty():
		_finish("Signed out. Sign in again.")
		return false
	var me = _json(await _fetch(SITE + "/api/me", true))
	if not me is Dictionary or not me.get("signed_in", false):
		if not busy:
			return false
		_finish("Could not load your account. Try again.")
		return false
	var was_pro: bool = auth.get_value("account", "pro", false)
	auth.set_value("account", "name", str(me.get("name", "Account")))
	auth.set_value("account", "pro", bool(me.get("pro", false)))
	auth.save(_auth_file())
	if me.get("pro", false) and not was_pro and free_only.button_pressed:
		free_only.button_pressed = false
	return true


func _forget() -> void:
	if auth.has_section("account"):
		auth.erase_section("account")
	auth.save(_auth_file())


func _sign_out() -> void:
	var refresh: String = auth.get_value("account", "refresh", "")
	_forget()
	_finish("Signed out.")
	if not refresh.is_empty():
		_auth_post(SITE + "/account/token?revoke=1", {"token": refresh})
