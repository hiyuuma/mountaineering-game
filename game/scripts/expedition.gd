extends RefCounted

signal checkpoint(reason: String)

var db: RefCounted
var r: Dictionary
var mountain: Dictionary
var state: Dictionary = {}
var rng := RandomNumberGenerator.new()
var last_error := ""
var _oxygen_this_hour := false

func event_defaults() -> Dictionary:
	return {"event_counts": {}, "event_history": [], "avalanche_until": {}, "tent_damaged": false, "descent_hours": 0, "knee_pain": false}

func _init(database: RefCounted) -> void:
	db = database
	r = db.rules

func start(id: String, inventory: Dictionary, mode: String, seed_value: int = -1) -> bool:
	mountain = db.mountain(id)
	if mountain.is_empty() or not db.valid_inventory(inventory) or db.weight(inventory) > r.weight.maximum or not r.modes.has(mode):
		return false
	if seed_value < 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	state = {
		"version": r.schema_version, "mountain_id": id, "phase": "ascent", "mode": mode,
		"time": r.clock.start_hour, "node": 0, "edge": {}, "inventory": inventory.duplicate(true),
		"stamina": r.status.stamina, "satiety": r.status.satiety, "temperature": r.status.temperature,
		"sickness": r.status.sickness, "acclimatization": r.status.acclimatization, "spo2": 0.0,
		"oxygen_left": float(inventory.oxygen) * r.altitude.oxygen_hours_per_bottle, "oxygen_on": false,
		"water_hours": float(inventory.water) * float(r.clock.hours_per_day) / float(r.survival.water_per_day),
		"minor_injury": false, "major_injury": false, "critical_turns": 0, "severe_hours": 0,
		"maximum_altitude": mountain.nodes[0].altitude, "summit_time": -1, "result": "", "cause": "",
		"danger_entries": 0, "was_danger": false, "high_sleeps": 0, "scenery_day": -1,
		"forecast_misses": [], "logs": [], "timeline": [], "forecast": {}, "retreat_weather": "", "pending_action": {}
	}
	state.merge(event_defaults())
	_generate_weather()
	state.spo2 = oxygen_value()
	_issue_forecast()
	log_message("log_depart", [mountain.name, db.text("mode_" + mode)])
	checkpoint.emit("departure")
	return true

func altitude() -> float:
	if state.edge.is_empty():
		return float(mountain.nodes[int(state.node)].altitude)
	var e: Dictionary = state.edge
	return lerpf(float(mountain.nodes[int(e.a)].altitude), float(mountain.nodes[int(e.b)].altitude), float(e.fraction))

func band_at(height: float) -> int:
	var found := 0
	for i in range(r.bands.size()):
		if height >= r.bands[i].min_altitude:
			found = i
	return found

func band() -> int:
	return band_at(altitude())

func day() -> int:
	return int(state.time / r.clock.hours_per_day) + 1

func clock_text(time: int = -1) -> String:
	var current := int(state.time) if time < 0 else time
	return db.text("clock", [int(current / r.clock.hours_per_day) + 1, current % int(r.clock.hours_per_day)])

func location_name() -> String:
	if state.edge.is_empty():
		return mountain.nodes[int(state.node)].name
	return db.text("location_edge", [mountain.nodes[int(state.edge.a)].name, mountain.nodes[int(state.edge.b)].name])

func _generate_weather() -> void:
	var hours: int = int(mountain.days * r.clock.hours_per_day)
	var count := ceili(float(hours) / float(r.clock.slot_hours)) + int(r.forecast.slots)
	var slots_per_day := int(r.clock.hours_per_day / r.clock.slot_hours)
	var tuning: Dictionary = r.prototype_tuning
	for i in range(count):
		var chosen := ""
		var roll := rng.randf()
		if i >= slots_per_day and roll < tuning.previous_day_repeat_probability:
			chosen = state.timeline[i - slots_per_day]
		elif i > 0 and roll < tuning.previous_day_repeat_probability + tuning.previous_slot_repeat_probability:
			chosen = state.timeline[i - 1]
		else:
			var total := 0.0
			for value in mountain.weather_weights.values():
				total += float(value)
			var draw := rng.randf() * total
			for key in mountain.weather_weights:
				draw -= float(mountain.weather_weights[key])
				if draw <= 0:
					chosen = key
					break
		state.timeline.append(chosen if not chosen.is_empty() else "clear")

func slot_index(time: int) -> int:
	return maxi(0, int((time - int(r.clock.start_hour)) / int(r.clock.slot_hours)))

func weather_at(time: int, height: float) -> String:
	var index := mini(slot_index(time), state.timeline.size() - 1)
	var actual := str(state.timeline[index])
	if actual == "blizzard" and height < float(mountain.get("blizzard_min_altitude", 0)):
		actual = "wind"
	if actual == "thunder" and band_at(height) > int(r.weather.thunder.max_band):
		actual = "snow"
	return actual

func weather() -> String:
	return weather_at(int(state.time), altitude())

