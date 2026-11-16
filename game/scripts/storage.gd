extends RefCounted

var db: RefCounted
var save_path := "user://expedition.json"
var settings_path := "user://settings.json"
var records_path := "user://records.json"
var error := ""
var persistent := true

func _init(database: RefCounted) -> void:
	db = database
	if OS.has_feature("web"):
		persistent = OS.is_userfs_persistent()
		if not persistent:
			error = "save_web_unavailable"

func write_json(path: String, value: Dictionary) -> bool:
	if not persistent:
		error = "save_web_unavailable"
		return false
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		error = "save_failed"
		return false
	# Preserve fractional inventory and status values across JSON round trips.
	file.store_string(JSON.stringify(value, "\t", true, true))
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK:
		error = "save_failed"
		return false
	var renamed := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if renamed != OK:
		error = "save_failed"
		return false
	error = ""
	return true

func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		error = "save_invalid"
		return {}
	return json.data

func save_expedition(expedition: RefCounted) -> bool:
	return write_json(save_path, expedition.snapshot())

func load_expedition(expedition: RefCounted) -> bool:
	var saved := read_json(save_path)
	if saved.is_empty():
		return false
	if saved.get("version", -1) != db.rules.schema_version:
		error = "save_incompatible"
		return false
	if not expedition.restore(saved):
		error = "save_invalid"
		return false
	error = "" if persistent else "save_web_unavailable"
	return true

func clear_expedition() -> void:
	if FileAccess.file_exists(save_path):
		var result := DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
		if result != OK:
			error = "save_failed"

func settings() -> Dictionary:
	var value := read_json(settings_path)
	var mode := str(value.get("mode", "light"))
	if not db.rules.modes.has(mode):
		mode = "light"
	var volume = value.get("volume", 0.7)
	if not (volume is int or volume is float) or not is_finite(float(volume)):
		volume = 0.7
	return {"mode": mode, "volume": clampf(float(volume), 0.0, 1.0)}

func record_return(expedition: RefCounted) -> bool:
	if expedition.state.result != "returned":
		return true
	var records := read_json(records_path)
	records[expedition.state.mountain_id] = {"summit_time": expedition.state.summit_time, "return_time": expedition.state.time, "mode": expedition.state.mode}
	return write_json(records_path, records)
