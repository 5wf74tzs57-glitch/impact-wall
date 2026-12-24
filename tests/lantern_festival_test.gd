extends SceneTree
## Lantern Festival: every level stands on its own, can be won with 3 stars in
## two good shots at soft, medium and hard throws, and can't be won in one shot
## or by only shooting lanterns. Also checks how wood snaps, how a cut rope
## swings, and that fire chars timber without eating it, and stands up towers of 20, 40 and 60 blocks and knocks a leg out of each one.
##
##   godot --headless --path . --fixed-fps 60 -s res://tests/lantern_festival_test.gd
## Prints PASS or FAIL and exits with code 0 (pass) or 1 (fail).

const SCENE := "res://games/lantern_festival/lantern_festival.tscn"
const SETTLING := 2
const FINISHED := 3
const REPEATS := 10
## Two winning throws per level, relative to the stage.
const SOLUTIONS := [
	[Vector3(-1.2, 0.6, 0.25), Vector3(2.6, 0.6, 0.25)],
	[Vector3(-0.2, 2.8, 0.0), Vector3(0.2, 2.8, 0.0)],
	[Vector3(-3.2, 1.2, -0.4), Vector3(2.9, 1.35, 0.1)],
]

var game: Node3D
var camera: Camera3D
var problems: Array[String] = []
var _stars := -1
var _cleared := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	game = (load(SCENE) as PackedScene).instantiate()
	game.set("slow_motion", false)
	root.add_child(game)
	camera = game.get("_camera")
	game.finished.connect(func(cleared: bool, stars: int) -> void:
		_cleared = cleared
		_stars = stars)

	for level in FestivalLevels.LEVELS.size():
		var name: String = FestivalLevels.LEVELS[level]["name"]
		await _check_stands(level, name)
		for force: float in [0.3, 0.7, 1.0]:
			await _check_solution(level, name, force)
		await _check_lanterns_only(level, name)
	await _check_snap()
	await _check_rope_swings()
	await _check_char()
	# Blocks, and how many side-by-side columns they're stacked in.
	for size: Array in [[20, 1], [40, 2], [60, 3]]:
		await _check_big_tower(size[0], size[1])

	for problem in problems:
		print("  - ", problem)
	print("PASS" if problems.is_empty() else "FAIL: %d problems" % problems.size())
	quit(0 if problems.is_empty() else 1)


func _check_stands(level: int, name: String) -> void:
	game.load_level(level)
	await _frames(1)
	var pieces: Array[FestivalPiece] = game.get("_pieces").duplicate()
	var starts := pieces.map(func(p: FestivalPiece) -> Vector3: return p.global_position)
	await _frames(1800)  # 30 seconds.
	var worst := 0.0
	for i in pieces.size():
		if is_instance_valid(pieces[i]) and (pieces[i].kind == FestivalPiece.Kind.ROPE or pieces[i] in game.get("_hanging")):
			if pieces[i].linear_velocity.length() > 0.1:
				problems.append("%s: the rope never came to rest" % name)
				return
			continue
		if not is_instance_valid(pieces[i]):
			problems.append("%s: a piece broke by itself" % name)
			return
		worst = maxf(worst, pieces[i].global_position.distance_to(starts[i]))
	print("%s: untouched for 30 s, biggest shift %.3f m" % [name, worst])
	if worst > 0.05:
		problems.append("%s: tower moved %.2f m by itself" % [name, worst])


## Physics varies a little from run to run, so try each solution several times:
## two arrows should nearly always clear the level, usually with 3 stars.
func _check_solution(level: int, name: String, force: float) -> void:
	var clears := 0
	var three_stars := 0
	for i in REPEATS:
		await _begin(level)
		for shot: Vector3 in SOLUTIONS[level]:
			if game.state != FINISHED:
				await _shoot(game.get("_stage").to_global(shot), force)
		if not _cleared:
			for piece: FestivalPiece in game.get("_pieces"):
				if piece.kind == FestivalPiece.Kind.LANTERN:
					var at: Vector3 = game.get("_stage").to_local(piece.global_position)
					print("  missed a lantern at %.1f, %.1f, %.1f" % [at.x, at.y, at.z])
		clears += int(_cleared)
		three_stars += int(_stars == 3)
	print("%s: two arrows at force %.1f, %d tries: %d cleared, %d with 3 stars" % [name, force, REPEATS, clears, three_stars])
	if clears < REPEATS * 0.9 or three_stars < REPEATS * 0.7:
		problems.append("%s at force %.1f: only %d of %d cleared, %d with 3 stars" % [name, force, clears, REPEATS, three_stars])


## Spending every arrow on lanterns must not be enough, and must end in a retry.
func _check_lanterns_only(level: int, name: String) -> void:
	await _begin(level)
	while game.arrows_left > 0 and game.state != FINISHED:
		for piece: FestivalPiece in game.get("_pieces"):
			if piece.kind == FestivalPiece.Kind.LANTERN:
				await _shoot(piece.global_position, 0.7)
				break
	print("%s: shooting only lanterns: cleared=%s, %d left" % [name, _cleared, game.lanterns_left])
	if _cleared or game.state != FINISHED:
		problems.append("%s: can be won by only shooting lanterns" % name)


func _clear_stage() -> void:
	game.load_level(0)
	await _frames(1)
	for piece: FestivalPiece in game.get("_pieces").duplicate():
		piece.free()
	(game.get("_pieces") as Array).clear()
	(game.get("_structure") as Array).clear()


