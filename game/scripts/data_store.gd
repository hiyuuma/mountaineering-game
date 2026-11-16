extends RefCounted

var rules: Dictionary
var equipment: Array
var catalog: Array
var strings: Dictionary
var data_root := "res://data"
var error := ""
var data_bundle: Dictionary = {}

func _init() -> void:
	# A complete sibling data/ directory overrides packaged data in native exports.
	var external := OS.get_executable_path().get_base_dir().path_join("data")
	if not OS.has_feature("editor") and not OS.has_feature("web") and FileAccess.file_exists(external.path_join("rules.json")):
		data_root = external
	rules = read_json("rules.json", {})
	equipment = read_json("equipment.json", [])
	catalog = read_json("mountains/catalog.json", [])
	strings = read_json("strings.ja.json", {})

func read_json(relative: String, fallback: Variant) -> Variant:
	if data_bundle.has(relative):
		return data_bundle[relative]
	var path := data_root.path_join(relative)
	if not FileAccess.file_exists(path):
		error = "Missing data: " + path
		return fallback
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		error = "Invalid JSON: " + path
		return fallback
	return json.data

func apply_data_bundle(bundle: Dictionary) -> bool:
	# Stage the whole bundle before changing any live rule or route data.
	if not bundle.get("rules.json") is Dictionary or not bundle.get("equipment.json") is Array or not bundle.get("mountains/catalog.json") is Array or not bundle.get("strings.ja.json") is Dictionary:
		return false
	var next_rules: Dictionary = bundle["rules.json"]
	for key in rules:
		if not next_rules.has(key):
			return false
	for entry in bundle["mountains/catalog.json"]:
		if not entry is Dictionary:
			return false
		if entry.get("available", false):
			var relative := "mountains/" + str(entry.get("data", ""))
			if not bundle.get(relative) is Dictionary:
				return false
			var route: Dictionary = bundle[relative]
			if not route.get("nodes") is Array or not route.get("segments") is Array or route.nodes.size() < 2 or route.segments.size() != route.nodes.size() - 1:
				return false
	data_bundle = bundle
	rules = bundle["rules.json"]
	equipment = bundle["equipment.json"]
	catalog = bundle["mountains/catalog.json"]
	strings = bundle["strings.ja.json"]
	return true

func load_web_overrides(owner: Node) -> void:
	if not OS.has_feature("web") or not Engine.has_singleton("JavaScriptBridge"):
		return
	# GDScript uses the engine bridge only to find the current page's directory.
	# All data requests are ordinary assets from that same directory and origin.
	var bridge = Engine.get_singleton("JavaScriptBridge")
	var browser_window = bridge.get_interface("window")
	if browser_window == null:
		return
	var page_url := str(browser_window.location.href).get_slice("#", 0).get_slice("?", 0)
	var prefix := page_url.get_base_dir() + "/data/"
	var bundle := {}
	for relative in ["rules.json", "equipment.json", "mountains/catalog.json", "strings.ja.json"]:
		var value = await _fetch_json(owner, prefix + str(relative))
		if value == null:
			push_warning("External Web data unavailable; using the packaged data bundle.")
			return
		bundle[relative] = value
	if not bundle["mountains/catalog.json"] is Array:
		return
	for entry in bundle["mountains/catalog.json"]:
		if entry is Dictionary and entry.get("available", false):
			var relative := "mountains/" + str(entry.get("data", ""))
			var value = await _fetch_json(owner, prefix + relative)
			if value == null:
				return
			bundle[relative] = value
	if not apply_data_bundle(bundle):
		push_warning("External Web data has an invalid structure; using the packaged data bundle.")

func _fetch_json(owner: Node, url: String) -> Variant:
	var request := HTTPRequest.new()
	request.timeout = 10.0
	owner.add_child(request)
	if request.request(url) != OK:
		request.queue_free()
		return null
	var response: Array = await request.request_completed
	request.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
		return null
	var json := JSON.new()
	if json.parse(response[3].get_string_from_utf8()) != OK:
		return null
	return json.data

func mountain(id: String) -> Dictionary:
	for entry in catalog:
		if entry.id == id and entry.get("available", false):
			return read_json("mountains/" + str(entry.data), {})
	return {}

func text(key: String, args: Array = []) -> String:
	var value := str(strings.get(key, "[" + key + "]"))
	return value % args if not args.is_empty() else value

func default_inventory(mountain_id: String = "fuji") -> Dictionary:
	var result := {}
	for item in equipment:
		result[item.id] = item.default
	result.merge(mountain(mountain_id).get("loadout", {}), true)
	return result

func weight(inventory: Dictionary) -> float:
	var total := 0.0
	for item in equipment:
		total += float(item.weight) * float(inventory.get(item.id, 0))
	# Decimal equipment weights can sum to 22.000000000000004 in binary.
	# Keep sub-gram water precision while comparing the actual 22 kg limit.
	return roundf(total * 1000000000.0) / 1000000000.0

func valid_inventory(inventory: Dictionary) -> bool:
	for item in equipment:
		var quantity = inventory.get(item.id, -1)
		if not (quantity is int or quantity is float) or not is_finite(float(quantity)):
			return false
		if quantity < 0 or quantity > item.max:
			return false
	return true
