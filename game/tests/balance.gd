extends SceneTree

# Fixed policy and seeds for the Run 3 before/after comparison. No search or
# state edits: preparation uses the shipped recommendation, then public actions.
const DataStore = preload("res://scripts/data_store.gd")
const Expedition = preload("res://scripts/expedition.gd")
const Autoplayer = preload("res://tests/autoplayer.gd")

func _init() -> void:
	var db := DataStore.new()
	if not db.error.is_empty():
		push_error(db.error)
		quit(1)
		return
	var output := "res://../reports/run3/balance-after.json"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
	var runs: Array = []
	var summaries: Array = []
	var valid := true
	for id in ["fuji", "hotaka", "k2"]:
		for mode in ["real", "light", "off"]:
			var counts := {"returned": 0, "retreated": 0, "rescue": 0, "lost": 0}
			var causes := {}
			var summit_count := 0
			for seed_value in range(30):
				var model := Expedition.new(db)
				var inventory: Dictionary = db.default_inventory(id)
				var started: bool = model.start(id, inventory, mode, seed_value)
				var outcome := Autoplayer.play(model) if started else {}
				var result := str(outcome.get("result", "ERROR"))
				valid = valid and started and outcome.get("phase", "") == "result" and counts.has(result)
				counts[result] = int(counts.get(result, 0)) + 1
				causes[model.state.cause] = int(causes.get(model.state.cause, 0)) + 1
				if model.state.summit_time >= 0:
					summit_count += 1
				runs.append({"mountain": id, "mode": mode, "policy": "standard", "seed": seed_value, "initial_inventory": inventory, "weight": db.weight(inventory), "result": result, "cause": model.state.cause, "time": model.state.time, "summit_time": model.state.summit_time, "node": model.state.node, "edge": model.state.edge, "highest": model.state.maximum_altitude, "stamina": model.state.stamina, "temperature": model.state.temperature, "satiety": model.state.satiety, "sickness": model.state.sickness, "oxygen_left": model.state.oxygen_left, "actions": outcome.get("actions", []), "event_counts": model.state.event_counts})
			summaries.append({"mountain": id, "mode": mode, "counts": counts, "summits": summit_count, "causes": causes})
			print(id, " / ", mode, ": ", JSON.stringify(counts), " causes=", JSON.stringify(causes))
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write balance evidence: " + output)
		quit(1)
		return
	file.store_string(JSON.stringify({"policy": "unchanged standard public-action player", "seeds": "0..29 inclusive", "valid": valid, "summaries": summaries, "runs": runs}, "\t"))
	file.close()
	quit(0 if valid else 1)
