extends RefCounted

var suite: SceneTree
var db: RefCounted

func _init(test_suite: SceneTree) -> void:
	suite = test_suite
	db = suite.db

func check(name: String, passed: bool, detail: Variant = "") -> void:
	suite.check(name, passed, detail)

func fixture(id: String = "fuji", seed_value: int = 42) -> RefCounted:
	return suite.fresh("real", seed_value, false, id)

func run() -> void:
	mountains()
	events()
	injuries()
	persistence()

func mountains() -> void:
	var expected := {
		"fuji": {"heights": [2305,2700,3100,3400,3776], "up": [2,2,2,2], "down": [1,1,1,1], "difficulty": ["medium","medium","high","high"], "days": 2},
		"hotaka": {"heights": [1500,1620,2300,2990,3190], "up": [2,3,3,2], "down": [2,2,2,2], "difficulty": ["low","medium","high","extreme"], "days": 3},
		"k2": {"heights": [5000,5650,6060,6400,7200,7900,8611], "up": [3,3,3,4,3,4], "down": [2,2,2,3,2,3], "difficulty": ["medium","high","high","extreme","extreme","extreme"], "days": 7}
	}
	var resources: Array = []
	for id in expected:
		var m: Dictionary = db.mountain(id)
		var e: Dictionary = expected[id]
		check(id + "_nodes_match_spec", m.nodes.map(func(n): return int(n.altitude)) == e.heights)
		check(id + "_up_times_match_spec", m.segments.map(func(s): return int(s.up_hours)) == e.up)
		check(id + "_down_times_match_spec", m.segments.map(func(s): return int(s.down_hours)) == e.down)
		check(id + "_difficulty_and_danger_match_spec", m.segments.map(func(s): return s.difficulty) == e.difficulty and m.segments.map(func(s): return s.danger) == e.difficulty)
		check(id + "_deadline_and_camps", m.days == e.days and m.nodes[0].camp and not m.nodes[-1].camp)
		check(id + "_background_exists", ResourceLoader.exists(m.background) and load(m.background) is Texture2D)
		resources.append(load(m.background).resource_path)
		check(id + "_default_kit_within_cap", db.weight(db.default_inventory(id)) <= db.rules.weight.maximum)
	var h: Dictionary = db.mountain("hotaka")
	var k: Dictionary = db.mountain("k2")
	check("hotaka_hazards_match_spec", h.segments.map(func(s): return s.hazard) == ["なし","増水","落石と雪渓","はしごと鎖場、滑落"])
	check("k2_hazards_match_spec", k.segments.map(func(s): return s.hazard) == ["クレバス","クレバスと落石","強風","急斜面と強風","低酸素と吹雪","ボトルネック、低酸素、吹雪"])
	check("backgrounds_are_distinct", resources[0] != resources[1] and resources[1] != resources[2])
	check("relative_weather_weights_match_spec", h.weather_weights.cloudy > db.mountain("fuji").weather_weights.cloudy and h.weather_weights.snow > db.mountain("fuji").weather_weights.snow and h.weather_weights.wind > db.mountain("fuji").weather_weights.wind and k.weather_weights.blizzard > k.weather_weights.clear and k.weather_weights.wind > k.weather_weights.clear)
	var model := fixture("k2")
	check("all_altitude_bands", [model.band_at(2499),model.band_at(2500),model.band_at(4000),model.band_at(5500),model.band_at(7000)] == [0,1,2,3,4])
	suite.clear_weather(model)
	model.state.node = 4
	model.state.acclimatization = 90.0
	model.state.sickness = 0.0
	model.act("sleep")
	check("b4_sleep_acclimatization_is_ten", model.state.acclimatization == 100 and model.state.sickness == 4, model.state.sickness)
	check("formal_title", ProjectSettings.get_setting("application/config/name") == "SUMMIT LOG" and db.text("title") == "SUMMIT LOG" and db.text("subtitle") == "登山シミュレーション")
	check("volume_setting_removed", not db.strings.has("settings_volume") and not preload("res://scripts/storage.gd").new(db).settings().has("volume"))