func forecast_accuracy(at_band: int = -1, at_day: int = -1) -> int:
	var b := band() if at_band < 0 else at_band
	var d := day() if at_day < 0 else at_day
	var value: int = int(r.forecast.base_accuracy) - int(r.bands[b].forecast_penalty)
	if d >= r.forecast.late_from_day:
		value -= int(r.forecast.late_penalty)
	return maxi(int(r.forecast.minimum_accuracy), value)

func _issue_forecast() -> void:
	var issued: int = int(state.time)
	var accuracy := forecast_accuracy()
	var slots: Array = []
	for offset in range(int(r.forecast.slots)):
		var start_time := issued + offset * int(r.clock.slot_hours)
		var actual := weather_at(start_time, altitude())
		var predicted := actual
		if rng.randf() * 100.0 >= accuracy:
			var severity := int(r.weather[actual].severity)
			var neighbors: Array = []
			for key in r.forecast.severity_order:
				if absi(int(r.weather[key].severity) - severity) == 1:
					neighbors.append(key)
			predicted = neighbors[rng.randi_range(0, neighbors.size() - 1)]
		slots.append({"start": start_time, "end": start_time + int(r.clock.slot_hours), "weather": predicted})
	state.forecast = {"issued_at": issued, "accuracy": accuracy, "slots": slots}

func camp_available() -> bool:
	return state.edge.is_empty() and bool(mountain.nodes[int(state.node)].get("flat", false))

func oxygen_value(active: bool = false) -> float:
	var result := float(r.bands[band()].spo2) + float(state.acclimatization) / float(r.altitude.acclimatization_divisor)
	if active or (state.oxygen_on and state.oxygen_left > 0):
		result += float(r.altitude.oxygen_bonus)
	return clampf(result, r.status.spo2_min, r.status.spo2_max)

func total_weight() -> float:
	return db.weight(state.inventory)

func weight_penalties(inventory: Dictionary = {}) -> Dictionary:
	var weight: float = total_weight() if inventory.is_empty() else db.weight(inventory)
	var excess := maxf(0.0, weight - float(r.weight.recommended))
	return {"weight": weight, "excess": excess, "stamina": minf(float(r.weight.stamina_maximum), excess * float(r.weight.stamina_per_kg)), "risk": minf(float(r.weight.risk_maximum), excess * float(r.weight.risk_per_kg))}

func movement_plan() -> Dictionary:
	var from := int(state.node)
	var target := from + (1 if state.phase == "ascent" else -1)
	var fraction := 1.0
	var direction := 1 if state.phase == "ascent" else -1
	var segment_index := mini(from, target)
	if not state.edge.is_empty():
		segment_index = int(state.edge.a)
		target = int(state.edge.a) if state.phase == "descent" or state.major_injury else int(state.edge.from)
		direction = -1 if target == int(state.edge.a) else 1
		fraction = float(state.edge.fraction) if direction < 0 else 1.0 - float(state.edge.fraction)
	if target < 0 or target >= mountain.nodes.size():
		return {}
	var segment: Dictionary = mountain.segments[segment_index]
	var duration := float(segment.up_hours if direction > 0 else segment.down_hours) * fraction
	if state.temperature < r.survival.cold_threshold:
		duration *= float(r.actions.cold_time_multiplier)
	if state.major_injury:
		duration *= float(r.injury.major_time_multiplier)
	return {"target": target, "direction": direction, "segment_index": segment_index, "segment": segment, "hours": maxi(1, ceili(duration)), "fraction": fraction}

func action_reason(action: String) -> String:
	if state.is_empty() or state.phase == "result":
		return "reason_ended"
	if not state.edge.is_empty() and action not in ["move", "rest", "meal", "snack", "retreat", "rescue"]:
		return "reason_midroute"
	match action:
		"move":
			var plan := movement_plan()
			if plan.is_empty():
				return "reason_no_route"
			if plan.direction > 0:
				if state.major_injury:
					return "reason_major"
				if state.sickness >= r.altitude.severe:
					return "reason_severe"
				if state.stamina < r.actions.low_stamina_move and plan.segment.difficulty in ["high", "extreme"]:
					return "reason_fatigued"
		"sleep":
			if not camp_available():
				return "reason_camp"
			if state.inventory.food <= 0:
				return "reason_food"
		"meal":
			if state.inventory.food <= 0:
				return "reason_food"
		"snack":
			if state.inventory.snack <= 0:
				return "reason_snack"
		"oxygen":
			if state.oxygen_left <= 0:
				return "reason_oxygen"
		"retreat":
			if state.phase == "descent":
				return "reason_descending"
		"first_aid":
			if not state.minor_injury:
				return "reason_no_minor"
			if state.inventory.first_aid <= 0:
				return "reason_first_aid"
		"rescue":
			if state.inventory.radio <= 0 and not (state.edge.is_empty() and mountain.nodes[int(state.node)].camp):
				return "reason_radio"
	return ""

