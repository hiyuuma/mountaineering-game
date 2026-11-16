extends SceneTree

const Autoplayer = preload("res://tests/autoplayer.gd")
var ui: Control
var captures: Dictionary = {}
var failures := 0
var folder := "res://../reports/run1"

func _init() -> void:
	call_deferred("_run")

func capture(name_id: String) -> void:
	for i in range(4):
		await process_frame
	var result := ERR_UNAVAILABLE
	var width := int(root.get_visible_rect().size.x)
	var height := int(root.get_visible_rect().size.y)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		result = image.save_png(folder.path_join(name_id + ".png"))
		width = image.get_width()
		height = image.get_height()
	var controls := {}
	var text_controls: Array = []
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_collect_text(ui, text_controls, bounds)
	for key in ui.buttons:
		var button: Control = ui.buttons[key]
		if not is_instance_valid(button) or not button.is_visible_in_tree():
			continue
		var rect := button.get_global_rect()
		var within := bounds.encloses(rect)
		# Equipment rows intentionally live inside the preparation scroll area.
		var scroll_item: bool = key.begins_with("plus_") or key.begins_with("minus_")
		if not within and not scroll_item:
			failures += 1
		controls[key] = {"x": rect.position.x, "y": rect.position.y, "width": rect.size.x, "height": rect.size.y, "inside_viewport": within}
	if ui.screen == "expedition":
		for item in text_controls:
			if not item.inside_viewport:
				failures += 1
	captures[name_id] = {"screen": ui.screen, "width": width, "height": height, "png_error": result, "buttons": controls, "text_controls": text_controls, "display_driver": DisplayServer.get_name()}
	if result != OK and result != ERR_UNAVAILABLE:
		failures += 1
	print("CAPTURE/LAYOUT ", name_id, " ", width, "x", height, " ", DisplayServer.get_name())

func _collect_text(node: Node, result: Array, bounds: Rect2) -> void:
	if node is Control and node.is_visible_in_tree() and (node is Label or node is RichTextLabel or node is CheckButton):
		var rect: Rect2 = node.get_global_rect()
		result.append({"type": node.get_class(), "text": str(node.text).left(100), "x": rect.position.x, "y": rect.position.y, "width": rect.size.x, "height": rect.size.y, "inside_viewport": bounds.encloses(rect)})
	for child in node.get_children():
		_collect_text(child, result, bounds)

func _run() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	var scene := load("res://scenes/main.tscn") as PackedScene
	ui = scene.instantiate()
	root.add_child(ui)
	await process_frame
	ui.storage.save_path = "user://capture-expedition.json"
	ui.storage.clear_expedition()
	ui.show_title()
	await capture("01-title")
	ui.buttons.new.pressed.emit()
	await capture("02-mountains")
	ui.buttons.mountain_fuji.pressed.emit()
	await capture("03-preparation")
	ui._make_expedition()
	ui.expedition.start("fuji", ui.db.default_inventory(), "light", 0)
	var proof: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("summit-proof.json")))
	ui.expedition.start("fuji", ui.db.default_inventory(), "light", int(proof.rng_seed))
	for i in range(40):
		if ui.expedition.state.phase == "result" or ui.expedition.state.node >= 2:
			break
		ui.expedition.act(Autoplayer.choose(ui.expedition))
	ui.show_expedition()
	await capture("04-ascent")
	ui.expedition.restore(proof)
	ui.show_expedition()
	await capture("05-descent")
	# A clearly named visual fixture exercises the densest warning state.
	ui.expedition.state.node = 3
	ui.expedition.state.stamina = 14.0
	ui.expedition.state.temperature = 25.0
	ui.expedition.state.satiety = 0.0
	ui.expedition.state.sickness = 60.0
	ui.expedition.state.timeline.fill("blizzard")
	ui.expedition.state.inventory.water = 0.0
	ui.expedition.state.water_hours = 0.0
	ui.expedition.state.minor_injury = true
	ui.expedition.state.edge = {"a": 3, "b": 4, "from": 4, "fraction": 0.5}
	ui.show_expedition()
	await capture("06-weather-warning-fixture")
	var returned: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("return-proof.json")))
	ui.expedition.restore(returned)
	ui.show_expedition()
	await capture("07-result")
	var file := FileAccess.open(folder.path_join("screenshots.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"captures": captures, "layout_failures": failures}, "\t"))
	file.close()
	ui.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