func events() -> void:
	var model := fixture()
	suite.clear_weather(model)
	model.state.sickness = 30.0
	model._body_events()
	check("headache_strictly_above_thirty", not model.state.event_counts.has("headache"))
	model.state.sickness = 31.0
	model._body_events()
	model._body_events()
	check("headache_first_turn_once", model.state.event_counts.get("headache") == 1)
	model.state.temperature = 20.0
	model._body_events()
	check("frostbite_strictly_below_twenty", not model.state.event_counts.has("frostbite"))
	model.state.temperature = 19.0
	model._body_events()
	model._body_events()
	check("frostbite_once_and_double_time", model.state.event_counts.get("frostbite") == 1 and model.movement_plan().hours == 4)
	model.state.temperature = 40.0
	check("frostbite_time_recovers_with_warmth", model.movement_plan().hours == 2)
	var protected := fixture()
	suite.clear_weather(protected)
	protected._hour("rest",0,true)
	check("sheltered_rest_with_mat_has_no_cooling", protected.state.temperature == 100)
	protected.state.inventory.mat = 0
	protected._hour("rest",0,true)
	check("sheltered_rest_without_mat_has_no_cooling", protected.state.temperature == 100)
	for mat in [0,1]:
		protected = fixture()
		protected.state.timeline.fill("wind")
		protected.state.inventory.jacket = 0
		protected.state.inventory.mat = mat
		protected._hour("sleep",0,false)
		check("mat_halves_unsheltered_weather_cooling_fixture_" + str(mat), protected.state.temperature == (92 if mat == 0 else 97))
	model.state.timeline.fill("blizzard")
	model.state.node = 3
	model.state.forecast.slots[0].weather = "clear"
	model._check_forecast_miss()
	model._check_forecast_miss()
	check("sudden_weather_guaranteed_but_not_duplicate", model.state.event_counts.get("sudden_weather") == 1)
	model = fixture("k2")
	model.state.timeline.fill("snow")
	model.state.time = 15
	check("avalanche_needs_two_completed_slots", not model.avalanche_active(0))
	model.state.time = 16
	check("avalanche_warning_before_move", model.risk().level in ["high","danger"] and model.risk().percent >= 7)
	var plan: Dictionary = model.movement_plan()
	model.state.edge = {"a":0,"b":1,"from":0,"fraction":0.5}
	model._movement_events(plan, "snow")
	check("avalanche_lasts_one_day", model.state.event_counts.get("avalanche") == 1 and model.state.avalanche_until["0"] == 40)
	model.state.timeline.fill("clear")
	model.state.time = 39
	check("avalanche_persists_after_snow", model.avalanche_active(0))
	model.state.time = 40
	check("avalanche_expires_exactly_at_24h", not model.avalanche_active(0))
	var rockfalls := 0
	var crevasses := 0
	var blizzard_crevasses := 0
	var rockfall_damage := true
	var crevasse_damage := true
	var rope_protection := true
	var cases := 4000
	for seed_value in range(cases):
		model = fixture("fuji", seed_value)
		plan = model.movement_plan()
		model.state.edge = {"a":0,"b":1,"from":0,"fraction":0.8}
		var blocked: bool = model._movement_events(plan, "clear")
		if model.state.event_counts.has("rockfall"):
			rockfalls += 1
			rockfall_damage = rockfall_damage and blocked and model.state.stamina == 92 and is_equal_approx(model.state.edge.fraction, 0.8)
		model = fixture("k2", seed_value)
		model.state.inventory.rope = 0
		plan = model.movement_plan()
		model.state.edge = {"a":0,"b":1,"from":0,"fraction":0.8}
		blocked = model._movement_events(plan, "clear")
		if model.state.event_counts.has("crevasse"):
			crevasses += 1
			crevasse_damage = crevasse_damage and blocked and model.state.stamina == 85 and is_equal_approx(model.state.edge.fraction, 0.4)
		model = fixture("k2", seed_value)
		plan = model.movement_plan()
		model.state.edge = {"a":0,"b":1,"from":0,"fraction":0.8}
		blocked = model._movement_events(plan, "blizzard")
		if model.state.event_counts.has("crevasse"):
			blizzard_crevasses += 1
			rope_protection = rope_protection and blocked and model.state.stamina == 100 and is_equal_approx(model.state.edge.fraction, 0.8)
	check("rockfall_ten_percent", absf(float(rockfalls)/cases - 0.1) < 0.025, {"hits":rockfalls,"samples":cases})
	check("rockfall_damage_and_hour_blocked", rockfall_damage and rockfalls > 0)
	check("crevasse_five_percent", absf(float(crevasses)/cases - 0.05) < 0.02, {"hits":crevasses,"samples":cases})
	check("crevasse_damage_and_half_progress", crevasse_damage and crevasses > 0)
	check("crevasse_blizzard_fifteen_percent", absf(float(blizzard_crevasses)/cases - 0.15) < 0.025, {"hits":blizzard_crevasses,"samples":cases})
	check("rope_prevents_crevasse_damage", rope_protection and blizzard_crevasses > 0)
	model.state.phase = "descent"
	model.state.edge = {"a":0,"b":1,"from":0,"fraction":0.8}
	model._rewind_progress(0.5)
	check("retreat_rewinds_against_actual_descent_direction", is_equal_approx(model.state.edge.fraction,0.9))
	model = fixture()
	plan = model.movement_plan()
	model.state.edge = {"a":0,"b":1,"from":0,"fraction":0.8}
	for i in range(100):
		model._movement_events(plan, "snow")
	check("snow_excludes_rockfall", not model.state.event_counts.has("rockfall"))
	for i in range(100):
		model._movement_events(plan, "clear")
	check("rockfall_global_limit_two", model.state.event_counts.get("rockfall") == 2)
	model = fixture()
	model.r = model.r.duplicate(true)
	model.r.events.rockfall_chance = 100
	model.mountain = model.mountain.duplicate(true)
	model.mountain.segments[0].danger = "low"
	suite.clear_weather(model)
	model.act("move")
	check("rockfall_stalls_only_affected_hours_then_move_continues", model.state.node == 1 and model.state.edge.is_empty() and model.state.time == 8 and model.state.stamina == 48)
	model = fixture()
	suite.clear_weather(model)
	model.state.node = 2
	model.state.stamina = 20.0
	model.act("rest")
	check("scenery_recorded_at_turn_end", model.state.event_history[-1].time == model.state.time)
	model.act("rest")
	check("scenery_once_per_day_extra_three", model.state.event_counts.get("scenery") == 1 and model.state.stamina == 39)
	model.state.time = 28
	model.act("rest")
	model.state.time = 52
	model.act("rest")
	check("scenery_global_limit_two", model.state.event_counts.get("scenery") == 2)
	model = fixture("hotaka")
	suite.clear_weather(model)
	model.state.node = 3
	model.state.phase = "descent"
	model.state.descent_hours = 6
	model._body_events()
	check("knee_not_at_six_hours", not model.state.knee_pain)
	var cost: float = model.movement_cost(model.mountain.segments[2], -1)
	model.state.descent_hours = 7
	model._body_events()
	check("knee_after_six_adds_three_before_modifiers", model.state.knee_pain and is_equal_approx(model.movement_cost(model.mountain.segments[2], -1) - cost, 3.0 * (1.0 + float(model.weight_penalties().stamina))))
	model.act("sleep")
	check("sleep_heals_knee", not model.state.knee_pain)
	# Run 3 makes the existing Karasawa node an ordinary non-camp flat site.
	model = fixture("hotaka")
	model.state.node = 2
	model.state.time = 19
	model.state.stamina = 30.0
	model.state.timeline.fill("wind")
	model.act("sleep")
	check("outside_camp_windy_night_damages_tent", model.state.tent_damaged and model.state.event_counts.get("tent_damage") == 1)
	check("damaged_tent_halves_sleep_stamina", model.state.stamina == 55, model.state.stamina)
	model.state.minor_injury = true
	model.act("first_aid")
	check("first_aid_does_not_repair_tent", model.state.tent_damaged)
	var spoiled := 0
	for seed_value in range(1000):
		model = fixture("k2", seed_value)
		model.state.time = 52
		var before: int = model.state.inventory.food
		model._after_hour()
		if model.state.inventory.food == before - 1:
			spoiled += 1
	check("spoilage_day_three_ten_percent", absf(float(spoiled)/1000.0 - 0.1) < 0.035, {"hits":spoiled,"samples":1000})
	model = fixture("k2")
	model.state.time = 28
	for i in range(100): model._after_hour()
	check("no_spoilage_before_day_three", not model.state.event_counts.has("spoilage"))

