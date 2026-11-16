extends Control

const DataStore = preload("res://scripts/data_store.gd")
const Expedition = preload("res://scripts/expedition.gd")
const Storage = preload("res://scripts/storage.gd")
const RouteMap = preload("res://scripts/route_map.gd")
const FG := Color("e2e8e9")
const MUTED := Color("9cabb5")
const ACCENT := Color("dcc091")
const DANGER := Color("ed9a87")

var db: RefCounted
var expedition: RefCounted
var storage: RefCounted
var preferences: Dictionary
var inventory: Dictionary
var display_font: Font
var content: VBoxContainer
var body: Control
var screen := ""
var selected_mountain := "fuji"
var buttons: Dictionary = {}
var save_note := ""
var result_recorded := false

func _ready() -> void:
	db = DataStore.new()
	await db.load_web_overrides(self)
	storage = Storage.new(db)
	preferences = storage.settings()
	inventory = db.default_inventory()
	display_font = load("res://assets/fonts/NotoSansJP-Prototype.ttf")
	_apply_theme()
	show_title()

func t(key: String, args: Array = []) -> String:
	return db.text(key, args)

func _style(color: Color, border: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0 else 0)
	style.set_corner_radius_all(4)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style

func _apply_theme() -> void:
	var style := Theme.new()
	style.default_font = display_font
	style.default_font_size = 14
	style.set_color("font_color", "Label", FG)
	style.set_color("default_color", "RichTextLabel", FG)
	style.set_color("font_color", "Button", FG)
	style.set_color("font_hover_color", "Button", Color.WHITE)
	style.set_color("font_disabled_color", "Button", Color("72818d"))
	style.set_stylebox("normal", "Button", _style(Color("233b49"), Color("3c5360")))
	style.set_stylebox("hover", "Button", _style(Color("304c59"), ACCENT))
	style.set_stylebox("pressed", "Button", _style(Color("3d5861"), ACCENT))
	style.set_stylebox("disabled", "Button", _style(Color("192b36"), Color("2d414d")))
	style.set_stylebox("focus", "Button", _style(Color.TRANSPARENT, ACCENT))
	style.set_constant("separation", "VBoxContainer", 8)
	style.set_constant("separation", "HBoxContainer", 10)
	style.set_constant("h_separation", "GridContainer", 12)
	style.set_constant("v_separation", "GridContainer", 8)
	theme = style

func _label(parent: Node, value: String, font_size: int = 14, color: Color = FG, wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Node, key: String, value: String, callback: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 36
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if primary:
		button.add_theme_stylebox_override("normal", _style(Color("d4ba8f")))
		button.add_theme_color_override("font_color", Color("182c37"))
	parent.add_child(button)
	if callback.is_valid():
		button.pressed.connect(callback)
	if not key.is_empty():
		buttons[key] = button
	return button

func _vbox(parent: Node, expand: bool = false) -> VBoxContainer:
	var box := VBoxContainer.new()
	if expand:
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func _hbox(parent: Node, expand: bool = false) -> HBoxContainer:
	var box := HBoxContainer.new()
	if expand:
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func _space(parent: Node, expand: bool = false, pixels: float = 0.0) -> Control:
	var item := Control.new()
	item.custom_minimum_size.y = pixels
	if expand:
		item.size_flags_vertical = Control.SIZE_EXPAND_FILL
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(item)
	return item

func _screen(name_id: String, heading: String, back_callback: Callable = Callable()) -> void:
	screen = name_id
	buttons = {}
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var background := ColorRect.new()
	background.color = Color("101e29")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)
	content = _vbox(margin, true)
	var header := _hbox(content)
	_label(header, heading, 18)
	_space(header, true)
	_label(header, t("subtitle"), 12, MUTED)
	if back_callback.is_valid():
		_button(header, "back", t("back"), back_callback)
	var line := HSeparator.new()
	line.add_theme_stylebox_override("separator", _style(Color("30424c")))
	content.add_child(line)
	body = _hbox(content, true)

func _map(parent: Node, model: RefCounted = null, title: bool = false) -> Control:
	var map := RouteMap.new()
	map.db = db
	map.expedition = model
	map.display_font = display_font
	map.title_mode = title
	map.mountain_id = selected_mountain
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.size_flags_stretch_ratio = 1.0
	parent.add_child(map)
	return map

