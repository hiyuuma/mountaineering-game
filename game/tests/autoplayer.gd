extends RefCounted

# This player uses the public actions and the displayed state. It never edits
# status, weather, equipment, risk, or the RNG during an end-to-end expedition.
static func choose(expedition: RefCounted) -> String:
	var s: Dictionary = expedition.state
	if s.phase == "result":
		return ""
	if (s.major_injury or s.sickness >= expedition.r.altitude.severe) and s.phase == "ascent":
		return "retreat"
	if s.minor_injury and expedition.action_reason("first_aid").is_empty():
		return "first_aid"
	if s.time >= int(expedition.mountain.days * expedition.r.clock.hours_per_day) - 10 and s.phase == "ascent":
		return "retreat"
	if s.satiety < 35 and expedition.action_reason("meal").is_empty():
		return "meal"
	if s.temperature < 40:
		return "rest"
	var plan: Dictionary = expedition.movement_plan()
	var cost: float = expedition.movement_cost(plan.segment, int(plan.direction)) * int(plan.hours)
	if s.stamina < maxf(48.0, cost + 20.0):
		if expedition.camp_available() and expedition.altitude() >= 3000 and s.stamina < 55 and expedition.action_reason("sleep").is_empty() and s.time + 12 < expedition.mountain.days * expedition.r.clock.hours_per_day:
			return "sleep"
		return "rest"
	if not expedition.action_reason("move").is_empty():
		return "retreat" if s.phase == "ascent" else "rest"
	return "move"

static func play(expedition: RefCounted, maximum_actions: int = 160) -> Dictionary:
	var actions: Array = []
	var summit_snapshot: Dictionary = {}
	for i in range(maximum_actions):
		if expedition.state.phase == "result":
			break
		var action := choose(expedition)
		if not expedition.act(action):
			return {"error": "Action rejected: " + action + " / " + expedition.last_error, "actions": actions}
		actions.append(action)
		if expedition.state.summit_time >= 0 and summit_snapshot.is_empty():
			summit_snapshot = expedition.snapshot()
	return {"result": expedition.state.result, "phase": expedition.state.phase, "time": expedition.state.time, "highest": expedition.state.maximum_altitude, "actions": actions, "summit_snapshot": summit_snapshot}
