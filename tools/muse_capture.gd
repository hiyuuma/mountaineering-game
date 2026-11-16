extends SceneTree
# Muse verification tool: drives the real UI flow under Xvfb and saves
# viewport captures. Not part of the game.

const OUT := "/home/hatch/workspace/mountaineering-game/reports/muse-verify/"
var main: Node

func _initialize() -> void:
	call_deferred("run")

func snap(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var err := img.save_png(OUT + name)
	print("CAPTURE ", name, " size=", img.get_size(), " err=", err)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var packed: PackedScene = load("res://scenes/main.tscn")
	main = packed.instantiate()
	root.add_child(main)
	await frames(12)
	await snap("01-title.png")
	main.show_mountains()
	await frames(6)
	await snap("02-mountains.png")
	main._choose_mountain("fuji")
	await frames(6)
	await snap("03-preparation.png")
	main._depart()
	await frames(6)
	print("SAVE_EXISTS_AFTER_DEPART=", FileAccess.file_exists(main.storage.save_path), " path=", main.storage.save_path)
	print("STATE phase=", main.expedition.state.phase, " node=", main.expedition.state.node)
	await snap("04-expedition-start.png")
	for i in 6:
		main._act("move")
		await frames(3)
		print("MOVE ", i, " phase=", main.expedition.state.phase, " node=", main.expedition.state.node, " time=", main.expedition.state.time)
	await snap("05-expedition-mid.png")
	main._act("retreat")
	await frames(6)
	print("AFTER_RETREAT phase=", main.expedition.state.phase, " result=", main.expedition.state.get("result", "?"))
	await snap("06-result.png")
	quit()