func risk(plan: Dictionary = {}) -> Dictionary:
	if plan.is_empty():
		plan = movement_plan()
	if plan.is_empty():
		return {"percent": 0.0, "level": "low", "factors": [], "hazard": ""}
	var factors: Array = []
	factors.append({"key": "risk_terrain", "value": float(r.risk.terrain[plan.segment.danger])})
	var fatigue := 0.0
	if state.stamina < r.risk.fatigue_below:
		fatigue += float(r.risk.fatigue)
	if state.stamina < r.risk.exhausted_below:
		fatigue += float(r.risk.exhausted_extra)
	factors.append({"key": "risk_fatigue", "value": fatigue})
	factors.append({"key": "risk_weather", "value": float(r.weather[weather()].risk)})
	factors.append({"key": "risk_weight", "value": weight_penalties().risk})
	factors.append({"key": "risk_descent", "value": float(r.risk.descent) if state.phase == "descent" else 0.0})
	factors.append({"key": "risk_sickness", "value": float(r.risk.sickness) if state.sickness >= r.altitude.moderate else 0.0})
	var hour := int(state.time) % int(r.clock.hours_per_day)
	var night: bool = hour >= r.clock.night_start or hour < r.clock.night_end
	if night and state.inventory.headlamp <= 0:
		factors.append({"key": "risk_night", "value": float(r.risk.night)})
	if weather() in ["snow", "blizzard"] and state.inventory.crampons > 0:
		factors.append({"key": "risk_crampons", "value": -float(r.equipment_effects.crampons_risk)})
	if plan.segment.difficulty == "extreme" and state.inventory.rope > 0:
		factors.append({"key": "risk_rope", "value": -float(r.equipment_effects.rope_risk)})
	var percent := 0.0
	for factor in factors:
		percent += float(factor.value)
	percent = maxf(0.0, percent)
	if avalanche_active(int(plan.segment_index)):
		var addition := maxf(0.0, float(r.events.avalanche_minimum_risk) - percent)
		factors.append({"key": "risk_avalanche", "value": addition})
		percent += addition
	var level := "danger"
	if percent <= r.risk.low_max:
		level = "low"
	elif percent <= r.risk.medium_max:
		level = "medium"
	elif percent <= r.risk.high_max:
		level = "high"
	return {"percent": percent, "level": level, "factors": factors, "hazard": plan.segment.hazard}

func movement_cost(segment: Dictionary, direction: int) -> float:
	var cost := float(r.movement.stamina[segment.difficulty]) + float(r.bands[band()].move_extra) + float(r.weather[weather()].stamina)
	if direction < 0:
		cost = maxf(float(r.movement.minimum_cost), cost - float(r.movement.descent_discount))
		if state.knee_pain:
			cost += float(r.events.knee_stamina)
	cost *= 1.0 + float(weight_penalties().stamina)
	if state.sickness >= r.altitude.moderate:
		cost *= float(r.altitude.moderate_move_multiplier)
	elif state.sickness >= r.altitude.mild:
		cost *= float(r.altitude.mild_move_multiplier)
	if state.minor_injury:
		cost *= float(r.injury.minor_move_multiplier)
	if state.oxygen_on and state.oxygen_left > 0:
		cost *= float(r.altitude.oxygen_move_multiplier)
	return cost

func _loss(amount: float) -> float:
	var factor := float(r.modes[state.mode].loss)
	if factor == 0.0 or amount <= 0:
		return 0.0
	return maxf(float(r.survival.light_min_loss), floorf(amount * factor)) if state.mode == "light" else amount * factor

func _recover(key: String, amount: float) -> void:
	if state.mode == "off" and key in ["satiety", "temperature"]:
		return
	state[key] = minf(float(r.status.max), float(state[key]) + amount * float(r.modes[state.mode].recovery))

func _check_forecast_miss(at_time: int = -1, actual: String = "") -> void:
	if at_time < 0:
		at_time = int(state.time)
	if actual.is_empty():
		actual = weather()
	for slot in state.forecast.get("slots", []):
		if at_time >= slot.start and at_time < slot.end:
			var signature := str(slot.start) + ":" + actual
			if slot.weather != actual and signature not in state.forecast_misses:
				state.forecast_misses.append(signature)
				log_message("log_forecast_miss", [db.text("weather_" + slot.weather), db.text("weather_" + actual)])
			if absi(int(r.weather[slot.weather].severity) - int(r.weather[actual].severity)) >= int(r.events.sudden_weather_severity_gap) and _event_allowed("sudden_weather"):
				if not state.event_history.any(func(event): return event.id == "sudden_weather" and event.get("forecast_start", -1) == slot.start):
					_event("sudden_weather", "event_sudden_weather", [db.text("weather_" + slot.weather), db.text("weather_" + actual)], {"forecast_start": slot.start})

func _event_allowed(id: String) -> bool:
	return int(state.event_counts.get(id, 0)) < int(r.events.maximum_per_expedition)

func _event(id: String, key: String, args: Array = [], details: Dictionary = {}) -> void:
	state.event_counts[id] = int(state.event_counts.get(id, 0)) + 1
	var entry := {"id": id, "time": int(state.time), "text": db.text(key, args)}
	entry.merge(details)
	state.event_history.append(entry)
	log_message(key, args)

