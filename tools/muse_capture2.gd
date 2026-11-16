extends SceneTree
# Muse verification tool (run2): capture title + one mountain's flow.
# User args: -- <mountain_id> <prefix>

const OUT := "/home/hatch/workspace/mountaineering-game/reports/muse-verify2/"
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
	var args := OS.get_cmdline_user_args()
	var mountain := "fuji"
	var prefix := "r2-fuji"
	if args.size() >= 2:
		mountain = args[0]
		prefix = args[1]
	DirAccess.make_dir_recursive_absolute(OUT)
	var packed: PackedScene = load("res://scenes/main.tscn")
	main = packed.instantiate()
	root.add_child(main)
	await frames(12)
	if mountain == "fuji":
		await snap("r2-01-title.png")
		main.show_mountains()
		await frames(6)
		await snap("r2-02-mountains.png")
	main._choose_mountain(mountain)
	await frames(6)
	await snap(prefix + "-prep.png")
	main._depart()
	await frames(6)
	print("STATE ", mountain, " phase=", main.expedition.state.phase, " node=", main.expedition.state.node)
	await snap(prefix + "-expedition.png")
	quit()
