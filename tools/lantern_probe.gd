extends SceneTree
## Level-tuning helper: for every level, throws one arrow at each point of a
## grid over the tower (fresh level each time) and prints what happened, so you
## can see which first throws work and how much one arrow knocks down.
##
##   godot --headless --path . --fixed-fps 60 -s res://tools/lantern_probe.gd
##
## Add "-- 1 2.5" to probe only level 1 with arrows 2.5 times as strong.
## A third number tries a different snap_kick.
##
## Each cell shows lanterns broken, then destruction in tens of percent
## (3/7 = 3 lanterns, 70%). "." = nothing happened.

const SCENE := "res://games/lantern_festival/lantern_festival.tscn"
const FORCE := 0.7

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	Engine.max_physics_steps_per_frame = 64
	var game: Node3D = (load(SCENE) as PackedScene).instantiate()
	game.set("slow_motion", false)
	root.add_child(game)
	await physics_frame
	var camera: Camera3D = game.get("_camera")
	var args := OS.get_cmdline_user_args()
	var levels: Array = range(FestivalLevels.LEVELS.size())
	if args.size() > 0:
		levels = [int(args[0]) - 1]
	if args.size() > 1:
		var launcher: ArrowLauncher = game.get("_launcher")
		launcher.min_punch *= float(args[1])
		launcher.max_punch *= float(args[1])
	if args.size() > 2:
		(game.get("_launcher") as ArrowLauncher).snap_kick = float(args[2])
	for level: int in levels:
		var tries := 0
		var clears := 0
		print("\nLevel: ", FestivalLevels.LEVELS[level]["name"])
		for row in range(13, -1, -1):
			var line := ""
			for col in range(-14, 14):
				var target := Vector3(col * 0.25, row * 0.25 + 0.12, -7.6)
				game.load_level(level)
				await _frames(20)
				game.start()
				await _frames(2)
				var total: int = game.lanterns_left
				root.get_node("HitBus").emit_hit(HitEvent.create(camera.unproject_position(target), FORCE, "test"))
				for i in 700:
					await physics_frame
					if game.state != 2:
						break
				var broken: int = total - game.lanterns_left
				var down: float = game.destruction()
				if broken == 0 and down < 0.05:
					line += "   . "
					continue
				tries += 1
				clears += int(game.lanterns_left == 0)
				line += " %d/%-2d" % [broken, roundi(down * 10.0)]
			print("%4.1fm " % (row * 0.25 + 0.12), line)
		print("Throws that did something: %d, of which cleared it in one: %d" % [tries, clears])
	quit()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