func _scroll(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	return _vbox(scroll, true)

func _confirm(value: String, callback: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = t("confirm")
	dialog.dialog_text = value
	dialog.ok_button_text = t("confirm")
	dialog.cancel_button_text = t("cancel")
	dialog.min_size = Vector2i(520, 180)
	add_child(dialog)
	dialog.confirmed.connect(func():
		dialog.queue_free()
		callback.call())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()
	buttons["dialog_confirm"] = dialog.get_ok_button()

func show_title() -> void:
	_screen("title", t("title"))
	_map(body, null, true)
	var right := _vbox(body, true)
	right.size_flags_stretch_ratio = 0.75
	_space(right, true)
	_label(right, t("title"), 30)
	_label(right, t("subtitle"), 14, ACCENT)
	_space(right, false, 12)
	_label(right, t("title_intro"), 16, FG, true)
	_space(right, false, 18)
	var candidate := Expedition.new(db)
	var exists := FileAccess.file_exists(storage.save_path)
	var valid: bool = storage.load_expedition(candidate) if exists else false
	if valid:
		_button(right, "continue", t("continue"), _continue_game, true)
	_button(right, "new", t("new_game"), show_mountains)
	_button(right, "settings", t("settings"), show_settings)
	_space(right, false, 12)
	var note := "save_title_ok" if valid else "save_none"
	if not storage.error.is_empty():
		note = storage.error
	_label(right, t(note), 13, DANGER if not storage.error.is_empty() else MUTED, true)
	var records: Dictionary = storage.read_json(storage.records_path)
	var completed := PackedStringArray()
	for item in db.catalog:
		if records.has(item.id):
			completed.append(item.name)
	_label(right, t("record_none") if completed.is_empty() else t("record_title", [" / ".join(completed)]), 13, MUTED, true)
	_space(right, true)

func show_settings() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = t("settings")
	dialog.ok_button_text = t("close")
	dialog.min_size = Vector2i(620, 290)
	add_child(dialog)
	var box := _vbox(dialog)
	box.custom_minimum_size = Vector2(580, 210)
	_label(box, t("settings_mode"), 18)
	var options := OptionButton.new()
	var modes := ["real", "light", "off"]
	for id in modes:
		options.add_item(t("mode_" + id))
	options.select(modes.find(preferences.mode))
	box.add_child(options)
	options.item_selected.connect(func(index: int):
		preferences.mode = modes[index]
		storage.write_json(storage.settings_path, preferences))
	_label(box, t("mode_help"), 14, FG, true)
	_label(box, t("mode_locked"), 13, MUTED, true)
	dialog.confirmed.connect(func():
		dialog.queue_free()
		show_title())
	dialog.popup_centered()
	buttons["mode_options"] = options
	buttons["settings_close"] = dialog.get_ok_button()

func show_mountains() -> void:
	_screen("mountains", t("mountain_select"), show_title)
	_map(body, null, true)
	var choices := _vbox(body, true)
	choices.size_flags_stretch_ratio = 0.9
	_space(choices, true)
	for item in db.catalog:
		var mountain_id := str(item.id)
		_label(choices, item.name, 24, FG if item.available else MUTED)
		_label(choices, t("mountain_info", [item.difficulty, int(item.summit), int(item.days), int(item.minutes)]), 13, MUTED)
		var button := _button(choices, "mountain_" + item.id, t("select"), func(): _choose_mountain(mountain_id), item.available)
		button.disabled = not item.available
		_space(choices, false, 16)
	_space(choices, true)

func _choose_mountain(id: String) -> void:
	selected_mountain = id
	inventory = db.default_inventory(id)
	show_preparation()

func show_preparation() -> void:
	_screen("preparation", t("prepare"), show_mountains)
	var list := _scroll(body)
	list.get_parent().size_flags_stretch_ratio = 1.5
	_label(list, t("gear_intro"), 14, MUTED, true)
	var recommended: Array = db.mountain(selected_mountain).recommended
	for item in db.equipment:
		var row := _hbox(list)
		var names := _vbox(row, true)
		_label(names, item.name + (" / " + t("recommended_tag") if item.id in recommended else ""), 15)
		_label(names, item.effect, 12, MUTED, true)
		var id := str(item.id)
		var minus := _button(row, "minus_" + id, "−", func(): _change_quantity(id, -1))
		minus.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		minus.custom_minimum_size.x = 32
		minus.disabled = inventory[id] <= 0
		var count := _label(row, str(int(inventory[id])) + str(item.get("unit", "")), 15)
		count.custom_minimum_size.x = 42
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var plus := _button(row, "plus_" + id, "+", func(): _change_quantity(id, 1))
		plus.custom_minimum_size.x = 32
		plus.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		plus.disabled = inventory[id] >= item.max
		_label(row, t("gear_weight", [float(item.weight)]), 12, MUTED).custom_minimum_size.x = 50
		list.add_child(HSeparator.new())
	var summary := _vbox(body, true)
	summary.custom_minimum_size.x = 310
	_map(summary, null, true).custom_minimum_size.y = 240
	var weight: float = db.weight(inventory)
	_label(summary, t("total_weight", [weight]), 27, DANGER if weight > db.rules.weight.maximum else FG)
	_label(summary, t("weight_guide", [float(db.rules.weight.recommended), float(db.rules.weight.maximum)]), 14, MUTED)
	var bar := ProgressBar.new()
	bar.max_value = db.rules.weight.maximum
	bar.value = weight
	bar.show_percentage = false
	bar.custom_minimum_size.y = 10
	summary.add_child(bar)
	var penalty := _preparation_penalties()
	var note := t("weight_ok")
	if weight > db.rules.weight.recommended:
		note = t("weight_penalty", [penalty.stamina * 100.0, penalty.risk])
	if weight > db.rules.weight.maximum:
		note = t("weight_over")
	_label(summary, note, 14, DANGER if weight > db.rules.weight.recommended else MUTED, true)
	_label(summary, t("mode_" + str(preferences.mode)), 14, ACCENT)
	_button(summary, "reset_loadout", t("loadout_reset"), func():
		inventory = db.default_inventory(selected_mountain)
		show_preparation())
	_button(summary, "depart", t("depart"), _request_departure, true).disabled = weight > db.rules.weight.maximum

func _preparation_penalties() -> Dictionary:
	var excess := maxf(0.0, db.weight(inventory) - float(db.rules.weight.recommended))
	return {"stamina": minf(float(db.rules.weight.stamina_maximum), excess * float(db.rules.weight.stamina_per_kg)), "risk": minf(float(db.rules.weight.risk_maximum), excess * float(db.rules.weight.risk_per_kg))}

func _change_quantity(id: String, delta: int) -> void:
	inventory[id] = int(inventory[id]) + delta
	show_preparation()

func _request_departure() -> void:
	var text := ""
	var penalty := _preparation_penalties()
	if db.weight(inventory) > db.rules.weight.recommended:
		text = t("overweight_confirm", [t("weight_penalty", [penalty.stamina * 100.0, penalty.risk])])
	if FileAccess.file_exists(storage.save_path):
		text += "\n" + t("overwrite_confirm")
	if text.is_empty():
		_depart()
	else:
		_confirm(text, _depart)

func _make_expedition() -> void:
	expedition = Expedition.new(db)
	expedition.checkpoint.connect(_on_checkpoint)
	result_recorded = false

func _depart() -> void:
	_make_expedition()
	if expedition.start(selected_mountain, inventory, str(preferences.mode)):
		show_expedition()

func _continue_game() -> void:
	_make_expedition()
	if storage.load_expedition(expedition):
		selected_mountain = str(expedition.state.mountain_id)
		save_note = "save_title_ok"
		if expedition.has_method("resume_pending"):
			expedition.resume_pending()
		show_expedition()
	else:
		show_title()

func _on_checkpoint(_reason: String) -> void:
	save_note = "save_ok" if storage.save_expedition(expedition) else storage.error

func _status(parent: Node, key: String, maximum: float, dangerous: bool) -> void:
	var box := _vbox(parent, true)
	var row := _hbox(box)
	_label(row, t("stat_" + key), 13, DANGER if dangerous else FG)
	_space(row, true)
	var value: float = float(expedition.state[key])
	_label(row, t("stat_percent", [value]) if key == "spo2" else t("stat_value", [value, maximum]), 13, DANGER if dangerous else MUTED)
	var bar := ProgressBar.new()
	bar.min_value = float(db.rules.status.spo2_min) if key == "spo2" else float(db.rules.status.min)
	bar.max_value = maximum
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size.y = 6
	bar.add_theme_stylebox_override("background", _style(Color("263a45")))
	bar.add_theme_stylebox_override("fill", _style(DANGER if dangerous else Color("9bb7ab")))
	box.add_child(bar)

func _risk_factors(risk_value: Dictionary) -> String:
	var values := PackedStringArray()
	for factor in risk_value.factors:
		values.append(t("risk_factor", [t(factor.key), float(factor.value)]))
	return " / ".join(values)

func show_expedition() -> void:
	if expedition.state.phase == "result":
		show_result()
		return
	_screen("expedition", t("title") + " / " + t("phase_" + expedition.state.phase), func(): _confirm(t("title_confirm"), show_title))
	var map_column := _vbox(body, true)
	map_column.size_flags_stretch_ratio = 0.82
	_map(map_column, expedition)
	var info := _vbox(body, true)
	info.size_flags_stretch_ratio = 1.18
	info.add_theme_constant_override("separation", 5)
	var heading := _hbox(info)
	_label(heading, expedition.clock_text(), 21, ACCENT)
	_space(heading, true)
	_label(heading, t("mode_" + expedition.state.mode), 12, MUTED)
	_label(info, t("current_location", [expedition.location_name(), expedition.altitude()]), 14)
	var grid := GridContainer.new()
	grid.columns = 3
	info.add_child(grid)
	var s: Dictionary = expedition.state
	_status(grid, "stamina", db.rules.status.max, s.stamina < db.rules.risk.fatigue_below)
	_status(grid, "satiety", db.rules.status.max, s.satiety <= db.rules.status.min)
	_status(grid, "temperature", db.rules.status.max, s.temperature < db.rules.survival.cold_threshold)
	_status(grid, "spo2", db.rules.status.spo2_max, s.spo2 < db.rules.altitude.sickness_recover_spo2)
	_status(grid, "sickness", db.rules.status.max, s.sickness >= db.rules.altitude.mild)
	_status(grid, "acclimatization", db.rules.status.max, false)
	var injury := PackedStringArray()
	if s.minor_injury:
		injury.append(t("injury_minor"))
	if s.major_injury:
		injury.append(t("injury_major"))
	if s.knee_pain:
		injury.append(t("condition_knee"))
	if s.tent_damaged:
		injury.append(t("condition_tent"))
	if not injury.is_empty():
		_label(map_column, " / ".join(injury), 12, DANGER)
	var weather_row := _hbox(info)
	_label(weather_row, t("weather_now", [t("weather_" + expedition.weather())]), 16)
	_space(weather_row, true)
	_label(weather_row, t("forecast_info", [int(s.forecast.issued_at) % int(db.rules.clock.hours_per_day), int(s.forecast.accuracy)]), 12, MUTED)
	var forecast_values := PackedStringArray()
	for slot in s.forecast.slots:
		forecast_values.append(t("forecast_slot", [int(slot.start) % int(db.rules.clock.hours_per_day), int(slot.end) % int(db.rules.clock.hours_per_day), t("weather_" + slot.weather)]))
	_label(info, " / ".join(forecast_values), 13, MUTED).tooltip_text = t("forecast_subject")
	var risk_value: Dictionary = expedition.risk()
	var color := DANGER if risk_value.level in ["high", "danger"] else ACCENT
	_label(info, t("risk_title", [t("risk_" + risk_value.level), float(risk_value.percent)]), 16, color).tooltip_text = t("risk_note")
	_label(info, _risk_factors(risk_value), 12, MUTED, true)
	_label(info, t("risk_hazard", [risk_value.hazard, expedition.band()]), 12, MUTED)
	if expedition.weather() in ["wind", "blizzard"]:
		_label(map_column, t("weather_wind_warning"), 12, DANGER, true)
	_label(info, t("supplies", [int(s.inventory.food), float(s.inventory.water), float(s.oxygen_left), expedition.total_weight()]), 13)
	if s.summit_time >= 0:
		_label(map_column, t("supplies_warning"), 12, ACCENT, true)
	if not s.edge.is_empty():
		_label(map_column, t("route_partial"), 12, MUTED, true)
	if s.inventory.water <= 0:
		_label(map_column, t("water_warning"), 12, DANGER, true)
	if not s.event_history.is_empty():
		var recent: Dictionary = s.event_history[-1]
		_label(map_column, t("event_recent") + " / " + expedition.clock_text(int(recent.time)), 12, ACCENT)
		_label(map_column, str(recent.text), 13, FG, true)
	var actions := GridContainer.new()
	actions.columns = 3
	info.add_child(actions)
	for action in ["move", "rest", "sleep", "meal", "oxygen", "retreat"]:
		var box := _vbox(actions, true)
		var id := str(action)
		var reason: String = expedition.action_reason(id)
		var value := t("action_" + id)
		if id == "move":
			var plan: Dictionary = expedition.movement_plan()
			value = t("action_move", [int(plan.get("hours", 0))])
		var button := _button(box, id, value, func(): _request_action(id), id == "move")
		button.disabled = not reason.is_empty()
		button.tooltip_text = t(reason) if not reason.is_empty() else (t("sleep_hint") if id == "sleep" else "")
		if not reason.is_empty():
			_label(box, t(reason), 11, MUTED, true)
	var utilities := _hbox(info)
	for action in ["snack", "first_aid", "rescue"]:
		var id := str(action)
		var button := _button(utilities, id, t("action_" + id), func(): _request_action(id))
		button.custom_minimum_size.y = 28
		button.add_theme_font_size_override("font_size", 12)
		var reason: String = expedition.action_reason(id)
		button.disabled = not reason.is_empty()
		button.tooltip_text = t(reason) if not reason.is_empty() else t("action_no_time")
	var oxygen := CheckButton.new()
	oxygen.text = t("oxygen_toggle")
	oxygen.add_theme_font_size_override("font_size", 12)
	oxygen.button_pressed = s.oxygen_on
	oxygen.disabled = not s.edge.is_empty() or s.oxygen_left <= 0
	oxygen.tooltip_text = t("oxygen_hint")
	utilities.add_child(oxygen)
	oxygen.toggled.connect(func(_enabled: bool):
		expedition.toggle_oxygen()
		show_expedition())
	_label(info, t("action_log"), 12, MUTED)
	var logs := RichTextLabel.new()
	logs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	logs.custom_minimum_size.y = 55
	logs.add_theme_font_size_override("normal_font_size", 12)
	logs.selection_enabled = true
	logs.scroll_following = true
	info.add_child(logs)
	for entry in s.logs:
		if entry.time > s.time - 10:
			logs.append_text(t("log_line", [expedition.clock_text(int(entry.time)), entry.text]) + "\n")
	_label(info, t(save_note) if not save_note.is_empty() else t("save_none"), 11, DANGER if save_note in ["save_failed", "save_web_unavailable"] else MUTED, true)

func _request_action(id: String) -> void:
	if id == "retreat":
		_confirm(t("retreat_confirm"), func(): _act(id))
	elif id == "rescue":
		_confirm(t("rescue_confirm"), func(): _act(id))
	elif id == "move" and expedition.risk().level in ["high", "danger"]:
		var current: Dictionary = expedition.risk()
		_confirm(t("risk_confirm", [t("risk_" + current.level), _risk_factors(current)]), func(): _act(id))
	else:
		_act(id)

func _act(id: String) -> void:
	expedition.act(id)
	show_expedition()

func show_result() -> void:
	if not result_recorded:
		storage.record_return(expedition)
		storage.clear_expedition()
		result_recorded = true
	var s: Dictionary = expedition.state
	_screen("result", t("phase_result"))
	var summary := _vbox(body, true)
	summary.size_flags_stretch_ratio = 0.8
	_label(summary, t("result_" + s.result), 28, ACCENT if s.result == "returned" else FG)
	_label(summary, t("cause_returned") if s.result in ["returned", "retreated"] else t(s.cause), 15, MUTED, true)
	_label(summary, t("result_success_note" if s.result == "returned" else ("result_retreat_note" if s.result == "retreated" else "result_failure_note")), 14, MUTED, true)
	var elapsed := int(s.time - db.rules.clock.start_hour)
	_label(summary, t("result_details", [float(s.maximum_altitude), float(elapsed) / float(db.rules.clock.hours_per_day), elapsed]), 14, FG, true)
	_label(summary, t("result_summit", [expedition.clock_text(int(s.summit_time))]) if s.summit_time >= 0 else t("result_no_summit"), 14, MUTED)
	_map(summary, expedition).custom_minimum_size.y = 240
	var weather_evaluation := t("evaluation_weather_return", [s.forecast_misses.size()])
	if not s.retreat_weather.is_empty():
		weather_evaluation = t("evaluation_weather_retreat", [t("weather_" + s.retreat_weather)])
	_label(summary, weather_evaluation, 13, FG, true)
	_label(summary, t("evaluation_stamina", [int(s.danger_entries)]), 13, FG, true)
	_label(summary, t("evaluation_acclimatization", [int(s.high_sleeps)]), 13, FG, true)
	if not storage.error.is_empty():
		_label(summary, t(storage.error), 13, DANGER, true)
	var nav := _hbox(summary)
	_button(nav, "to_mountains", t("to_mountains"), show_mountains, true)
	_button(nav, "to_title", t("to_title"), show_title)
	var log_column := _vbox(body, true)
	_label(log_column, t("result_full_log"), 18)
	var logs := RichTextLabel.new()
	logs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	logs.selection_enabled = true
	log_column.add_child(logs)
	for entry in s.logs:
		logs.append_text(t("log_line", [expedition.clock_text(int(entry.time)), entry.text]) + "\n")