## A snapped post leaves two real halves that add up to the post.
func _check_snap() -> void:
	await _clear_stage()
	var post := _block(FestivalPiece.Kind.TIMBER, Vector3(0.0, 0.75, 0.0), Vector3(0.26, 1.5, 0.5))
	await _frames(5)
	post.snap(post.global_position + Vector3(0.0, 0.3, 0.25), Vector3(0.0, 0.0, -20.0))
	await _frames(2)
	var halves: Array[FestivalPiece] = []
	for piece: FestivalPiece in game.get("_pieces"):
		if not piece.is_gone:
			halves.append(piece)
	var total := 0.0
	for half in halves:
		total += half.size.y
	print("Snap: %d halves, %.2f m of a 1.50 m post left" % [halves.size(), total])
	if halves.size() != 2 or absf(total - 1.5 + FestivalPiece.SNAP_GAP) > 0.01:
		problems.append("snapped post left %d halves, %.2f m" % [halves.size(), total])


## Cut one end: the lanterns keep hanging from the other end, and swing.
func _check_rope_swings() -> void:
	await _begin(1)
	var hanging: Array = game.get("_hanging")
	var lantern: FestivalPiece = hanging[0]
	var start := lantern.global_position
	await _shoot(game.get("_stage").to_global(Vector3(-2.3, 2.8, 0.0)), 0.7)
	if not is_instance_valid(lantern):
		problems.append("rope: lantern broke instead of swinging")
		return
	var moved := lantern.global_position.distance_to(start)
	await _frames(300)
	var height := lantern.global_position.y if is_instance_valid(lantern) else 0.0
	print("Rope: cut at one end, lantern swung %.2f m and still hangs %.2f m up" % [moved, height])
	if moved < 0.5 or height < 0.6:
		problems.append("rope: moved %.2f m, height %.2f m" % [moved, height])


## Timber burns, then goes out blackened. Bamboo burns away. A lantern standing
## on burning timber burns up; one landing on timber already alight does too.
func _check_char() -> void:
	await _clear_stage()
	var timber := _block(FestivalPiece.Kind.TIMBER, Vector3(-1.0, 0.75, 0.0), Vector3(0.3, 1.5, 0.5))
	var bamboo := _block(FestivalPiece.Kind.BAMBOO, Vector3(1.0, 0.75, 0.0), Vector3(0.3, 1.5, 0.5))
	var lantern := _block(FestivalPiece.Kind.LANTERN, Vector3(-1.0, 1.75, 0.0), FestivalLevels.LANTERN_SIZE)
	await _frames(2)
	timber.ignite(0)  # Even a fire too weak to spread any further.
	bamboo.ignite()
	await _frames(60 * 3 + 30)
	var burned := not is_instance_valid(lantern)
	var late := _block(FestivalPiece.Kind.LANTERN, Vector3(-1.0, 1.76, 0.0), FestivalLevels.LANTERN_SIZE)
	await _frames(60 * 2 + 10)
	var late_burned := not is_instance_valid(late)
	print("Fire: lantern on burning timber burned up: %s, one arriving late: %s" % [burned, late_burned])
	if not burned or not late_burned:
		problems.append("fire: lanterns should catch from the wood under them")
	await _frames(60 * 2)
	var ok := is_instance_valid(timber) and not timber.burning and not is_instance_valid(bamboo)
	print("Fire: timber charred and standing, bamboo gone: ", ok)
	if not ok:
		problems.append("fire: timber should char and stay, bamboo should burn away")


func _check_big_tower(count: int, columns: int) -> void:
	await _clear_stage()
	# Storeys of 4 blocks: two legs, a deck, and a stone weight on the deck.
	var tower: Array[FestivalPiece] = []
	for column in columns:
		var x := (column - (columns - 1) / 2.0) * 2.4
		for storey in count / 4 / columns:
			var y := storey * 0.7
			tower.append(_block(FestivalPiece.Kind.TIMBER, Vector3(x - 0.8, y + 0.25, 0.0), Vector3(0.34, 0.5, 1.1)))
			tower.append(_block(FestivalPiece.Kind.TIMBER, Vector3(x + 0.8, y + 0.25, 0.0), Vector3(0.34, 0.5, 1.1)))
			tower.append(_block(FestivalPiece.Kind.BAMBOO, Vector3(x, y + 0.6, 0.0), Vector3(2.2, 0.2, 1.2)))
			tower.append(_block(FestivalPiece.Kind.BAMBOO, Vector3(x, y + 0.85, 0.0), Vector3(0.4, 0.3, 0.4)))
	await _frames(1)
	var top_start := tower[-2].global_position
	await _frames(1800)
	var lean := tower[-2].global_position.distance_to(top_start)
	tower[0].remove()  # Take out one ground-floor leg.
	var began := Time.get_ticks_usec()
	await _frames(300)
	var ms := (Time.get_ticks_usec() - began) / 300000.0
	var down := 0
	for piece in tower:
		if not is_instance_valid(piece) or piece.is_destroyed():
			down += 1
	print("Tower of %d: top drifted %.3f m in 30 s; one leg out knocked down %d%%; %.2f ms a step on this computer"
		% [count, lean, roundi(100.0 * down / count), ms])
	if lean > 0.1:
		problems.append("Tower of %d moved %.2f m by itself" % [count, lean])
	if down < count / columns / 2:
		problems.append("Tower of %d barely fell" % count)


func _block(kind: FestivalPiece.Kind, at: Vector3, size: Vector3) -> FestivalPiece:
	return game.call("_add_piece", kind, at, size)


func _begin(level: int) -> void:
	_stars = -1
	_cleared = false
	game.load_level(level)
	await _frames(20)
	game.start()
	await _frames(2)


func _shoot(at: Vector3, force: float) -> void:
	root.get_node("HitBus").emit_hit(HitEvent.create(camera.unproject_position(at), force, "test"))
	for i in 800:
		await physics_frame
		if game.state != SETTLING:
			return
	problems.append("never settled")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