func _snow_slots_completed() -> bool:
	var slot := slot_index(int(state.time))
	var needed := int(r.events.avalanche_snow_slots)
	if slot < needed:
		return false
	for offset in range(1, needed + 1):
		var at_time := int(r.clock.start_hour) + (slot - offset) * int(r.clock.slot_hours)
		if weather_at(at_time, altitude()) not in ["snow", "blizzard"]:
			return false
	return true

func avalanche_active(segment_index: int) -> bool:
	return float(state.avalanche_until.get(str(segment_index), -1)) > float(state.time) or (_event_allowed("avalanche") and _snow_slots_completed())

func _movement_events(plan: Dictionary, actual_weather: String) -> bool:
	var index := str(int(plan.segment_index))
	if float(state.avalanche_until.get(index, -1)) <= float(state.time) and _event_allowed("avalanche") and _snow_slots_completed():
		state.avalanche_until[index] = int(state.time) + int(r.events.avalanche_duration_hours)
		_event("avalanche", "event_avalanche", [], {"segment": int(plan.segment_index), "until": state.avalanche_until[index]})
	var blocked := false
	if "落石" in str(plan.segment.hazard) and actual_weather != "snow" and _event_allowed("rockfall"):
		if rng.randf() * 100.0 < float(r.events.rockfall_chance):
			state.stamina -= float(r.events.rockfall_damage)
			_event("rockfall", "event_rockfall")
			blocked = true
	if "クレバス" in str(plan.segment.hazard) and _event_allowed("crevasse"):
		var chance := float(r.events.crevasse_blizzard_chance if actual_weather == "blizzard" else r.events.crevasse_chance)
		if rng.randf() * 100.0 < chance:
			if state.inventory.rope > 0:
				_event("crevasse", "event_crevasse_rope")
			else:
				state.stamina -= float(r.events.crevasse_damage)
				_rewind_progress(float(r.events.crevasse_progress_multiplier))
				_event("crevasse", "event_crevasse")
			blocked = true
	return blocked

func _rewind_progress(remaining: float) -> void:
	var fallback := -1 if state.phase == "descent" or state.edge.from == state.edge.b else 1
	var direction := int(state.pending_action.get("plan", {}).get("direction", fallback))
	if direction > 0:
		state.edge.fraction = float(state.edge.fraction) * remaining
	else:
		state.edge.fraction = 1.0 - (1.0 - float(state.edge.fraction)) * remaining

func _body_events() -> void:
	if state.sickness > r.events.headache_above and not state.event_counts.has("headache"):
		_event("headache", "event_headache")
	if state.temperature < r.survival.frostbite_threshold and not state.event_counts.has("frostbite"):
		_event("frostbite", "event_frostbite")
	if state.phase == "descent" and state.descent_hours > r.events.knee_after_descent_hours and not state.knee_pain and _event_allowed("knee"):
		state.knee_pain = true
		_event("knee", "event_knee")

func _hour(kind: String, cost: float = 0.0, shelter: bool = false) -> void:
	var at_time := int(state.time)
	var actual := weather()
	_oxygen_this_hour = state.oxygen_on and state.oxygen_left > 0
	state.spo2 = oxygen_value(_oxygen_this_hour)
	if _oxygen_this_hour:
		state.oxygen_left = maxf(0.0, float(state.oxygen_left) - 1.0)
		state.inventory.oxygen = ceili(float(state.oxygen_left) / float(r.altitude.oxygen_hours_per_bottle))
		state.sickness = maxf(0.0, float(state.sickness) - float(r.altitude.oxygen_sickness_recovery))
		if state.oxygen_left <= 0:
			state.oxygen_on = false
			log_message("log_oxygen_empty")
	var hours_into_day := posmod(int(state.time) - int(r.clock.start_hour), int(r.clock.hours_per_day))
	var hydrated: bool = state.water_hours >= float(int(r.clock.hours_per_day) - hours_into_day)
	# Store whole hourly rations, then derive liters. Repeated subtraction of
	# 1/24 L drifts across JSON parsing and interrupted overnight saves.
	state.water_hours = maxf(0.0, float(state.water_hours) - 1.0)
	state.inventory.water = float(state.water_hours) * float(r.survival.water_per_day) / float(r.clock.hours_per_day)
	var hunger := float(r.bands[band()].hunger)
	if not hydrated:
		hunger *= float(r.survival.water_shortage_multiplier)
	state.satiety = maxf(0.0, float(state.satiety) - _loss(hunger))
	var weather_data: Dictionary = r.weather[weather()]
	var cooling := -float(weather_data.temperature)
	if weather() == "clear" and band() >= weather_data.high_band:
		cooling = -float(weather_data.high_temperature)
	if state.inventory.jacket > 0:
		cooling -= float(r.equipment_effects.jacket_warmth)
	if state.inventory.rainwear > 0 and weather() in ["snow", "thunder"]:
		cooling -= float(r.equipment_effects.rainwear_warmth)
	if shelter:
		cooling = 0.0
	else:
		# Clothing offsets weather loss, not contact with the ground. Ground
		# cooling applies only outside a tent, during rest or lodging.
		cooling = maxf(0.0, cooling)
	if not shelter and kind in ["rest", "sleep"]:
		if state.inventory.mat <= 0:
			cooling += float(r.equipment_effects.get("ground_cooling", 0.0))
		elif kind == "sleep" and not shelter:
			cooling *= float(r.equipment_effects.mat_unsheltered_multiplier)
	state.temperature = maxf(0.0, float(state.temperature) - _loss(maxf(0.0, cooling)))
	state.stamina = maxf(0.0, float(state.stamina) - cost)
	if state.satiety <= 0:
		state.stamina -= float(r.survival.starvation_stamina)
	if state.temperature < r.survival.cold_threshold:
		state.stamina -= float(r.survival.cold_stamina)
	var sick_delta := 0.0
	for threshold in r.altitude.sickness_increase:
		if state.spo2 < threshold.below:
			sick_delta = float(threshold.amount)
			break
	if state.spo2 >= r.altitude.sickness_recover_spo2:
		sick_delta = -float(r.altitude.sickness_recovery)
	state.sickness = clampf(float(state.sickness) + sick_delta, r.status.min, r.status.max)
	state.critical_turns = int(state.critical_turns) + 1 if state.spo2 <= r.altitude.critical_spo2 else 0
	if state.critical_turns >= r.altitude.critical_turns:
		state.sickness = maxf(float(state.sickness), float(r.altitude.severe))
	state.severe_hours = int(state.severe_hours) + 1 if state.sickness >= r.altitude.severe else 0
	state.time = int(state.time) + 1
	log_message("log_hour_" + kind)
	_check_forecast_miss(at_time, actual)
	if kind == "move" and state.phase == "descent":
		state.descent_hours = int(state.descent_hours) + 1
	_body_events()

