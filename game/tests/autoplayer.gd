extends RefCounted

# End-to-end runs use only public actions, visible conditions and a legal kit.
# Controlled rule fixtures live in run.gd and run2_checks.gd instead.
static func choose(expedition: RefCounted, policy: String = "standard") -> String:
	var s: Dictionary = expedition.state
	if s.phase == "result":
		return ""
	if policy == "wait":
		return "rest"
	if policy == "retreat" and s.phase == "ascent" and (s.node > 0 or not s.edge.is_empty() or s.major_injury):
		return "retreat"
	if policy == "reckless":
		if expedition.action_reason("move").is_empty():
			return "move"
		return "retreat" if s.phase == "ascent" else "rescue"
	if (s.major_injury or s.sickness >= expedition.r.altitude.severe) and s.phase == "ascent":
		return "retreat"
	if s.minor_injury and expedition.action_reason("first_aid").is_empty():
		return "first_aid"
	var descent_hours := 0
	for index in range(int(s.node)):
		descent_hours += int(expedition.mountain.segments[index].down_hours)
	if s.time >= int(expedition.mountain.days * expedition.r.clock.hours_per_day) - maxi(10, descent_hours + 8) and s.phase == "ascent":
		return "retreat"
	if s.satiety < 35 and expedition.action_reason("meal").is_empty():
		return "meal"
	if s.satiety < 25 and expedition.action_reason("snack").is_empty():
		return "snack"
	if s.temperature < 45 and expedition.camp_available():
		return "rest"
	if expedition.mountain.id == "k2" and policy == "standard" and s.phase == "ascent" and expedition.action_reason("sleep").is_empty():
		var target := 75.0 if expedition.band() == 2 else (90.0 if expedition.band() == 3 else 100.0)
		if s.acclimatization < target:
			return "sleep"
	var plan: Dictionary = expedition.movement_plan()
	var cost: float = expedition.movement_cost(plan.segment, int(plan.direction)) * int(plan.hours)
	if s.oxygen_on and s.oxygen_left < plan.hours:
		var active := minf(float(s.oxygen_left), float(plan.hours))
		var per_hour := cost / float(plan.hours) / float(expedition.r.altitude.oxygen_move_multiplier)
		cost = per_hour * (active * float(expedition.r.altitude.oxygen_move_multiplier) + float(plan.hours) - active)
	var reserve := minf(96.0, maxf(48.0, cost + 20.0))
	if expedition.mountain.id == "k2":
		var hunger_cost: float = float(expedition.r.survival.starvation_stamina) * plan.hours if s.satiety <= 0 else 0.0
		reserve = minf(97.0, maxf(32.0, cost + hunger_cost + 8.0))
	if s.stamina < reserve:
		if expedition.camp_available() and expedition.altitude() >= 3000 and s.stamina < 55 and expedition.action_reason("sleep").is_empty() and s.time + 12 < expedition.mountain.days * expedition.r.clock.hours_per_day:
			return "sleep"
		return "rest"
	if not expedition.action_reason("move").is_empty():
		return "retreat" if s.phase == "ascent" else "rest"
	return "move"

static func next_action(expedition: RefCounted, policy: String = "standard") -> String:
	var s: Dictionary = expedition.state
	var action := choose(expedition, policy)
	if policy == "standard" and expedition.mountain.id == "k2" and s.edge.is_empty() and s.oxygen_left > 0:
		var plan: Dictionary = expedition.movement_plan()
		var cost: float = expedition.movement_cost(plan.segment, int(plan.direction)) * int(plan.hours)
		if s.oxygen_on:
			cost /= float(expedition.r.altitude.oxygen_move_multiplier)
		var hunger_cost: float = float(expedition.r.survival.starvation_stamina) * plan.hours if s.satiety <= 0 else 0.0
		var needs_oxygen: bool = expedition.altitude() >= 7900 or cost + hunger_cost > 95
		var coverage := minf(float(s.oxygen_left),float(plan.hours)) / float(plan.hours)
		var covered_cost := cost * (1.0 - coverage * (1.0 - float(expedition.r.altitude.oxygen_move_multiplier)))
		if action == "rest" and needs_oxygen and s.stamina >= covered_cost + hunger_cost + 8:
			action = "move"
		var wanted: bool = (action == "move" and needs_oxygen) or s.sickness >= 45
		if wanted != s.oxygen_on:
			expedition.toggle_oxygen()
			action = choose(expedition, policy)
	return action

static func play(expedition: RefCounted, maximum_actions: int = 400, policy: String = "standard") -> Dictionary:
	var actions: Array = []
	var summit_snapshot: Dictionary = {}
	for i in range(maximum_actions):
		if expedition.state.phase == "result":
			break
		var was_on: bool = expedition.state.oxygen_on
		var action := next_action(expedition, policy)
		if was_on != expedition.state.oxygen_on:
			actions.append("oxygen_on" if expedition.state.oxygen_on else "oxygen_off")
		if not expedition.act(action):
			return {"error": "Action rejected: " + action + " / " + expedition.last_error, "actions": actions}
		actions.append(action)
		if expedition.state.summit_time >= 0 and summit_snapshot.is_empty():
			summit_snapshot = expedition.snapshot()
	return {"result": expedition.state.result, "phase": expedition.state.phase, "time": expedition.state.time, "highest": expedition.state.maximum_altitude, "actions": actions, "summit_snapshot": summit_snapshot}