func injuries() -> void:
	var model := fixture()
	suite.clear_weather(model)
	var counts := {"slip":0,"minor":0,"major":0}
	for i in range(4000):
		model.state.edge = {"a":0,"b":1,"from":0,"fraction":0.8}
		model.state.stamina = 100.0
		model.state.major_injury = false
		model.state.minor_injury = false
		model._accident({"level":"low"})
		if model.state.major_injury:
			counts.major += 1
		elif model.state.minor_injury:
			counts.minor += 1
		else:
			counts.slip += 1
	check("accident_shares_50_35_15", absf(counts.slip/4000.0-0.5)<0.03 and absf(counts.minor/4000.0-0.35)<0.03 and absf(counts.major/4000.0-0.15)<0.03, counts)
	model.state.edge = {}
	model.state.node = 2
	model.state.stamina = 100.0
	model.state.minor_injury = true
	model.state.major_injury = false
	check("minor_injury_cost_multiplier", model.movement_cost(model.mountain.segments[2], 1) == 18)
	model.state.major_injury = true
	model.act("sleep")
	check("sleep_heals_minor_but_not_major", not model.state.minor_injury and model.state.major_injury)
	check("major_blocks_ascent", model.action_reason("move") == "reason_major")
	model.act("retreat")
	check("major_descent_takes_double_time", model.movement_plan().hours == 2)
	model.state.edge = {"a":1,"b":2,"from":2,"fraction":0.8}
	model._accident({"level":"danger"})
	check("repeat_danger_accident_causes_lost", model.state.result == "lost" and model.state.cause == "cause_repeat_accident")

