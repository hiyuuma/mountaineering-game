extends SceneTree

const DataStore = preload("res://scripts/data_store.gd")
const Expedition = preload("res://scripts/expedition.gd")
const Storage = preload("res://scripts/storage.gd")
const Autoplayer = preload("res://tests/autoplayer.gd")
const Run2Checks = preload("res://tests/run2_checks.gd")
const Run3Checks = preload("res://tests/run3_checks.gd")

var checks: Array = []
var expeditions: Array = []
var failures := 0
var db: RefCounted
var report_dir := "res://../reports/run3"

func _init() -> void:
	call_deferred("_run")

func check(name: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"name": name, "passed": passed, "detail": detail})
	if not passed:
		failures += 1
		print("FAIL: ", name, " ", detail)

func fresh(mode: String = "real", seed_value: int = 42, extra_oxygen: bool = false, mountain_id: String = "fuji") -> RefCounted:
	var model := Expedition.new(db)
	var inventory: Dictionary = db.default_inventory(mountain_id)
	if extra_oxygen:
		inventory.oxygen = 1
	model.start(mountain_id, inventory, mode, seed_value)
	return model

func clear_weather(model: RefCounted) -> void:
	model.state.timeline.fill("clear")
	model._issue_forecast()

func _run() -> void:
	db = DataStore.new()
	check("data_load", db.error.is_empty(), db.error)
	check("fuji_route_matches_spec", db.mountain("fuji").nodes.map(func(n): return int(n.altitude)) == [2305, 2700, 3100, 3400, 3776])
	check("all_mountains_available", db.catalog.all(func(item): return item.available) and not db.mountain("hotaka").is_empty() and not db.mountain("k2").is_empty())
	check("default_loadout_weight", is_equal_approx(db.weight(db.default_inventory()), 12.1))
	var alternate := DataStore.new()
	var bundle := {"rules.json": db.rules.duplicate(true), "equipment.json": db.equipment.duplicate(true), "mountains/catalog.json": db.catalog.duplicate(true), "strings.ja.json": db.strings.duplicate(true), "mountains/fuji.json": db.mountain("fuji")}
	for id in ["hotaka", "k2"]:
		bundle["mountains/" + id + ".json"] = db.mountain(id)
	bundle["rules.json"].status.stamina = 73.0
	var applied: bool = alternate.apply_data_bundle(bundle)
	var alternate_model := Expedition.new(alternate)
	alternate_model.start("fuji", alternate.default_inventory(), "light", 0)
	check("data_bundle_replaces_rules_without_code_changes", applied and alternate_model.state.stamina == 73)
	check("incomplete_data_bundle_rejected_atomically", not alternate.apply_data_bundle({}) and alternate.rules.status.stamina == 73)
	_test_status_and_actions()
	_test_risk()
	_test_forecast()
	_test_saves()
	_test_endings()
	Run2Checks.new(self).run()
	Run3Checks.new(self).run()
	_test_autoplay()
	await _test_ui()
	var report := {"godot_version": Engine.get_version_info().string, "checks": checks, "passed": checks.size() - failures, "failed": failures, "autoplay_count": expeditions.size()}
	var file := FileAccess.open(report_dir.path_join("checks.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	file = FileAccess.open(report_dir.path_join("autoplay.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(expeditions, "\t"))
	file.close()
	print("CHECKS: ", checks.size() - failures, "/", checks.size(), " passed; autoplay expeditions: ", expeditions.size())
	quit(0 if failures == 0 else 1)

func _test_status_and_actions() -> void:
	var model := fresh()
	check("initial_status", model.state.stamina == 100 and model.state.satiety == 80 and model.state.temperature == 100 and model.state.sickness == 0 and model.state.acclimatization == 0 and model.state.spo2 == 96)
	for mode in ["real", "light", "off"]:
		model = fresh(mode)
		clear_weather(model)
		model.state.stamina = 50.0
		model.act("rest")
		var expected := {"real": [58.0, 78.0], "light": [59.6, 79.0], "off": [58.0, 80.0]}
		check("mode_" + mode + "_hourly_delta", is_equal_approx(model.state.stamina, expected[mode][0]) and model.state.satiety == expected[mode][1] and model.state.time == 5, model.snapshot())
	model = fresh()
	clear_weather(model)
	model.state.node = 2
	model.state.stamina = 20.0
	model.state.sickness = 50.0
	model.state.minor_injury = true
	var food_before: int = model.state.inventory.food
	model.act("sleep")
	check("sleep_exactly_eight_hours_and_one_food", model.state.time == 12 and model.state.inventory.food == food_before - 1)
	check("sleep_recovery_and_acclimatization", model.state.stamina == 70 and model.state.acclimatization == 15 and not model.state.minor_injury and model.state.sickness == 0, model.snapshot())
	check("sleep_altitude_oxygen", is_equal_approx(model.state.spo2, 91.5))
	model.state.node = 1
	check("sleep_allowed_at_seventh_flat_site", model.action_reason("sleep").is_empty())
	model.state.node = 2
	model.state.stamina = 19.0
	check("fatigue_blocks_high_ascent", model.action_reason("move") == "reason_fatigued")
	model.state.phase = "descent"
	check("fatigue_allows_descent", model.action_reason("move").is_empty())
	model.state.phase = "ascent"
	model.state.stamina = 100.0
	model.state.sickness = 85.0
	check("severe_sickness_blocks_ascent", model.action_reason("move") == "reason_severe")
	model.state.phase = "descent"
	check("severe_sickness_allows_descent", model.action_reason("move").is_empty())
	model.state.temperature = 29.0
	check("cold_doubles_descent_time", model.movement_plan().hours == 2)
	model.state.temperature = 100.0
	model.state.major_injury = true
	check("major_injury_doubles_descent_time", model.movement_plan().hours == 2)
	model = fresh("real", 42, true)
	clear_weather(model)
	var before: int = int(model.state.time)
	var cost_before: float = model.movement_cost(model.mountain.segments[0], 1)
	model.toggle_oxygen()
	check("oxygen_toggle_is_free", model.state.time == before and model.state.spo2 == 99)
	check("oxygen_halves_move_cost", is_equal_approx(model.movement_cost(model.mountain.segments[0], 1), cost_before / 2.0))
	model.act("oxygen")
	check("oxygen_action_consumes_one_hour", model.state.time == before + 1 and model.state.oxygen_left == 15)
	model.toggle_oxygen()
	model.act("rest")
	check("oxygen_off_does_not_consume", model.state.oxygen_left == 15)
	model = fresh()
	clear_weather(model)
	model.state.stamina = 40.0
	model.state.satiety = 30.0
	model.act("meal")
	check("meal_recovers_with_stove_and_time", model.state.stamina == 45 and model.state.satiety == 68 and model.state.time == 5)
	var time_before: int = model.state.time
	model.act("snack")
	check("snack_is_free", model.state.time == time_before and model.state.satiety == 78)
	model.state.inventory.water = 0.0
	model.state.water_hours = 0.0
	model.act("rest")
	check("no_water_doubles_hunger", model.state.satiety == 74)
	var short_water := fresh()
	clear_weather(short_water)
	short_water.state.inventory.water = 0.5
	short_water.state.water_hours = 12.0
	short_water.act("rest")
	check("partial_day_water_shortage_doubles_hunger", short_water.state.satiety == 76)
	model.state.minor_injury = true
	model.act("first_aid")
	check("first_aid_cures_without_time", not model.state.minor_injury and model.state.inventory.first_aid == 0 and model.state.time == time_before + 1)
	var heavy: Dictionary = db.default_inventory()
	heavy.water = 10
	heavy.oxygen = 2
	var invalid := Expedition.new(db)
	check("over_limit_prevents_departure", not invalid.start("fuji", heavy, "real", 1))
	model = fresh("real", 1, true)
	check("over_guide_weight_penalty", is_equal_approx(model.weight_penalties().stamina, 0.03) and is_equal_approx(model.weight_penalties().risk, 0.6))

func _test_risk() -> void:
	var model := fresh()
	clear_weather(model)
	check("risk_low_base_medium_terrain", model.risk().percent == 1 and model.risk().level == "low")
	model.state.node = 2
	check("risk_medium_high_terrain", model.risk().percent == 3 and model.risk().level == "medium")
	model.state.stamina = 14.0
	check("risk_high_from_fatigue", model.risk().percent == 10 and model.risk().level == "high")
	model.state.node = 3
	model.state.phase = "descent"
	check("risk_danger_descent_fatigue", model.risk().percent == 12 and model.risk().level == "danger")
	model.state.timeline.fill("blizzard")
	model.state.sickness = 60.0
	check("risk_weather_and_sickness", model.risk().percent == 23)
	model.state.inventory.crampons = 1
	check("risk_crampons_reduction", model.risk().percent == 21)
	model.state.inventory.water = 7
	check("risk_fractional_weight", is_equal_approx(model.risk().percent, 23.9), model.risk())
	model.state.time = 22
	model.state.inventory.headlamp = 0
	check("risk_night_without_headlamp", is_equal_approx(model.risk().percent, 26.8), model.risk())

func _test_forecast() -> void:
	var model := fresh()
	check("forecast_accuracy_all_bands_day1", [model.forecast_accuracy(0,1),model.forecast_accuracy(1,1),model.forecast_accuracy(2,1),model.forecast_accuracy(3,1),model.forecast_accuracy(4,1)] == [80,80,70,65,60])
	check("forecast_accuracy_late_day", [model.forecast_accuracy(0,3),model.forecast_accuracy(2,3),model.forecast_accuracy(3,3),model.forecast_accuracy(4,3)] == [70,60,55,50])
	var timeline_before: Array = model.state.timeline.duplicate()
	var matches := 0
	var total := 4000
	var valid_neighbors := true
	for i in range(int(total / 2)):
		model._issue_forecast()
		for slot in model.state.forecast.slots:
			var actual: String = model.weather_at(int(slot.start), model.altitude())
			if actual == slot.weather:
				matches += 1
			elif absi(int(db.rules.weather[actual].severity) - int(db.rules.weather[slot.weather].severity)) != 1:
				valid_neighbors = false
	check("forecast_errors_only_one_severity_step", valid_neighbors)
	check("forecast_empirical_80_percent", absf(float(matches) / float(total) - 0.8) < 0.03, {"matches": matches, "samples": total, "rate": float(matches) / float(total)})
	check("forecast_never_rewrites_actual_schedule", timeline_before == model.state.timeline)
	model.state.timeline.fill("blizzard")
	check("fuji_blizzard_only_near_summit", model.weather_at(4, 2305) == "wind" and model.weather_at(4, 3400) == "blizzard")
	var seed1 := fresh("real", 87)
	var seed2 := fresh("real", 87)
	check("seed_reproduces_hidden_weather", seed1.state.timeline == seed2.state.timeline and seed1.state.forecast == seed2.state.forecast)

func _test_saves() -> void:
	var model := fresh()
	model.act("rest")
	var store := Storage.new(db)
	store.save_path = "user://test-expedition.json"
	check("save_to_local_json", store.save_expedition(model), store.error)
	var loaded := Expedition.new(db)
	check("load_local_json", store.load_expedition(loaded), store.error)
	check("save_preserves_complete_state", same_snapshot(model.snapshot(), loaded.snapshot()), snapshot_differences(model.snapshot(), loaded.snapshot()))
	model.act("move")
	loaded.act("move")
	check("save_preserves_rng_and_future_outcome", same_snapshot(model.snapshot(), loaded.snapshot()), snapshot_differences(model.snapshot(), loaded.snapshot()))
	var bad: Dictionary = model.snapshot()
	bad.version = 999
	check("unsupported_save_rejected", not loaded.restore(bad))
	bad = model.snapshot()
	bad.stamina = "broken"
	check("malformed_status_rejected", not loaded.restore(bad))
	bad = model.snapshot()
	bad.erase("pending_action")
	check("incomplete_save_rejected", not loaded.restore(bad))
	var save_error := Storage.new(db)
	save_error.save_path = "user://missing-directory/save.json"
	check("save_failure_is_reported", not save_error.save_expedition(model) and save_error.error == "save_failed")
	model = fresh()
	clear_weather(model)
	model.state.node = 2
	model.state.time = 25
	model.state.stamina = 30.0
	var checkpoints: Array = []
	var capture_sleep := func(reason: String):
		if reason == "daily": checkpoints.append(model.snapshot())
	model.checkpoint.connect(capture_sleep)
	model.act("sleep")
	model.checkpoint.disconnect(capture_sleep)
	check("daily_checkpoint_during_sleep_at_04", checkpoints.size() == 1 and checkpoints[0].time == 28 and checkpoints[0].pending_action.remaining == 5)
	loaded = Expedition.new(db)
	store.write_json(store.save_path, checkpoints[0])
	var restored: bool = store.load_expedition(loaded)
	loaded.resume_pending()
	check("sleep_resumes_after_mid_action_autosave", restored and same_snapshot(loaded.snapshot(), model.snapshot()), {"loaded": restored, "difference": snapshot_differences(loaded.snapshot(), model.snapshot())})
	model = fresh()
	clear_weather(model)
	model.state.time = 27
	# Isolate autosave continuation from accidents in this unit fixture.
	model.mountain = model.mountain.duplicate(true)
	model.mountain.segments[0].danger = "low"
	checkpoints = []
	var capture_move := func(reason: String):
		if reason == "daily": checkpoints.append(model.snapshot())
	model.checkpoint.connect(capture_move)
	model.act("move")
	model.checkpoint.disconnect(capture_move)
	check("daily_checkpoint_during_move_at_04", checkpoints.size() == 1 and checkpoints[0].time == 28 and not checkpoints[0].edge.is_empty())
	loaded = Expedition.new(db)
	store.write_json(store.save_path, checkpoints[0])
	var moved_restored: bool = loaded.restore(store.read_json(store.save_path))
	loaded.mountain = model.mountain.duplicate(true)
	if moved_restored:
		loaded.resume_pending()
	check("move_resumes_after_mid_action_autosave", moved_restored and same_snapshot(loaded.snapshot(), model.snapshot()), {"loaded": moved_restored, "difference": snapshot_differences(loaded.snapshot(), model.snapshot())})

func _test_endings() -> void:
	var model := fresh()
	model.act("retreat")
	check("retreat_at_trailhead_finishes_normally", model.state.result == "retreated")
	model = fresh()
	model.state.stamina = 0.0
	model._after_hour()
	check("zero_stamina_causes_rescue", model.state.result == "rescue")
	model = fresh()
	model.state.temperature = 0.0
	model._after_hour()
	check("zero_temperature_causes_rescue", model.state.result == "rescue")
	model = fresh()
	model.state.node = 1
	model.state.time = 48
	model._after_hour()
	check("deadline_causes_lost", model.state.result == "lost" and model.state.cause == "cause_deadline")
	model = fresh()
	model.state.severe_hours = 48
	model._after_hour()
	check("persistent_severe_sickness_causes_lost", model.state.result == "lost" and model.state.cause == "cause_sickness")
	model = fresh()
	model.act("rescue")
	check("voluntary_rescue_finishes", model.state.result == "rescue")

func _test_autoplay() -> void:
	var chosen_proof := false
	var observed := {}
	var injuries := {"log_minor":0,"log_major":0}
	var timing: Array = []
	for mountain_id in ["fuji", "hotaka", "k2"]:
		for mode in ["real", "light", "off"]:
			var counts := {}
			var summits := 0
			var standard_returns := 0
			for policy in ["standard", "retreat", "reckless", "wait"]:
				for seed_value in range(30):
					var model := fresh(mode, seed_value, false, mountain_id)
					var outcome: Dictionary = Autoplayer.play(model, 400, policy)
					var result: String = str(outcome.get("result", "ERROR"))
					counts[result] = int(counts.get(result, 0)) + 1
					observed[result] = int(observed.get(result, 0)) + 1
					if model.state.summit_time >= 0:
						summits += 1
					for entry in model.state.logs:
						if injuries.has(entry.get("key", "")):
							injuries[entry.key] += 1
					if result == "returned" and mountain_id == "fuji" and policy == "standard":
						timing.append({"mode":mode,"seed":seed_value,"game_hours":int(model.state.time)-int(db.rules.clock.start_hour),"action_count":outcome.actions.size(),"summit_time":model.state.summit_time})
						if mode == "light" and not chosen_proof:
							chosen_proof = true
							var file := FileAccess.open(report_dir.path_join("summit-proof.json"), FileAccess.WRITE)
							file.store_string(JSON.stringify(outcome.summit_snapshot, "\t"))
							file.close()
							file = FileAccess.open(report_dir.path_join("return-proof.json"), FileAccess.WRITE)
							file.store_string(JSON.stringify(model.snapshot(), "\t"))
							file.close()
					if result == "returned" and policy == "standard":
						standard_returns += 1
						if mountain_id == "k2" and standard_returns == 1:
							var file := FileAccess.open(report_dir.path_join("k2-" + mode + "-return-proof.json"), FileAccess.WRITE)
							file.store_string(JSON.stringify({"seed": seed_value, "mode": mode, "initial_inventory": db.default_inventory("k2"), "actions": outcome.actions, "snapshot": model.snapshot()}, "\t"))
							file.close()
					expeditions.append({"mountain":mountain_id,"mode":mode,"policy":policy,"seed":seed_value,"initial_inventory":db.default_inventory(mountain_id),"result":result,"cause":model.state.cause,"summit_time":model.state.summit_time,"time":outcome.get("time"),"highest":outcome.get("highest"),"actions":outcome.actions,"event_counts":model.state.event_counts})
					check("autoplay_" + mountain_id + "_" + mode + "_" + policy + "_" + str(seed_value) + "_terminates", outcome.get("phase", "") == "result", outcome.get("error", result))
			if mountain_id == "k2":
				check("autoplay_k2_" + mode + "_summit_reachable", summits > 0, {"summits":summits,"endings":counts})
				var target := {"real": 1, "light": 3, "off": 5}
				check("run3_autoplay_k2_" + mode + "_standard_return_target", standard_returns >= target[mode], {"returns": standard_returns, "target": target[mode], "seeds": 30})
			else:
				check("autoplay_" + mountain_id + "_" + mode + "_summit_and_return_reachable", counts.get("returned", 0) > 0, counts)
				var baseline := 28 if mountain_id == "fuji" else (22 if mode == "real" else 21)
				check("run3_autoplay_" + mountain_id + "_" + mode + "_standard_regression", absi(standard_returns - baseline) <= 10, {"returns": standard_returns, "baseline": baseline, "seeds": 30})
	check("autoplay_all_four_endings_observed", ["returned","retreated","rescue","lost"].all(func(result): return observed.get(result,0)>0), observed)
	check("autoplay_observed_minor_and_major_injuries", injuries.log_minor > 0 and injuries.log_major > 0, injuries)
	var file := FileAccess.open(report_dir.path_join("fuji-timing.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"policy":"standard public-action player; no real-time waits or human reading time measured","runs":timing,"observed_endings":observed,"injuries":injuries}, "\t"))
	file.close()

func _test_ui() -> void:
	var scene := load("res://scenes/main.tscn") as PackedScene
	var ui = scene.instantiate()
	root.add_child(ui)
	await process_frame
	await process_frame
	ui.storage.clear_expedition()
	ui.show_title()
	check("ui_title", ui.screen == "title" and ui.buttons.has("new"))
	ui.buttons.settings.pressed.emit()
	await process_frame
	check("ui_no_inactive_volume_control", ui.find_children("*","HSlider",true,false).is_empty())
	ui.buttons.mode_options.select(0)
	ui.buttons.mode_options.item_selected.emit(0)
	check("ui_mode_setting_persists", ui.storage.settings().mode == "real")
	ui.buttons.mode_options.select(2)
	ui.buttons.mode_options.item_selected.emit(2)
	check("ui_off_mode_setting", ui.storage.settings().mode == "off")
	ui.buttons.mode_options.select(1)
	ui.buttons.mode_options.item_selected.emit(1)
	check("ui_light_mode_setting", ui.storage.settings().mode == "light")
	ui.buttons.settings_close.pressed.emit()
	await process_frame
	ui.buttons.new.pressed.emit()
	check("ui_all_mountains_available", ui.screen == "mountains" and not ui.buttons.mountain_hotaka.disabled and not ui.buttons.mountain_k2.disabled)
	for id in ["hotaka", "k2"]:
		ui.buttons["mountain_" + id].pressed.emit()
		check("ui_" + id + "_preparation", ui.selected_mountain == id and ui.screen == "preparation" and not ui.buttons.depart.disabled)
		ui.storage.clear_expedition()
		ui.buttons.depart.pressed.emit()
		if ui.buttons.has("dialog_confirm"):
			ui.buttons.dialog_confirm.pressed.emit()
		check("ui_" + id + "_departure_and_save", ui.screen == "expedition" and ui.expedition.state.mountain_id == id and FileAccess.file_exists(ui.storage.save_path))
		var maps: Array = ui.find_children("*","Control",true,false).filter(func(node): return node.get_script() == preload("res://scripts/route_map.gd"))
		check("ui_" + id + "_background_switch", maps.size() == 1 and maps[0].background_id() == id)
		ui.storage.clear_expedition()
		ui.show_mountains()
	ui.buttons.mountain_fuji.pressed.emit()
	check("ui_preparation", ui.screen == "preparation" and not ui.buttons.depart.disabled)
	ui.buttons.minus_food.pressed.emit()
	check("ui_equipment_decrement", ui.inventory.food == 5 and ui.inventory.tent == 1)
	ui.buttons.plus_food.pressed.emit()
	ui.buttons.plus_oxygen.pressed.emit()
	ui.buttons.depart.pressed.emit()
	check("ui_overweight_requires_confirmation", ui.buttons.has("dialog_confirm") and ui.screen == "preparation")
	ui.show_preparation()
	ui.inventory.water = 10
	ui.inventory.oxygen = 2
	ui.show_preparation()
	check("ui_weight_limit_disables_departure", ui.buttons.depart.disabled)
	ui.buttons.reset_loadout.pressed.emit()
	ui.buttons.depart.pressed.emit()
	await process_frame
	await process_frame
	check("ui_main_has_six_actions_and_save", ui.screen == "expedition" and ui.buttons.has("move") and ui.buttons.has("rest") and ui.buttons.has("sleep") and ui.buttons.has("meal") and ui.buttons.has("oxygen") and ui.buttons.has("retreat") and FileAccess.file_exists(ui.storage.save_path))
	check("ui_unavailable_oxygen_explains_reason", ui.buttons.oxygen.disabled and not ui.buttons.oxygen.tooltip_text.is_empty())
	ui.buttons.rest.pressed.emit()
	ui.buttons.meal.pressed.emit()
	await process_frame
	check("ui_actions_advance_time", ui.expedition.state.time == 6)
	ui.buttons.back.pressed.emit()
	await process_frame
	ui.buttons.dialog_confirm.pressed.emit()
	await process_frame
	ui.buttons.continue.pressed.emit()
	await process_frame
	check("ui_title_continue_loads_checkpoint", ui.screen == "expedition" and ui.expedition.state.time == 4 and ui.expedition.state.mode == "light")
	ui.buttons.retreat.pressed.emit()
	await process_frame
	check("ui_retreat_requires_confirmation", ui.buttons.has("dialog_confirm") and ui.expedition.state.phase == "ascent")
	ui.buttons.dialog_confirm.pressed.emit()
	await process_frame
	check("ui_result_connected", ui.screen == "result" and ui.expedition.state.result == "retreated")
	ui.buttons.to_title.pressed.emit()
	await process_frame
	check("ui_result_returns_to_title_and_clears_save", ui.screen == "title" and not FileAccess.file_exists(ui.storage.save_path))
	ui.queue_free()
	await process_frame

func snapshot_differences(before: Dictionary, after: Dictionary) -> Dictionary:
	var differences := {}
	for key in before:
		if before[key] != after.get(key):
			differences[key] = {"before": before[key], "after": after.get(key), "before_type": typeof(before[key]), "after_type": typeof(after.get(key))}
	return differences

func same_snapshot(before: Dictionary, after: Dictionary) -> bool:
	# JSON has one numeric type; GDScript Dictionary equality distinguishes int
	# from float recursively. Compare both in the common, full-precision format.
	return JSON.parse_string(JSON.stringify(before, "", true, true)) == JSON.parse_string(JSON.stringify(after, "", true, true))