func _after_hour() -> void:
	state.maximum_altitude = maxf(float(state.maximum_altitude), altitude())
	state.stamina = clampf(float(state.stamina), r.status.min, r.status.max)
	state.spo2 = oxygen_value(_oxygen_this_hour)
	var danger: bool = state.stamina < r.risk.fatigue_below or state.temperature < r.survival.cold_threshold or state.sickness >= r.altitude.moderate
	if danger and not state.was_danger:
		state.danger_entries = int(state.danger_entries) + 1
	state.was_danger = danger
	if state.phase == "result":
		return
	if state.stamina <= r.status.min:
		finish("rescue", "cause_stamina")
	elif state.temperature <= r.status.min:
		finish("rescue", "cause_cold")
	elif state.severe_hours >= r.altitude.severe_limit_hours:
		finish("lost", "cause_sickness")
	elif state.time >= mountain.days * r.clock.hours_per_day:
		finish("lost", "cause_deadline")
	if state.phase == "result":
		return
	var hour := int(state.time) % int(r.clock.hours_per_day)
	if hour in r.clock.forecast_issue_hours:
		_issue_forecast()
		log_message("log_forecast_issue")
	if hour == int(r.clock.start_hour):
		if day() >= r.events.spoilage_from_day and state.inventory.food > 0 and _event_allowed("spoilage") and rng.randf() * 100.0 < float(r.events.spoilage_chance):
			state.inventory.food = maxi(0, int(state.inventory.food) - int(r.events.spoilage_food))
			_event("spoilage", "event_spoilage")
		checkpoint.emit("daily")

func act(action: String) -> bool:
	last_error = action_reason(action)
	if not last_error.is_empty():
		return false
	match action:
		"move":
			_move()
		"rest":
			var sheltered: bool = camp_available() and state.inventory.tent > 0
			var clear_scenery: bool = weather() == "clear" and altitude() >= r.actions.scenery_altitude
			var recovery := float(r.actions.rest_stamina)
			if state.sickness >= r.altitude.moderate:
				recovery *= float(r.altitude.moderate_rest_multiplier)
			_recover("stamina", recovery)
			if camp_available():
				_recover("temperature", float(r.actions.rest_warmth))
			for i in range(int(r.actions.rest_hours)):
				_hour("rest", 0.0, sheltered)
				if clear_scenery and state.scenery_day != day() and _event_allowed("scenery"):
					_recover("stamina", float(r.actions.scenery_stamina))
					state.scenery_day = day()
					_event("scenery", "log_scenery")
				_after_hour()
		"sleep":
			state.inventory.food -= 1
			state.pending_action = {"id": "sleep", "remaining": int(r.actions.sleep_hours)}
			_continue_sleep()
		"meal":
			state.inventory.food -= 1
			var nourishment := float(r.actions.meal_satiety)
			if state.inventory.stove > 0:
				nourishment += float(r.equipment_effects.stove_satiety)
			_recover("satiety", nourishment)
			_recover("stamina", float(r.actions.meal_stamina))
			for i in range(int(r.actions.meal_hours)):
				_hour("meal")
				_after_hour()
		"snack":
			state.inventory.snack -= 1
			_recover("satiety", float(r.actions.snack_satiety))
			log_message("log_snack")
		"oxygen":
			state.oxygen_on = true
			for i in range(int(r.actions.oxygen_action_hours)):
				_hour("oxygen")
				_after_hour()
		"retreat":
			state.phase = "descent"
			state.retreat_weather = weather()
			log_message("log_retreat")
			if state.node == 0 and state.edge.is_empty():
				finish("retreated", "cause_returned")
		"first_aid":
			state.inventory.first_aid -= 1
			state.minor_injury = false
			log_message("log_first_aid")
		"rescue":
			finish("rescue", "cause_requested")
		_:
			return false
	return true