func persistence() -> void:
	var store := preload("res://scripts/storage.gd").new(db)
	for id in ["fuji","hotaka","k2"]:
		var original := fixture(id)
		store.save_path = "user://run2-" + id + ".json"
		var restored := preload("res://scripts/expedition.gd").new(db)
		check(id + "_file_save_and_restore", store.save_expedition(original) and store.load_expedition(restored) and suite.same_snapshot(original.snapshot(),restored.snapshot()))
	store.persistent = false
	check("storage_unavailable_is_reported", not store.save_expedition(fixture()) and store.error == "save_web_unavailable")
	var model := fixture("k2")
	model.state.knee_pain = true
	model.state.descent_hours = 8
	model.state.tent_damaged = true
	model.state.avalanche_until["1"] = 30
	model._event("headache", "event_headache")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(model.snapshot(), "", true, true))
	var loaded := preload("res://scripts/expedition.gd").new(db)
	check("event_state_survives_json_round_trip", loaded.restore(saved) and suite.same_snapshot(model.snapshot(), loaded.snapshot()))
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../reports/run1/summit-proof.json"))
	check("run1_save_migrates", loaded.restore(old) and loaded.state.mountain_id == "fuji" and loaded.state.summit_time == old.summit_time and loaded.state.event_history.is_empty())
	saved.event_counts = {"rockfall": 3}
	check("malformed_event_save_rejected", not loaded.restore(saved))
