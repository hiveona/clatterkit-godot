@tool
extends EditorPlugin

signal transfer_finished(reply: Array)

const VERSION := "1.3.0"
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

var browse: Button
var recent_button: Button
var expand: Button
var folder_button: Button
var folder_dialog: EditorFileDialog
var content: VBoxContainer
var floating: Window
var surround: PanelContainer
var description: Label
var vary_pitch: CheckBox
var mini_request: HTTPRequest
var mini_busy := false
var mini_tried := {}
var mini_delay := 0.0
var catalog_requested := false
var catalog_loading := false
var tools_bar: HBoxContainer
var back: Button
var similar: Button
var take: Button
var replace: Button
var use_take: Button
var random_button: Button
var build_random: Button
var cloud: Button
var cloud_saved: Button
var tags: Array[Button] = []
var loop_preview: Button
var trim: Button
var pitch: SpinBox
var destination: Label
var premium: TextureRect
var crown: Texture2D
var minis := {}
var shapes := {}
var recent: Array = []
var history: Array = []
var slots: Array = []
var replacing := -1
var custom_folder := FOLDER
var range_start := 0.0
var range_end := 1.0
var dragging_edge := -1
var cloud_stars := {}
var account_stars_loaded := false
var random_items := {}
var random_paths: Array[String] = []
var random_mode := false
var pending_search := false