func toggle_oxygen() -> bool:
	if state.phase == "result" or (not state.edge.is_empty()):
		return false
	if not state.oxygen_on and state.oxygen_left <= 0:
		return false
	state.oxygen_on = not state.oxygen_on
	state.spo2 = oxygen_value()
	log_message("log_oxygen_on" if state.oxygen_on else "log_oxygen_off")
	return true

func _move() -> void:
	var plan := movement_plan()
	if state.edge.is_empty():
		var a := int(plan.segment_index)
		state.edge = {"a": a, "b": a + 1, "from": int(state.node), "fraction": 0.0 if plan.direction > 0 else 1.0}
	state.pending_action = {"id": "move", "remaining": int(plan.hours), "plan": plan, "delta": float(plan.fraction) / float(plan.hours) * float(plan.direction)}
	_continue_move()

func resume_pending() -> void:
	if state.phase == "result" or state.pending_action.is_empty():
		return
	if state.pending_action.id == "move":
		_continue_move()
	elif state.pending_action.id == "sleep":
		_continue_sleep()

func _continue_sleep() -> void:
	while int(state.pending_action.get("remaining", 0)) > 0 and state.phase != "result":
		var hour := int(state.time) % int(r.clock.hours_per_day)
		var outside_camp: bool = not bool(mountain.nodes[int(state.node)].camp)
		var night: bool = hour >= r.clock.night_start or hour < r.clock.night_end
		var windy_night: bool = outside_camp and night and weather() in ["wind", "blizzard"]
		var sheltered: bool = state.inventory.tent > 0
		_hour("sleep", 0.0, sheltered)
		if sheltered and windy_night and not state.tent_damaged and _event_allowed("tent_damage"):
			state.tent_damaged = true
			_event("tent_damage", "event_tent_damage")
		state.pending_action.remaining = int(state.pending_action.remaining) - 1
		if state.pending_action.remaining == 0 and state.stamina > r.status.min and state.temperature > r.status.min:
			var recovery := float(r.actions.sleep_stamina)
			if state.inventory.sleeping_bag > 0:
				recovery += float(r.equipment_effects.sleeping_bag_stamina)
			else:
				recovery *= float(r.equipment_effects.no_sleeping_bag_multiplier)
			if state.tent_damaged:
				recovery *= float(r.events.damaged_tent_recovery_multiplier)
			_recover("stamina", recovery)
			_recover("satiety", float(r.actions.sleep_satiety))
			state.sickness = maxf(0.0, float(state.sickness) - float(r.actions.sleep_sickness))
			state.minor_injury = false
			state.knee_pain = false
			if altitude() >= r.actions.sleep_acclimatization_altitude:
				var gain: float = float(r.actions.sleep_acclimatization_b4) if band() == r.bands.size() - 1 else float(r.actions.sleep_acclimatization)
				state.acclimatization = minf(float(r.status.max), float(state.acclimatization) + gain)
				state.high_sleeps = int(state.high_sleeps) + 1
			state.spo2 = oxygen_value()
			log_message("log_sleep_complete")
			state.pending_action = {}
		_after_hour()

func _continue_move() -> void:
	var plan: Dictionary = state.pending_action.plan
	var delta := float(state.pending_action.delta)
	while int(state.pending_action.get("remaining", 0)) > 0 and state.phase != "result":
		var risk_before := risk(plan)
		var cost := movement_cost(plan.segment, int(plan.direction))
		var actual_weather := weather()
		_hour("move", cost)
		var event_blocked := _movement_events(plan, actual_weather)
		var accident: bool = rng.randf() * 100.0 < float(risk_before.percent)
		if accident:
			_accident(risk_before)
		elif not event_blocked:
			state.edge.fraction = clampf(float(state.edge.fraction) + delta, 0.0, 1.0)
		if event_blocked and not accident:
			# A terrain event stalls this hour; the next hour continues the
			# selected move. A crevasse rewind also restores the lost travel.
			var target_fraction := 1.0 if plan.direction > 0 else 0.0
			state.pending_action.remaining = maxi(1, ceili(absf(target_fraction - float(state.edge.fraction)) / absf(delta)))
		else:
			state.pending_action.remaining = int(state.pending_action.remaining) - 1
		var reached: bool = not accident and not event_blocked and (state.pending_action.remaining == 0)
		# Incapacitation keeps an edge position, even on the final hour of a move.
		if state.stamina <= 0 or state.temperature <= 0:
			reached = false
		if reached:
			state.node = int(plan.target)
			state.edge = {}
			state.pending_action = {}
			state.spo2 = oxygen_value(_oxygen_this_hour)
			log_message("log_arrived", [location_name()])
			if state.node == mountain.nodes.size() - 1 and state.phase == "ascent":
				state.maximum_altitude = altitude()
				state.summit_time = int(state.time)
				state.phase = "descent"
				log_message("log_summit")
				checkpoint.emit("summit")
			elif state.node == 0 and state.phase == "descent":
				finish("returned" if state.summit_time >= 0 else "retreated", "cause_returned")
		if accident or state.stamina <= 0 or state.temperature <= 0:
			state.pending_action = {}
		_after_hour()
		if accident or state.phase == "result":
			break

