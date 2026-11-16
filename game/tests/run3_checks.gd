extends RefCounted

const Expedition = preload("res://scripts/expedition.gd")
const Autoplayer = preload("res://tests/autoplayer.gd")

var suite: SceneTree
var db: RefCounted
const FLAT_SITES := {"fuji": 1, "hotaka": 2, "k2": 3}

func _init(test_suite: SceneTree) -> void:
	suite = test_suite
	db = suite.db

func check(name: String, passed: bool, detail: Variant = "") -> void:
	suite.check(name, passed, detail)

func run() -> void:
	check("run3_ground_cooling_is_shipped_data", db.rules.equipment_effects.ground_cooling == 2)
	for id in FLAT_SITES:
		var mountain: Dictionary = db.mountain(id)
		var sites: Array = mountain.nodes.filter(func(node): return node.flat and not node.camp)
		check("run3_" + id + "_one_noncamp_flat_site", sites.size() == 1 and sites[0].id == mountain.nodes[FLAT_SITES[id]].id)
		check("run3_" + id + "_flat_site_is_midroute", FLAT_SITES[id] > 0 and FLAT_SITES[id] < mountain.nodes.size() - 1)
		for weather in ["wind", "blizzard"]:
			var model: RefCounted = suite.fresh("real", 42, false, id)
			model.state.node = FLAT_SITES[id]
			model.state.time = 19
			model.state.stamina = 30.0
			model.state.timeline.fill(weather)
			var slept: bool = model.act("sleep")
			check("run3_" + id + "_stock_site_" + weather + "_damages_tent", slept and model.state.tent_damaged and model.state.event_counts.get("tent_damage") == 1)
			check("run3_" + id + "_damaged_tent_recovery_" + weather, model.state.stamina == 55, model.state.stamina)
		for kind in ["day", "camp", "no_tent"]:
			var model: RefCounted = suite.fresh("real", 42, false, id)
			model.state.node = 0 if kind == "camp" else FLAT_SITES[id]
			model.state.time = 4 if kind == "day" else 19
			model.state.timeline.fill("wind")
			if kind == "no_tent":
				model.state.inventory.tent = 0
			check("run3_" + id + "_tent_damage_excludes_" + kind, model.act("sleep") and not model.state.tent_damaged)
	_cooling()
	_tentless_resume()
	_route_lodging()

func _cooling() -> void:
	for mode in ["real", "light", "off"]:
		for tent in [0, 1]:
			for mat in [0, 1]:
				for action in ["rest", "sleep"]:
					var model: RefCounted = suite.fresh(mode)
					model.state.node = FLAT_SITES.fuji
					model.state.timeline.fill("wind")
					model.state.inventory.tent = tent
					model.state.inventory.mat = mat
					model.state.inventory.jacket = 0
					var food: int = model.state.inventory.food
					var acted: bool = model.act(action)
					var hours := 8 if action == "sleep" else 1
					# Independent expectations: weather 6, ground 2 outside;
					# a mat cancels ground and halves only unsheltered lodging.
					var loss := 0.0
					if tent == 0:
						loss = 8.0 if mat == 0 else (3.0 if action == "sleep" else 6.0)
					if mode == "light" and loss > 0:
						loss = maxf(1.0, floorf(loss * 0.6))
					if mode == "off":
						loss = 0.0
					var expected := 100.0 - hours * loss
					var label: String = "run3_" + mode + "_" + action + "_tent" + str(tent) + "_mat" + str(mat)
					check(label + "_public_cooling", acted and model.state.temperature == expected, {"temperature": model.state.temperature, "expected": expected})
					check(label + "_duration_food", model.state.time == 4 + hours and model.state.inventory.food == food - (1 if action == "sleep" else 0))
	# Clear weather with a jacket must still lose 2 to the ground outside;
	# neither clothing nor negative weather cooling cancels ground contact.
	for mat in [0, 1]:
		var model: RefCounted = suite.fresh()
		suite.clear_weather(model)
		model.state.inventory.tent = 0
		model.state.inventory.mat = mat
		model.act("rest")
		check("run3_clear_ground_loss_independent_of_jacket_mat" + str(mat), model.state.temperature == (98 if mat == 0 else 100))
		model.state.node = model.mountain.nodes.size() - 1
		check("run3_tentless_sleep_still_rejects_nonflat_mat" + str(mat), model.action_reason("sleep") == "reason_camp")
	var model: RefCounted = suite.fresh()
	suite.clear_weather(model)
	model.state.inventory.mat = 0
	model._hour("meal")
	check("run3_ground_loss_excludes_other_actions", model.state.temperature == 100)

func _tentless_resume() -> void:
	var model: RefCounted = suite.fresh()
	model.state.inventory.tent = 0
	model.state.inventory.jacket = 0
	model.state.node = FLAT_SITES.fuji
	model.state.timeline.fill("wind")
	model.state.time = 25
	var checkpoints: Array = []
	var capture := func(reason: String):
		if reason == "daily":
			checkpoints.append(model.snapshot())
	model.checkpoint.connect(capture)
	model.act("sleep")
	model.checkpoint.disconnect(capture)
	var store := preload("res://scripts/storage.gd").new(db)
	store.save_path = "user://run3-tentless.json"
	var loaded := Expedition.new(db)
	var valid: bool = checkpoints.size() == 1 and store.write_json(store.save_path, checkpoints[0])
	valid = valid and store.load_expedition(loaded)
	if valid:
		loaded.resume_pending()
	check("run3_tentless_sleep_file_save_resumes_exact_cooling", valid and suite.same_snapshot(model.snapshot(), loaded.snapshot()) and model.state.temperature == 76)

func _route_lodging() -> void:
	var evidence := {"policy": "standard approach; at the flat site rest until 19:00 and lodge once", "mode": "off", "seeds": "0..29 inclusive", "runs": [], "proofs": {}}
	for id in FLAT_SITES:
		var damage_count := 0
		var slept_count := 0
		for seed_value in range(30):
			var model: RefCounted = suite.fresh("off", seed_value, false, id)
			var actions: Array = []
			for step in range(400):
				if model.state.phase == "result":
					break
				var at_site: bool = model.state.node == FLAT_SITES[id] and model.state.edge.is_empty()
				var was_on: bool = model.state.oxygen_on
				var action := Autoplayer.next_action(model) if not at_site else ("sleep" if int(model.state.time) % 24 == 19 else "rest")
				if model.state.oxygen_on != was_on:
					actions.append("oxygen_on" if model.state.oxygen_on else "oxygen_off")
				if not model.act(action):
					check("run3_route_lodging_legal_action_" + id + "_" + str(seed_value), false, model.last_error)
					break
				actions.append(action)
				if at_site and action == "sleep":
					slept_count += 1
					if model.state.tent_damaged:
						damage_count += 1
						if not evidence.proofs.has(id):
							evidence.proofs[id] = {"seed": seed_value, "initial_inventory": db.default_inventory(id), "actions": actions, "snapshot": model.snapshot()}
					break
			evidence.runs.append({"mountain": id, "seed": seed_value, "actions": actions, "slept": actions.has("sleep") and model.state.node == FLAT_SITES[id], "damaged": model.state.tent_damaged, "phase": model.state.phase, "time": model.state.time})
		check("run3_" + id + "_ordinary_route_lodging_damages_tent", damage_count > 0, {"slept": slept_count, "damage": damage_count, "seeds": 30})
	var file := FileAccess.open(suite.report_dir.path_join("lodging-reachability.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(evidence, "\t"))
	file.close()