var started := false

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
	recent = _setting("recent", [])
	custom_folder = _setting("folder", FOLDER)
	if not custom_folder.begins_with("res://") or ".." in custom_folder:
		custom_folder = FOLDER
	crown = _make_crown()
	panel.custom_minimum_size.y = 371 * scale
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", int(9 * scale))
	panel.add_child(layout)
	content = layout
	var top := _bar(layout)
	var brand := _label(top, "Clatterkit ", 18, INK)
	brand.add_theme_font_override("font", EditorInterface.get_base_control().get_theme_font("bold", "EditorFonts"))
	brand.custom_minimum_size.x = 100 * scale
	browse = _button(top, "Explore", _explore)
	favorites_button = _button(top, "Saved", _show_favorites, "Project favorites")
	recent_button = _button(top, "Recent", _recent, "Last 50 imports in this project")
	kits_button = _button(top, "Game kits", _open_kits, "Choose a kit, swap takes and import selected slots")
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
	kits_menu = PopupMenu.new()
	kits_menu.id_pressed.connect(_show_kit)
	panel.add_child(kits_menu)
	account_button = _button(top, "Sign in", _account, "Sign in to download every free sound, or every sound with Pro")
	account_menu = PopupMenu.new()
	account_menu.id_pressed.connect(_account_action)
	panel.add_child(account_menu)
	expand = _button(top, "↗", _expand_browser, "Open a larger browser")
	floating = Window.new()
	floating.visible = false
	floating.title = "Clatterkit"
	surround = PanelContainer.new()
	floating.add_child(surround)
	surround.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surround.add_theme_stylebox_override("panel", _box(BASE, 0, 16, 14))
	floating.transient = true
	floating.close_requested.connect(_dock_browser)
	EditorInterface.get_base_control().add_child(floating)
	folder_dialog = EditorFileDialog.new()
	folder_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
	folder_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	folder_dialog.dir_selected.connect(_choose_folder)
	panel.add_child(folder_dialog)
	var body := _bar(layout, 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	_build_tools(left)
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
	count.custom_minimum_size.x = 100 * scale
	previous = _button(footer, "‹", func(): _search(offset - PAGE_SIZE), "Previous page")
	next = _button(footer, "›", func(): _search(offset + PAGE_SIZE), "Next page")
	http = HTTPRequest.new()
	http.timeout = 30
	http.max_redirects = 0
	http.body_size_limit = 32 * 1024 * 1024
	http.request_completed.connect(func(result, code, _headers, bytes): transfer_finished.emit([result, code, bytes]))
	panel.add_child(http)
	mini_request = HTTPRequest.new()
	mini_request.timeout = 10
	mini_request.body_size_limit = 3 * 1024 * 1024
	mini_request.max_redirects = 0
	panel.add_child(mini_request)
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
	content.resized.connect(_resize)
	panel.visibility_changed.connect(_visibility)
	EditorInterface.get_selection().selection_changed.connect(_refresh)
	add_control_to_bottom_panel(panel, "Clatterkit")
	_reset()
	_finish("Explore the library or choose a game kit.")
	_resize()


func _build_results(left: Control) -> void:
	results = Tree.new()
	results.hide_root = true
	results.columns = 6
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
	for i in [0, 2, 3, 4, 5]:
		results.set_column_expand(i, false)
	results.set_column_custom_minimum_width(0, roundi(38 * scale))
	results.set_column_custom_minimum_width(3, roundi(66 * scale))
	results.item_selected.connect(_select)
	results.item_activated.connect(_listen)
	results.gui_input.connect(_result_input)
	results.item_edited.connect(_toggle_slot)
	results.set_drag_forwarding(_drag_sound, Callable(), Callable())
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
	premium = TextureRect.new()
	premium.texture = crown
	premium.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	premium.tooltip_text = "Pro sound"
	title.add_child(premium)
	info = _label(title, "", 16, INK)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_override("font", EditorInterface.get_base_control().get_theme_font("bold", "EditorFonts"))
	cloud = _button(title, "♡", _sync_stars.bind(true), "Save to account favorites")
	star = _button(title, "☆", _favorite, "Add to project favorites")
	star.add_theme_font_size_override("font_size", roundi(18 * scale))
	page = _button(title, "↗", _open_page, "Open sound page and license")
	meta = _label(right, "")
	description = _label(right, "")
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.max_lines_visible = 3
	description.custom_minimum_size.y = 54 * scale
	wave = Control.new()
	wave.custom_minimum_size.y = 42 * scale
	wave.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wave.draw.connect(_draw_wave)
	wave.gui_input.connect(_seek)
	wave.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	wave.tooltip_text = "Click to seek. Enable Trim to drag the start and end of a WAV."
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
	volume.custom_minimum_size.x = 64 * scale
	volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume.max_value = 1.0
	volume.step = 0.01
	volume.value = _setting("volume", 0.55)
	volume.tooltip_text = "Preview volume"
	volume.value_changed.connect(func(value): player.volume_linear = value)
	transport.add_child(volume)
	loop_preview = _button(transport, "Loop", _loop_changed, "Repeat the preview")
	loop_preview.toggle_mode = true
	var modifiers := _bar(right, 5)
	trim = _button(modifiers, "Trim", _trim_changed, "Drag waveform edges. Saves a separate WAV. Toggle off to reset.")
	trim.toggle_mode = true
	_label(modifiers, "Pitch").custom_minimum_size.x = 44 * scale
	pitch = SpinBox.new()
	pitch.min_value = 0.5
	pitch.max_value = 2.0
	pitch.step = 0.05
	pitch.value = 1.0
	pitch.custom_minimum_size.x = 78 * scale
	pitch.tooltip_text = "Preview speed and pitch only. 1.00 is the original."
	pitch.value_changed.connect(func(value): player.pitch_scale = value)
	modifiers.add_child(pitch)
	similar = _button(modifiers, "Find similar", _related)
	similar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tag_bar := _bar(right, 4)
	for i in 3:
		var chip := _button(tag_bar, "", _tag_search.bind(i))
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.clip_text = true
		tags.append(chip)
	var target_bar := _bar(right)
	folder_button = _button(target_bar, "", _pick_folder, custom_folder)
	folder_button.icon = _icon("Folder")
	destination = _label(target_bar, "")
	destination.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var actions := _bar(right)
	format_pick = OptionButton.new()
	for i in FORMATS.size():
		format_pick.add_item(FORMAT_NAMES[i], i)
	format_pick.tooltip_text = "File type to import. Game-ready takes have silence trimmed and even loudness."
	format_pick.select(maxi(0, FORMATS.find(_setting("format", "ogg"))))
	format_pick.fit_to_longest_item = false
	format_pick.item_selected.connect(_change_format)
	format_pick.add_theme_font_size_override("font_size", roundi(13 * scale))
	actions.add_child(format_pick)
	save = _button(actions, "Import", _save_or_show, FOLDER)
	assign = _button(actions, "Assign", _import.bind(true), "Assign to the selected player", true)
	assign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	assign.add_theme_stylebox_override("normal", _box(ACCENT))
	assign.add_theme_stylebox_override("hover", _box(Color("#ff8097")))


func _resize() -> void:
	var width := content.size.x / scale
	card.custom_minimum_size.x = (415 if width >= 1120 else (322 if width < 820 else 358)) * scale
	description.visible = content.size.y > 440 * scale
	description.text = str(sound.get("description", ""))
	description.tooltip_text = description.text
	for i in chips.size():
		chips[i].visible = view != "kit" and replacing < 0 and not random_mode and width > 655 + i * 87 + (70 if back.visible else 0) + (160 if cloud_saved.visible else 0)
	results.set_column_custom_minimum_width(2, roundi(92 * scale) if width > 1040 else 0)
	results.set_column_custom_minimum_width(3, roundi(57 * scale) if width > 800 else 0)
	results.set_column_custom_minimum_width(4, roundi((78 if width > 800 else 30) * scale))
	results.set_column_custom_minimum_width(5, roundi(102 * scale) if width > 880 else 0)
	info.add_theme_font_size_override("font_size", roundi((14 if width < 805 else 16) * scale))
	kits_button.text = "Game kits" if width > 810 else "Kits"
	for row in rows:
		_columns(row, width)


func _visibility() -> void:
	if not panel.is_visible_in_tree() and not floating.visible:
		player.stop()
		if not busy:
			_refresh()
	elif panel.is_visible_in_tree() and floating.visible:
		_dock_browser.call_deferred()
	elif panel.is_visible_in_tree() and not started:
		started = true
		_first_open.call_deferred()


func _first_open() -> void:
	if not is_inside_tree() or busy or not sound.is_empty():
		return
	await _explore()
	if not busy and not pending_search and auth.get_value("account", "favorites", false):
		await _sync_stars(false, true)


func _exit_tree() -> void:
	_remember("volume", volume.value)
	EditorInterface.get_selection().selection_changed.disconnect(_refresh)
	_stop_listening()
	http.cancel_request()
	auth_http.cancel_request()
	player.stop()
	timer.stop()
	panel.visibility_changed.disconnect(_visibility)
	if floating.visible:
		_dock_browser()
	floating.free()
	remove_control_from_bottom_panel(panel)
	panel.free()
	rows.clear()
	chips.clear()
	tags.clear()
	history.clear()
	random_items.clear()
	random_paths.clear()
	cloud_stars.clear()
	account_stars_loaded = false
	started = false
	mini_busy = false
	catalog_requested = false
	catalog_loading = false
	mini_tried.clear()
	minis.clear()
	shapes.clear()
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
	return item.get("access", "free") != "free" or item.get("free_during_beta", false)


func _locked() -> bool:
	return _needs_pro(sound)


func _refresh() -> void:
	search_button.disabled = busy and not downloading
	search_button.text = "Cancel" if downloading else "Search"
	search_button.tooltip_text = "Cancel download" if downloading else "Search Clatterkit (Enter)"
	favorites_button.disabled = busy
	_update_tools()
	kits_button.disabled = busy
	free_only.disabled = busy
	for chip in chips:
		chip.disabled = busy
	kit_import.visible = view == "kit" and not rows.is_empty()
	kit_import.disabled = busy or (view == "kit" and not slots.any(func(slot): return slot.include))
	free_only.visible = view not in ["favorites", "recent", "cloud"]
	previous.visible = view in ["search", "music", "explore"] and (more or offset > 0)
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
	var node := _selected_player()
	assign.disabled = save.disabled or node == null or (_locked() and existing.is_empty())
	assign.text = "Assign"
	destination.text = ("Target   ·   " + str(node.name)) if node else "Select an audio player to assign"
	destination.tooltip_text = str(node.get_path()) if node else "Select one AudioStreamPlayer, AudioStreamPlayer2D or AudioStreamPlayer3D"
	save.tooltip_text = existing if not existing.is_empty() else ("Pro membership required" if _locked() else custom_folder)
	if not sound.is_empty():
		for i in FORMATS.size():
			format_pick.set_item_disabled(i, FORMATS[i] not in sound.get("formats", [sound.format]))
		var fmt := FORMATS.find(_format_for(sound))
		format_pick.select(fmt)
		format_pick.set_item_text(1, "WAV · original" if trim.button_pressed or not sound.get("game_ready_available", false) else FORMAT_NAMES[1])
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
	if restore_focus and content.is_visible_in_tree() and not rows.is_empty():
		results.grab_focus()
	restore_focus = false
	if pending_search:
		pending_search = false
		_search.call_deferred(0)


func _search_or_cancel() -> void:
	if downloading:
		pending_search = false
		canceled = true
		http.cancel_request()
		transfer_finished.emit([])
	else:
		_search(0)


# One request on the main HTTPRequest. Returns the body, or an empty array after showing why.
# api: attach the account token to the catalog or account favorites request.
func _fetch(url: String, api := false, change := {}, retried := false) -> PackedByteArray:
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
	if not change.is_empty():
		headers.append("Content-Type: application/json")
	var method := HTTPClient.METHOD_GET if change.is_empty() else HTTPClient.METHOD_POST
	if http.request(url, headers, method, "" if change.is_empty() else JSON.stringify(change)) != OK:
		_finish("Could not start request. Try again.")
		return PackedByteArray()
	var reply: Array = await transfer_finished
	downloading = false
	if reply.is_empty():
		_finish("Canceled")
		return PackedByteArray()
	var code: int = reply[1]
	if api and not retried and code == 401 and auth.has_section_key("account", "refresh"):
		auth.set_value("account", "expires", 0)
		if not (await _access_token()).is_empty():
			return await _fetch(url, true, change, true)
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
	_clear_trim()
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
	if topic == "Music":
		query.clear()
		_search(0, "music")
		return
	query.text = topic
	_search(0)


func _free_toggled(on: bool) -> void:
	_remember("free_only", on)
	if view == "kit":
		_show_kit(kit_list.find(kit))
	elif view == "explore":
		_explore()
	elif view == "music":
		_search(0, "music")
	else:
		_search(0)


func _search(start: int, mode := "search") -> void:
	if busy:
		pending_search = true
		return
	if start == 0:
		term = query.text.strip_edges()
		if view == "kit" and current >= 0:
			replacing = current
		if mode == "search" and term.is_empty():
			mode = "explore"
	else:
		mode = view
	query.text = term
	view = mode
	_reset()
	empty.text = "Loading sounds…"
	status.text = "Searching Clatterkit…"
	var url := SITE + "/api/search?q=%s&limit=%d&offset=%d%s" % [term.uri_encode(), PAGE_SIZE, maxi(0, start), "&free=1" if free_only.button_pressed else ""]
	if mode == "music":
		url += "&kind=music"
	elif mode == "explore":
		url += "&daily=1"
	var body := await _fetch(url, true)
	empty.text = "Search canceled." if status.text == "Canceled" else "Search unavailable. Try again."
	if body.is_empty():
		return
	if pending_search:
		_finish("Updating results…")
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
	var url := SITE + "/api/sets/%s?per_slot=3&used_for=Godot%s" % [str(kit.set).uri_encode(), "&free=1" if free_only.button_pressed else ""]
	var data = _json(await _fetch(url, true))
	if not data is Dictionary or not data.get("slots") is Array:
		if not busy:
			_finish("This kit is unavailable. Try again.")
		return
	slots.clear()
	history.clear()
	replacing = -1
	_end_random()
	for slot in data.slots:
		var choices: Array = slot.get("sounds", []).filter(_valid)
		if not choices.is_empty():
			slots.append({"label": str(slot.slot).replace("_", " ").capitalize(), "choices": choices, "index": 0, "include": true})
	_render_kit(0)


func _show_favorites() -> void:
	_leave_kit()
	_reset()
	view = "favorites"
	query.clear()
	_populate(favorites.values(), favorites.size())


func _favorite() -> void:
	if favorites.has(sound.id):
		favorites.erase(sound.id)
	else:
		var keep := _clean(sound)
		favorites[sound.id] = keep
	_remember("favorites", favorites)
	if view == "favorites":
		_show_favorites()
	else:
		_finish("Added to favorites" if favorites.has(sound.id) else "Removed from favorites")


func _populate(items: Array, total: int) -> void:
	for item in items:
		if not _valid(item):
			continue
		var row := results.create_item()
		row.set_metadata(0, item)
		if view == "kit" or random_mode:
			row.set_cell_mode(1, TreeItem.CELL_MODE_CHECK)
			row.set_checked(1, slots[rows.size()].include if view == "kit" else random_items.has(item.id))
			row.set_editable(1, true)
		row.add_button(0, _icon("Play"), 0, false, "Play or stop")
		var prefix := "Daily pick   ·   " if view == "explore" and item.get("daily_pick", false) else ""
		row.set_text(1, (item.slot + "  ·  " if item.has("slot") else prefix) + item.name)
		if _paid(item):
			row.set_icon(4, crown)
		if not item.get("pk", "").is_empty():
			shapes[item.id] = item.pk
		row.set_custom_color(1, INK)
		row.set_tooltip_text(1, item.name + "\n" + str(item.get("description", "")))
		row.set_custom_color(3, MUTED)
		row.set_custom_color(2, MUTED)
		row.set_custom_color(4, MINT if not _paid(item) else GOLD)
		row.set_tooltip_text(4, str(item.get("license", {}).get("summary", "")))
		_columns(row, content.size.x / scale)
		rows.append(row)
	mini_delay = 0.5
	if not catalog_requested and rows.any(func(row): return not shapes.has(row.get_metadata(0).id)):
		_load_shapes()
	empty.visible = rows.is_empty()
	if rows.is_empty():
		empty.text = {"favorites": "Click ☆ on a sound to save it here.", "recent": "Your last 50 imports appear here.", "cloud": "Save a heart to see it here.", "kit": "No sounds in this kit yet."}.get(view, "No matches. Try fewer words.")
		_finish({"favorites": "Favorites", "kit": "Empty kit"}.get(view, "No results"))
		return
	match view:
		"favorites":
			count.text = "%d saved" % total
		"kit":
			count.text = "%d slots" % rows.size()
		_:
			count.text = "%d–%d of %d" % [offset + 1, offset + rows.size(), total]
	busy = false
	rows[0].select(1)
	results.scroll_to_item(rows[0])
	if content.is_visible_in_tree():
		results.grab_focus()


func _columns(row: TreeItem, width: float) -> void:
	var item: Dictionary = row.get_metadata(0)
	row.set_text(3, "%.1f s" % _duration(item) if width > 800 else "")
	row.set_text(2, str(item.get("type", "")).capitalize() if width > 1040 else "")
	row.set_text(4, _license(item) if width > 800 else "")
	row.set_icon(5, _mini(item.id) if width > 880 else null)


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
	_clear_trim()
	current = index
	sound = rows[index].get_metadata(0)
	info.text = sound.name
	peaks = _values(sound.id)
	info.tooltip_text = sound.name
	var notes := [str(sound.get("type", "")).capitalize(), "CC0 · free" if not _paid(sound) else "Pro license"]
	if sound.get("free_during_beta", false):
		notes.append("free in beta")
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
	if loop_preview.button_pressed and player.stream and player.playing == false and content.is_visible_in_tree() and not busy:
		player.play(range_start * player.stream.get_length())
		return
	player.stop()
	_finish("Space to play   ·   ↑ ↓ to browse")


func _process(delta: float) -> void:
	if started and not busy and not mini_busy and not catalog_loading and content.is_visible_in_tree():
		mini_delay -= delta
		if mini_delay <= 0:
			mini_delay = 0.45
			_fill_visible_wave()
	if is_instance_valid(player) and player.playing:
		if range_end < 1 and player.get_playback_position() >= range_end * player.stream.get_length():
			player.stop()
			_stop_preview()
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
	if trim.button_pressed:
		for x in [range_start * width, range_end * width]:
			wave.draw_line(Vector2(x, 0), Vector2(x, wave.size.y), ACCENT, 5 * scale)
		wave.draw_rect(Rect2(0, 0, range_start * width, wave.size.y), Color(0,0,0,0.55))
		wave.draw_rect(Rect2(range_end * width, 0, (1-range_end)*width, wave.size.y), Color(0,0,0,0.55))
	if player.playing:
		wave.draw_line(Vector2(width * progress, 0), Vector2(width * progress, wave.size.y), ACCENT, 2 * scale)


func _seek(event: InputEvent) -> void:
	if busy or sound.is_empty() or not event is InputEventMouse:
		return
	var fraction := clampf(event.position.x / wave.size.x, 0.0, 0.999)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging_edge = -1
		if not event.pressed:
			return
		if trim.button_pressed and minf(absf(fraction-range_start), absf(fraction-range_end)) * wave.size.x < 16 * scale:
			dragging_edge = 0 if absf(fraction-range_start) < absf(fraction-range_end) else 1
		elif await _load_audio():
			player.play((fraction if fraction >= range_start and fraction < range_end else range_start) * player.stream.get_length())
			_finish("Click the waveform to seek")
	elif event is InputEventMouseMotion and dragging_edge >= 0 and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if dragging_edge == 0:
			range_start = minf(fraction, range_end - 0.02)
		else:
			range_end = maxf(fraction, range_start + 0.02)
		_refresh()
		status.text = "Trim %.2f – %.2f s" % [range_start * _duration(sound), range_end * _duration(sound)]


# Sample short clips in small batches. Long tracks use a simple seek bar.
func _measure(stream: AudioStream) -> void:
	if stream.get_length() > 30:
		return
	var values := await _sample(stream, true)
	if not values.is_empty() and player.stream == stream:
		peaks = values
		if not shapes.has(sound.id):
			shapes[sound.id] = values
			_resize()
		wave.queue_redraw()


func _sample(stream: AudioStream, selected: bool) -> PackedFloat32Array:
	var playback := stream.instantiate_playback()
	playback.start()
	var frames := maxi(1, int(stream.get_length() * AudioServer.get_mix_rate() / 80))
	var values := PackedFloat32Array()
	var peak := 0.001
	for i in 80:
		if i % 20 == 0:
			await get_tree().process_frame
			if not is_instance_valid(player) or (selected and player.stream != stream):
				playback.stop()
				return PackedFloat32Array()
		var samples := playback.mix_audio(1.0, frames)
		var level := 0.0
		for j in range(0, samples.size(), maxi(1, int(frames * 0.01))):
			level = maxf(level, maxf(absf(samples[j].x), absf(samples[j].y)))
		peak = maxf(peak, level)
		values.append(level)
	playback.stop()
	for i in values.size():
		values[i] = sqrt(values[i] / peak)
	return values


# Previews stream from the sound's page player: they never count as downloads.
func _preview_url() -> String:
	var url := str(sound.get("preview_url", ""))
	return url if url.begins_with(SITE + "/") else ""


func _load_audio() -> bool:
	if not audio.is_empty():
		return true
	var url := _preview_url()
	if url.is_empty():
		_finish("Search for this sound again to refresh its preview.")
		return false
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
		if not content.is_visible_in_tree():
			_finish("Preview ready")
			return
		player.play(range_start * player.stream.get_length())
		_finish("Click the waveform to seek")


func _format_for(item: Dictionary) -> String:
	var want: String = "wav" if trim.button_pressed and sound.get("id") == item.id else _setting("format", "ogg")
	return want if want in item.get("formats", [item.get("format")]) else str(item.get("format"))


func _trimmed(item: Dictionary) -> bool:
	return trim.button_pressed and sound.get("id") == item.id and (range_start > 0 or range_end < 1)


func _path_for(item: Dictionary, format: String) -> String:
	var name: String = item.id
	if _trimmed(item):
		name += "-cut-%05d-%05d" % [roundi(range_start * 10000), roundi(range_end * 10000)]
	return custom_folder.path_join(name + "." + format)


func _existing() -> String:
	if sound.is_empty():
		return ""
	var path := _path_for(sound, _format_for(sound))
	return path if FileAccess.file_exists(path) else ""


# Preserve the original and cut sample frames only from the actual download, never the preview.
func _cut(bytes: PackedByteArray) -> PackedByteArray:
	var wav := AudioStreamWAV.load_from_buffer(bytes)
	if not wav or wav.format != AudioStreamWAV.FORMAT_16_BITS:
		_finish("Trim requires a PCM 16-bit WAV. The original is unchanged.")
		return PackedByteArray()
	var stride := 4 if wav.stereo else 2
	var data := wav.data
	var frames := data.size() / stride
	var start := roundi(frames * range_start) * stride
	var end := roundi(frames * range_end) * stride
	var out := "RIFF    WAVEfmt ".to_ascii_buffer()
	out.resize(44)
	out.encode_u32(4, 36 + end - start)
	out.encode_u32(16, 16)
	out.encode_u16(20, 1)
	out.encode_u16(22, stride / 2)
	out.encode_u32(24, wav.mix_rate)
	out.encode_u32(28, wav.mix_rate * stride)
	out.encode_u16(32, stride)
	out.encode_u16(34, 16)
	out.encode_u32(36, 0x61746164)
	out.encode_u32(40, end - start)
	out.append_array(data.slice(start, end))
	return out


func _download(item: Dictionary) -> String:
	var want := _format_for(item)
	var path := _path_for(item, want)
	if FileAccess.file_exists(path):
		return path
	var game := "&game_ready=1" if want != "mp3" and not _trimmed(item) else ""
	var reply = _json(await _fetch(SITE + "/api/sounds/%s/download?format=%s%s&used_for=Godot" % [item.id, want, game], true))
	if not reply is Dictionary:
		if busy:
			_finish("Could not read the download link.")
		return ""
	var link := str(reply.get("download_url", ""))
	if not link.begins_with(SITE + "/") or reply.get("format") != want:
		_finish("The server did not return the requested format. Choose another format.")
		return ""
	var bytes := await _fetch(link)
	if bytes.is_empty():
		return ""
	if _trimmed(item):
		bytes = _cut(bytes)
		if bytes.is_empty():
			return ""
	var stream := _stream(bytes)
	if not stream or stream.get_length() <= 0 or (want == "wav" and not stream is AudioStreamWAV) or (want == "ogg" and not stream is AudioStreamOggVorbis) or (want == "mp3" and not stream is AudioStreamMP3):
		_finish("Audio did not match the requested format.")
		return ""
	if DirAccess.make_dir_recursive_absolute(custom_folder) != OK:
		_finish("Cannot create " + custom_folder)
		return ""
	if FileAccess.file_exists(path):
		_finish("File appeared during download. Check " + path)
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
	random_paths.clear()
	target = _selected_player() if bind_player else null
	scene = EditorInterface.get_edited_scene_root()
	player.stop()
	if _locked() and _existing().is_empty():
		_save_or_show()
		return
	status.text = "Importing " + _format_for(sound).to_upper() + "…"
	var path := await _download(sound)
	if not path.is_empty():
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
	var items := []
	for i in rows.size():
		if slots[i].include:
			items.append(rows[i].get_metadata(0))
	if not items.is_empty():
		await _batch(items, false)


func _create_random() -> void:
	if not busy and random_items.size() >= 2 and _selected_player():
		await _batch(random_items.values(), true)


func _batch(items: Array, random: bool) -> void:
	target = _selected_player() if random else null
	scene = EditorInterface.get_edited_scene_root()
	random_paths.clear()
	_clear_trim()
	player.stop()
	var saved := 0
	var reused := 0
	var skipped := 0
	var problem := ""
	canceled = false
	for item in items:
		var existing := FileAccess.file_exists(_path_for(item, _format_for(item)))
		if _needs_pro(item) and not existing:
			skipped += 1
			continue
		status.text = "Importing %d of %d · %s" % [saved + reused + skipped + 1, items.size(), item.name]
		var path := await _download(item)
		if path.is_empty():
			problem = "Canceled" if canceled else status.text
			break
		if existing:
			reused += 1
		else:
			saved += 1
		_remember_import(item)
		if random:
			random_paths.append(path)
	var summary := "%d new, %d existing, %d locked" % [saved, reused, skipped]
	if problem.is_empty() and random and random_paths.size() >= 2 and skipped == 0:
		_wait_for_import(random_paths[0])
		return
	random_paths.clear()
	EditorInterface.get_resource_filesystem().scan()
	if not problem.is_empty():
		var remaining := items.size() - saved - reused - skipped
		_finish("%s · %d left. Retry to resume. %s" % [problem, remaining, summary])
		if not random:
			kit_import.text = "Retry kit"
	elif random:
		_finish("Remove locked sounds first. " + summary)
	else:
		kit_import.text = "Import kit"
		_finish(summary + " · " + custom_folder)


func _check_import() -> void:
	var paths: Array = [import_path] if random_paths.is_empty() else random_paths
	if Time.get_ticks_msec() >= deadline:
		timer.stop()
		_finish("Check Godot’s import log before assigning " + import_path)
		return
	if EditorInterface.get_resource_filesystem().is_scanning():
		return
	for path in paths:
		if not FileAccess.file_exists(path + ".import"):
			return
	timer.stop()
	var stream: AudioStream
	var variations := AudioStreamRandomizer.new()
	variations.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	variations.random_pitch = 1.05 if vary_pitch.button_pressed else 1.0
	for path in paths:
		stream = ResourceLoader.load(path) as AudioStream
		if not stream:
			_finish("Godot could not import " + path)
			return
		if paths.size() > 1:
			variations.add_stream(-1, stream)
	var title: String = sound.get("name", "Sound")
	if paths.size() > 1:
		stream = variations
		title = "%d variations" % paths.size()
	else:
		_remember_import(sound)
	if not is_instance_valid(target) or target != _selected_player() or scene != EditorInterface.get_edited_scene_root():
		_finish("Imported " + import_path + (" · Assignment skipped" if target != null else ""))
		return
	var undo := get_undo_redo()
	undo.create_action("Assign Clatterkit sound", UndoRedo.MERGE_DISABLE, target)
	undo.add_do_property(target, "stream", stream)
	undo.add_undo_property(target, "stream", target.get("stream"))
	undo.commit_action()
	_finish("Assigned %s to %s" % [title, target.name])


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
	if data.has("scope"):
		auth.set_value("account", "favorites", "favorites" in str(data.scope).split(" "))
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
	var params := {"response_type": "code", "client_id": auth.get_value("client", "id"), "redirect_uri": redirect_uri, "scope": "sounds favorites",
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
	if auth.get_value("account", "favorites", false):
		await _sync_stars(false, true)
	if me.get("pro", false) and not was_pro and free_only.button_pressed:
		free_only.set_pressed_no_signal(false)
		_free_toggled.call_deferred(false)
	return true


func _forget() -> void:
	account_stars_loaded = false
	cloud_stars.clear()
	if view == "cloud":
		_show_favorites()
	if auth.has_section("account"):
		auth.erase_section("account")
	auth.save(_auth_file())


func _sign_out() -> void:
	var refresh: String = auth.get_value("account", "refresh", "")
	_forget()
	_finish("Signed out.")
	if not refresh.is_empty():
		_auth_post(SITE + "/account/token?revoke=1", {"token": refresh})


# Library navigation and project tools.
func _make_crown() -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 18 18"><path fill="#ffcb64" d="M1 4.5 5.6 8 9 2l3.4 6L17 4.5 15 13H3zm2 10h12v1.7H3z"/></svg>'
	var image := Image.new()
	image.load_svg_from_string(svg, scale)
	return ImageTexture.create_from_image(image)


func _valid(item: Variant) -> bool:
	if not item is Dictionary or item.get("format") not in FORMATS or not item.get("name") is String:
		return false
	var id := str(item.get("id", ""))
	return not id.is_empty() and ("s" + id.replace("-", "_")).is_valid_ascii_identifier()


func _needs_pro(item: Dictionary) -> bool:
	return item.get("access", "free") != "free" and not auth.get_value("account", "pro", false)


func _clean(item: Dictionary) -> Dictionary:
	var keep := item.duplicate()
	for field in ["download_url", "download_expires_in", "slot"]:
		keep.erase(field)
	return keep


func _build_tools(left: Control) -> void:
	tools_bar = _bar(left, 5)
	back = _button(tools_bar, "← Back", _back)
	cloud_saved = _button(tools_bar, "Account favorites", _sync_stars.bind(false))
	for topic in ["Music", "Footsteps", "UI", "Impacts", "Ambience", "Nature"]:
		chips.append(_button(tools_bar, topic, _topic.bind(topic)))
	take = _button(tools_bar, "Next take", _next_take)
	replace = _button(tools_bar, "Replace…", _replace_slot)
	use_take = _button(tools_bar, "Use take", _use_take)
	vary_pitch = CheckBox.new()
	vary_pitch.text = "±5% pitch"
	vary_pitch.tooltip_text = "Vary pitch slightly on each play"
	tools_bar.add_child(vary_pitch)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools_bar.add_child(spacer)
	random_button = _button(tools_bar, "Randomizer", _toggle_random, "Select variations for an AudioStreamRandomizer")
	build_random = _button(tools_bar, "Assign variations", _create_random, "Select a player and check at least two sounds")


func _highlight(button: Button, active: bool) -> void:
	button.add_theme_color_override("font_color", ACCENT if active else INK)


func _update_tools() -> void:
	for button in [browse, recent_button, take, replace, back, random_button, cloud_saved, folder_button]:
		button.disabled = busy
	account_button.disabled = busy
	premium.visible = _paid(sound)
	_highlight(browse, view in ["explore", "search", "music", "related"] and replacing < 0)
	_highlight(kits_button, view == "kit" or replacing >= 0)
	_highlight(favorites_button, view in ["favorites", "cloud"])
	_highlight(recent_button, view == "recent")
	_highlight(chips[0], view == "music")
	_highlight(loop_preview, loop_preview.button_pressed)
	_highlight(trim, trim.button_pressed)
	back.visible = replacing >= 0 or not history.is_empty()
	take.visible = view == "kit" and current >= 0
	replace.visible = take.visible
	if take.visible:
		var slot: Dictionary = slots[current]
		take.text = "Next take   %d/%d" % [slot.index+1, slot.choices.size()]
		take.disabled = busy or slot.choices.size() < 2
		replace.text = "Replace " + slot.label + "…"
	use_take.visible = replacing >= 0 and view != "kit"
	use_take.disabled = busy or sound.is_empty()
	if use_take.visible:
		use_take.text = "Use for " + slots[replacing].label
	random_button.visible = view != "kit" and replacing < 0
	random_button.text = "Done" if random_mode else "Randomizer"
	build_random.visible = random_mode
	vary_pitch.visible = random_mode
	vary_pitch.disabled = busy
	build_random.text = "Assign %d variations" % random_items.size()
	build_random.disabled = busy or random_items.size() < 2 or not _selected_player()
	cloud_saved.visible = view == "favorites" and auth.get_value("account", "favorites", false)
	cloud.visible = auth.get_value("account", "favorites", false)
	cloud.disabled = busy or sound.is_empty() or not account_stars_loaded
	cloud.text = "♥" if cloud_stars.has(sound.get("id")) else "♡"
	cloud.tooltip_text = "Remove from account" if cloud.text == "♥" else "Save to account"
	if not account_stars_loaded:
		cloud.tooltip_text = "Open Saved → Account favorites to load your list"
	similar.disabled = busy or sound.is_empty()
	trim.disabled = busy or _locked() or sound.is_empty() or sound.get("preview_is_excerpt", false) or "wav" not in sound.get("formats", [sound.get("format")])
	var words: Array = sound.get("tags", [])
	for i in tags.size():
		tags[i].visible = words.size() > i
		if tags[i].visible:
			tags[i].text = str(words[i])
			tags[i].tooltip_text = "Search for " + tags[i].text
			tags[i].disabled = busy
	_resize()


func _leave_kit() -> void:
	replacing = -1
	history.clear()
	if view == "kit":
		view = "search"


func _explore() -> void:
	_leave_kit()
	query.clear()
	await _search(0, "explore")


func _recent() -> void:
	_leave_kit()
	_reset()
	view = "recent"
	query.clear()
	_populate(recent, recent.size())


func _remember_import(item: Dictionary) -> void:
	recent = recent.filter(func(entry): return entry.id != item.id)
	recent.push_front(_clean(item))
	if recent.size() > 50:
		recent.pop_back()
	_remember("recent", recent)


func _sync_stars(toggle: bool, preload_only := false) -> void:
	var change := {}
	if toggle:
		change = {"id": sound.id, "saved": not cloud_stars.has(sound.id)}
	status.text = "Syncing account favorites…"
	var data = _json(await _fetch(SITE + "/account/favs.php?app=1", true, change))
	if not data is Dictionary or not data.get("results") is Array:
		_finish("Account favorites unavailable. Reconnect or use project stars.")
		return
	cloud_stars.clear()
	for item in data.results:
		if _valid(item):
			cloud_stars[item.id] = _clean(item)
	account_stars_loaded = true
	if preload_only:
		_finish("Account favorites loaded.")
		return
	if toggle and view != "cloud":
		_finish("Account favorites updated.")
		return
	_leave_kit()
	view = "cloud"
	_reset()
	query.clear()
	_populate(cloud_stars.values(), cloud_stars.size())


func _snapshot() -> Dictionary:
	return {"mode": view, "query": query.text, "term": term, "offset": offset, "more": more,
		"count": count.text, "index": current, "items": rows.map(func(row): return row.get_metadata(0))}


func _restore(state_data: Dictionary) -> void:
	_reset()
	view = state_data.mode
	query.text = state_data.query
	term = state_data.term
	offset = state_data.offset
	more = state_data.more
	_populate(state_data.items, state_data.items.size())
	count.text = state_data.count
	_focus_row(state_data.index)


func _focus_row(index: int) -> void:
	if index >= 0 and index < rows.size():
		rows[index].select(1)
		results.scroll_to_item(rows[index])


func _back() -> void:
	if not history.is_empty():
		_restore(history.pop_back())
	elif replacing >= 0:
		_render_kit(replacing)


func _push_history() -> void:
	if view == "kit":
		replacing = current
	else:
		history.append(_snapshot())
		if history.size() > 10:
			history.pop_front()


func _tag_search(index: int) -> void:
	_push_history()
	_topic(tags[index].text)


func _related() -> void:
	_push_history()
	var id: String = sound.id
	var title: String = sound.name
	view = "related"
	_reset()
	query.clear()
	empty.text = "Finding similar sounds…"
	var data = _json(await _fetch(SITE + "/api/sounds/" + id + "/similar?limit=20", true))
	if not data is Dictionary or not data.get("results") is Array:
		empty.text = "Related sounds unavailable. Use Back."
		if busy:
			_finish("Related sounds unavailable.")
		return
	var matches: Array = data.results.filter(func(item): return not free_only.button_pressed or not _paid(item))
	_populate(matches, matches.size())
	status.text = "Similar to " + title


func _render_kit(index: int) -> void:
	history.clear()
	replacing = -1
	view = "kit"
	_reset()
	query.clear()
	kit_import.text = "Import kit"
	var items := []
	for slot in slots:
		var item := _clean(slot.choices[slot.index])
		item.slot = slot.label
		items.append(item)
	_populate(items, items.size())
	_focus_row(index)
	_kit_count()


func _kit_count() -> void:
	var n := slots.filter(func(slot): return slot.include).size()
	count.text = "%d/%d" % [n, slots.size()]
	kit_import.disabled = busy or n == 0
	status.text = str(kit.title) + "   ·   Check slots to import"


func _next_take() -> void:
	var slot: Dictionary = slots[current]
	slot.index = (slot.index + 1) % slot.choices.size()
	_render_kit(current)


func _replace_slot() -> void:
	query.text = slots[current].label
	await _search(0)
	query.grab_focus()
	query.select_all()


func _use_take() -> void:
	var slot: Dictionary = slots[replacing]
	slot.index = slot.choices.find_custom(func(item): return item.id == sound.id)
	if slot.index == -1:
		slot.choices.append(_clean(sound))
		slot.index = slot.choices.size() - 1
	slot.include = true
	_render_kit(replacing)


func _toggle_slot() -> void:
	var row := results.get_edited()
	if not busy and row and rows.has(row):
		_set_checked(row, row.is_checked(1))


func _set_checked(row: TreeItem, on: bool) -> void:
	if view == "kit":
		slots[rows.find(row)].include = on
		_kit_count()
	elif random_mode:
		var item: Dictionary = row.get_metadata(0)
		if on:
			random_items[item.id] = _clean(item)
		else:
			random_items.erase(item.id)
		_update_tools()


func _toggle_random() -> void:
	if random_mode:
		_end_random()
	else:
		random_mode = true
	_restore(_snapshot())


func _end_random() -> void:
	random_mode = false
	random_items.clear()


func _expand_browser() -> void:
	if floating.visible:
		_dock_browser()
		return
	content.reparent(surround, false)
	floating.min_size = Vector2i(850 * scale, 390 * scale)
	expand.text = "↙"
	expand.tooltip_text = "Dock in the bottom panel"
	floating.popup_centered_clamped(Vector2i(1190 * scale, 670 * scale), 0.94)
	hide_bottom_panel()


func _dock_browser() -> void:
	if not floating.visible:
		return
	content.reparent(panel, false)
	expand.text = "↗"
	expand.tooltip_text = "Open a larger browser"
	floating.hide()
	make_bottom_panel_item_visible(panel)


func _pick_folder() -> void:
	folder_dialog.current_dir = custom_folder if DirAccess.dir_exists_absolute(custom_folder) else "res://"
	folder_dialog.popup_centered_ratio(0.55)


func _choose_folder(path: String) -> void:
	if path.begins_with("res://") and ".." not in path:
		custom_folder = path
		_remember("folder", path)
		folder_button.tooltip_text = path
		_finish("Import folder   ·   " + path)


func _drag_sound(pos: Vector2) -> Variant:
	var row := results.get_item_at_position(pos)
	if busy or not row:
		return null
	var item: Dictionary = row.get_metadata(0)
	var path := _path_for(item, _format_for(item))
	if not FileAccess.file_exists(path + ".import") or not FileAccess.file_exists(path):
		status.text = "Import this format before dragging it into the editor."
		return null
	var resource := ResourceLoader.load(path) as AudioStream
	if not resource:
		return null
	var label := Label.new()
	label.text = item.name
	results.set_drag_preview(label)
	return {"type": "resource", "resource": resource, "from": results}


func _load_shapes() -> void:
	# Older servers provide peaks only in the public store feed.
	catalog_requested = true
	catalog_loading = true
	var req := HTTPRequest.new()
	req.timeout = 12
	req.body_size_limit = 10 * 1024 * 1024
	req.max_redirects = 0
	panel.add_child(req)
	if req.request(SITE + "/store.php") != OK:
		catalog_loading = false
		req.queue_free()
		return
	var response: Array = await req.request_completed
	catalog_loading = false
	req.queue_free()
	if response[1] != 200:
		return
	var data = _json(response[3])
	if not data is Dictionary:
		return
	var items: Array = data.get("freeSounds", [])
	for pack in data.get("packs", []):
		items.append_array(pack.get("sounds", []))
	for item in items:
		if item.has("slug") and item.has("pk"):
			shapes[item.slug] = item.pk
	if not sound.is_empty() and peaks.is_empty():
		peaks = _values(sound.id)
		wave.queue_redraw()
	_resize()


# Fill only visible gaps, one public preview at a time. Never use a download URL.
func _fill_visible_wave() -> void:
	if content.size.x < 880 * scale:
		return
	for row in rows:
		var item: Dictionary = row.get_metadata(0)
		var id: String = item.id
		if shapes.has(id) or mini_tried.has(id):
			continue
		if not results.get_item_area_rect(row).intersects(Rect2(Vector2.ZERO, results.size)):
			continue
		var url := str(item.get("preview_url", ""))
		if not url.begins_with(SITE + "/") or url.begins_with(SITE + "/dl/"):
			continue
		mini_tried[id] = true
		if mini_request.request(url) != OK:
			return
		mini_busy = true
		var reply: Array = await mini_request.request_completed
		if reply[0] == HTTPRequest.RESULT_SUCCESS and reply[1] == 200 and not shapes.has(id):
			var stream := _stream(reply[3])
			if stream and stream.get_length() > 0 and stream.get_length() <= 30:
				var values := await _sample(stream, false)
				if not values.is_empty():
					shapes[id] = values
					if sound.get("id") == id and peaks.is_empty():
						peaks = values
						wave.queue_redraw()
					_resize()
		mini_busy = false
		return


func _values(id: String) -> PackedFloat32Array:
	var shape = shapes.get(id, "")
	if shape is PackedFloat32Array:
		return shape
	var values := PackedFloat32Array()
	if shape is String and shape.length() == 80:
		for c in shape:
			values.append(maxi(0, "0123456789abcdefghijklmnopqrstuvwxyz".find(c)) / 35.0)
	return values


func _mini(id: String) -> Texture2D:
	if minis.has(id):
		return minis[id]
	var values := _values(id)
	if values.is_empty():
		return null
	var image := Image.create(96, 22, false, Image.FORMAT_RGBA8)
	for i in 32:
		var h := maxi(1, roundi(values[i * values.size() / 32] * 10))
		image.fill_rect(Rect2i(i*3, 11-h, 2, h*2), Color("#93a2bb"))
	if scale != 1.0:
		image.resize(roundi(96*scale), roundi(22*scale))
	minis[id] = ImageTexture.create_from_image(image)
	return minis[id]


func _change_format(index: int) -> void:
	_remember("format", FORMATS[index])
	if FORMATS[index] != "wav":
		_clear_trim()
	_refresh()


func _loop_changed() -> void:
	_highlight(loop_preview, loop_preview.button_pressed)


func _trim_changed() -> void:
	if trim.button_pressed:
		format_pick.select(FORMATS.find("wav"))
		_finish("Drag the pink edges to trim a WAV copy.")
	else:
		_clear_trim()
		_finish("Full sound selected.")


func _clear_trim() -> void:
	trim.set_pressed_no_signal(false)
	range_start = 0
	range_end = 1
	dragging_edge = -1