func _accident(risk_before: Dictionary) -> void:
	if state.major_injury and risk_before.level == "danger":
		finish("lost", "cause_repeat_accident")
		return
	var roll := rng.randf() * 100.0
	if roll < r.injury.slip_share:
		var factor := float(r.injury.axe_multiplier) if state.inventory.ice_axe > 0 else 1.0
		state.stamina -= float(r.injury.slip_damage) * factor
		var loss := (1.0 - float(r.injury.slip_progress_multiplier)) * factor
		_rewind_progress(1.0 - loss)
		log_message("log_slip")
	elif roll < r.injury.slip_share + r.injury.minor_share:
		state.stamina -= float(r.injury.minor_damage)
		state.minor_injury = true
		log_message("log_minor")
	else:
		state.stamina -= float(r.injury.major_damage)
		state.major_injury = true
		log_message("log_major")

func finish(result: String, cause: String) -> void:
	state.phase = "result"
	state.result = result
	state.cause = cause
	log_message("log_result", [db.text("result_" + result), db.text(cause)])

func log_message(key: String, args: Array = []) -> void:
	state.logs.append({"time": int(state.time), "key": key, "text": db.text(key, args)})

func snapshot() -> Dictionary:
	var copy: Dictionary = state.duplicate(true)
	copy.rng_seed = str(rng.seed)
	copy.rng_state = str(rng.state)
	return copy

func restore(saved: Dictionary) -> bool:
	# Run 1 used the same JSON schema. Add optional event state on a private copy.
	saved = saved.duplicate(true)
	for key in event_defaults():
		if not saved.has(key):
			saved[key] = event_defaults()[key]
	if not validate_snapshot(saved):
		last_error = "save_invalid"
		return false
	mountain = db.mountain(str(saved.mountain_id))
	state = saved.duplicate(true)
	state.inventory.water = float(state.water_hours) * float(r.survival.water_per_day) / float(r.clock.hours_per_day)
	# JSON numbers are floats in Godot. Normalize timestamps nested inside arrays
	# so a saved log/forecast has the same types as a freshly generated one.
	for entry in state.logs:
		entry.time = int(entry.time)
	state.forecast.issued_at = int(state.forecast.issued_at)
	state.forecast.accuracy = int(state.forecast.accuracy)
	for slot in state.forecast.slots:
		slot.start = int(slot.start)
		slot.end = int(slot.end)
	if not state.edge.is_empty():
		for key in ["a", "b", "from"]:
			state.edge[key] = int(state.edge[key])
	rng.seed = int(saved.rng_seed)
	rng.state = int(saved.rng_state)
	return true

func validate_snapshot(saved: Dictionary) -> bool:
	if saved.get("version", -1) != r.schema_version:
		return false
	var fields := ["mountain_id", "phase", "mode", "time", "node", "edge", "inventory", "stamina", "satiety", "temperature", "sickness", "acclimatization", "spo2", "oxygen_left", "oxygen_on", "water_hours", "minor_injury", "major_injury", "critical_turns", "severe_hours", "maximum_altitude", "summit_time", "result", "cause", "danger_entries", "was_danger", "high_sleeps", "scenery_day", "forecast_misses", "logs", "timeline", "forecast", "retreat_weather", "rng_seed", "rng_state", "pending_action"]
	for field in fields:
		if not saved.has(field):
			return false
	for key in ["mountain_id", "phase", "mode", "result", "cause", "retreat_weather"]:
		if not saved[key] is String:
			return false
	if saved.result not in ["", "returned", "retreated", "rescue", "lost"]:
		return false
	if saved.phase == "result" and (saved.result.is_empty() or not db.strings.has(saved.cause)):
		return false
	var m: Dictionary = db.mountain(str(saved.mountain_id))
	if m.is_empty() or not r.modes.has(saved.mode) or saved.phase not in ["ascent", "descent", "result"]:
		return false
	if not saved.inventory is Dictionary or not db.valid_inventory(saved.inventory):
		return false
	for key in ["stamina", "satiety", "temperature", "sickness", "acclimatization", "spo2", "time", "node", "oxygen_left", "water_hours", "critical_turns", "severe_hours", "maximum_altitude", "summit_time", "danger_entries", "high_sleeps", "scenery_day"]:
		if not (saved[key] is int or saved[key] is float) or not is_finite(float(saved[key])):
			return false
	if saved.water_hours < 0:
		return false
	for key in ["stamina", "satiety", "temperature", "sickness", "acclimatization"]:
		if saved[key] < r.status.min or saved[key] > r.status.max:
			return false
	if saved.spo2 < r.status.spo2_min or saved.spo2 > r.status.spo2_max or saved.time < r.clock.start_hour or saved.node < 0 or saved.node >= m.nodes.size():
		return false
	if not saved.edge is Dictionary or not saved.timeline is Array or not saved.logs is Array or not saved.forecast is Dictionary or not saved.forecast_misses is Array:
		return false
	if saved.timeline.size() < ceili(float(m.days * r.clock.hours_per_day) / float(r.clock.slot_hours)):
		return false
	for key in saved.timeline:
		if not r.weather.has(key):
			return false
	for miss in saved.forecast_misses:
		if not miss is String:
			return false
	for entry in saved.logs:
		if not entry is Dictionary or not entry.get("text") is String or not (entry.get("time") is float or entry.get("time") is int):
			return false
	if not saved.edge.is_empty():
		for key in ["a", "b", "from", "fraction"]:
			if not saved.edge.has(key) or not (saved.edge[key] is int or saved.edge[key] is float):
				return false
		if saved.edge.a < 0 or saved.edge.b != saved.edge.a + 1 or saved.edge.b >= m.nodes.size() or saved.edge.from not in [saved.edge.a, saved.edge.b] or saved.edge.fraction < 0 or saved.edge.fraction > 1:
			return false
	if not saved.forecast.get("slots") is Array or saved.forecast.slots.size() != int(r.forecast.slots):
		return false
	for key in ["issued_at", "accuracy"]:
		if not (saved.forecast.get(key) is int or saved.forecast.get(key) is float) or not is_finite(float(saved.forecast[key])):
			return false
	for slot in saved.forecast.slots:
		if not slot is Dictionary or not r.weather.has(slot.get("weather")) or not slot.has("start") or not slot.has("end"):
			return false
		for key in ["start", "end"]:
			if not (slot[key] is int or slot[key] is float) or not is_finite(float(slot[key])):
				return false
	for key in ["rng_seed", "rng_state"]:
		if not saved[key] is String or not saved[key].is_valid_int():
			return false
	for key in ["oxygen_on", "minor_injury", "major_injury", "was_danger"]:
		if not saved[key] is bool:
			return false
	if not saved.pending_action is Dictionary:
		return false
	if not saved.event_counts is Dictionary or not saved.event_history is Array or not saved.avalanche_until is Dictionary or not saved.tent_damaged is bool or not saved.knee_pain is bool:
		return false
	if not (saved.descent_hours is int or saved.descent_hours is float) or not is_finite(float(saved.descent_hours)) or saved.descent_hours < 0:
		return false
	for key in saved.event_counts:
		var amount = saved.event_counts[key]
		if not (amount is int or amount is float) or amount < 0 or amount > r.events.maximum_per_expedition:
			return false
	for entry in saved.event_history:
		if not entry is Dictionary or not entry.get("id") is String or not entry.get("text") is String or not (entry.get("time") is int or entry.get("time") is float):
			return false
	for key in saved.avalanche_until:
		if not str(key).is_valid_int() or int(key) < 0 or int(key) >= m.segments.size() or not (saved.avalanche_until[key] is int or saved.avalanche_until[key] is float):
			return false
	if not saved.pending_action.is_empty():
		if saved.pending_action.get("id", "") not in ["move", "sleep"] or not (saved.pending_action.get("remaining") is int or saved.pending_action.get("remaining") is float):
			return false
		if saved.pending_action.remaining <= 0 or saved.pending_action.remaining > r.prototype_tuning.max_move_hours_per_selection:
			return false
		if saved.pending_action.id == "move":
			if saved.edge.is_empty() or not saved.pending_action.get("plan") is Dictionary or not saved.pending_action.has("delta"):
				return false
			var plan: Dictionary = saved.pending_action.plan
			for key in ["target", "direction", "segment_index", "hours", "fraction"]:
				if not (plan.get(key) is int or plan.get(key) is float) or not is_finite(float(plan[key])):
					return false
			if plan.target < 0 or plan.target >= m.nodes.size() or plan.direction != int(plan.direction) or int(plan.direction) not in [-1, 1] or plan.segment_index < 0 or plan.segment_index >= m.segments.size() or plan.hours <= 0 or plan.hours > r.prototype_tuning.max_move_hours_per_selection or plan.fraction < 0 or plan.fraction > 1:
				return false
			if not plan.get("segment") is Dictionary or not (saved.pending_action.delta is int or saved.pending_action.delta is float):
				return false
			for key in ["difficulty", "danger"]:
				if not r.movement.stamina.has(plan.segment.get(key)):
					return false
	return true
