extends Node3D
## Lantern Festival, gray-block test: three levels that try out toppling, rope
## and fire with plain arrows. Break every lantern to clear a level.
##
## Stars: one for clearing it, one for an arrow left over, one for knocking
## down 75% of the structure.
##
## Keys while testing: 1, 2, 3 pick a level, R restarts it, H shows hub info.

enum State { INTRO, READY, SETTLING, FINISHED }

## The level is over: cleared or out of arrows. stars is 0 to 3.
signal finished(cleared: bool, stars: int)

const STAGE_Z := -8.0
## Longest wait for things to stop moving, and longest any fire may last, after
## a shot (game seconds).
const MAX_SETTLE := 10.0
const FIRE_LIMIT := 8.0
## Lanterns still swinging on a rope don't hold up the next shot after this.
const SWING_WAIT := 2.5
## Everything must be still for this long to count as settled.
const STILL_FOR := 0.5
const DEMOLISHED := 0.75
## A hit can't skip the results until this long after they appear.
const PANEL_DELAY := 1.5

var state := State.INTRO
var level := 0
var arrows_left := 0
var lanterns_left := 0
## Slow motion on the last lantern (tests switch it off).
var slow_motion := true

var _camera: Camera3D
var _launcher: ArrowLauncher
var _hud: GameHud
var _stage: Node3D
var _pieces: Array[FestivalPiece] = []
var _structure: Array[FestivalPiece] = []
var _hanging: Array[FestivalPiece] = []
var _breakable_count := 0
var _in_flight := 0
var _since_shot := 0.0
var _still_for := 0.0
var _panel_age := 0.0
var _was_cleared := false
var _destroyed_when_gone := 0


func _ready() -> void:
	_build_world()
	_hud = GameHud.new()
	add_child(_hud)
	add_child(TapHitSource.new())
	var hub := UdpHitSource.new()
	add_child(hub)
	var hub_info := HubOverlay.new()
	hub_info.source = hub
	add_child(hub_info)
	_launcher = ArrowLauncher.new()
	_launcher.camera = _camera
	_launcher.may_shoot = func() -> bool: return state == State.READY and arrows_left > 0
	add_child(_launcher)
	_launcher.shot.connect(_on_shot)
	_launcher.landed.connect(func() -> void: _in_flight -= 1)
	get_node("/root/HitBus").hit.connect(_on_hit)
	load_level(0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


## Build a level and show its name; the next hit starts it.
func load_level(index: int) -> void:
	level = index
	Engine.time_scale = 1.0
	_launcher.clear()
	_launcher.enabled = false
	if _stage != null:
		_stage.queue_free()
	_stage = Node3D.new()
	_stage.position.z = STAGE_Z
	add_child(_stage)
	_pieces.clear()
	_structure.clear()
	_hanging.clear()
	_in_flight = 0
	_destroyed_when_gone = 0
	var data: Dictionary = FestivalLevels.LEVELS[level]
	arrows_left = data["arrows"]
	for p: Array in data["pieces"]:
		var size := Vector3(p[4], p[5], p[6])
		_structure.append(_add_piece(p[0], Vector3(p[1], p[2] + size.y / 2.0, p[3]), size))
	_breakable_count = 0
	for piece in _structure:
		_breakable_count += int(piece.kind != FestivalPiece.Kind.STONE)
	var lantern_count := 0
	for l: Array in data["lanterns"]:
		var size := FestivalLevels.LANTERN_SIZE
		_add_piece(FestivalPiece.Kind.LANTERN, Vector3(l[0], l[1] + size.y / 2.0, l[2]), size)
		lantern_count += 1
	for s: Array in data.get("scenery", []):
		_add_scenery(Vector3(s[0], s[1] + s[4] / 2.0, s[2]), Vector3(s[3], s[4], s[5]))
	for r: Dictionary in data.get("ropes", []):
		var rope := FestivalRope.new()
		rope.add_piece = _add_piece
		_stage.add_child(rope)
		var tied: FestivalPiece = _structure[r["tied_to"]]
		if r.has("to"):
			rope.string_between(r["from"], r["to"], tied, tied, r["sag"], r["hangs"])
		else:
			rope.hang_down(r["from"], tied, r["drop"], true)
		_hanging.append_array(rope.lanterns)
		lantern_count += rope.lanterns.size()
	lanterns_left = lantern_count
	state = State.INTRO
	_panel_age = PANEL_DELAY
	_hud.set_status("")
	_hud.show_panel(data["name"], "%s\n%d lanterns  ·  %d arrows\n\nThrow to start" % [data["hint"], lanterns_left, arrows_left])


func start() -> void:
	state = State.READY
	_hud.hide_panel()
	_launcher.enabled = true
	_update_status()


## Share of the structure (leaving out stone) knocked down, broken or burned, 0 to 1.
func destruction() -> float:
	var down := _destroyed_when_gone
	for piece in _structure:
		if is_instance_valid(piece) and piece.kind != FestivalPiece.Kind.STONE and not piece.is_gone and piece.is_destroyed():
			down += 1
	return float(down) / maxf(_breakable_count, 1.0)


func _physics_process(delta: float) -> void:
	_panel_age += delta / maxf(Engine.time_scale, 0.01)
	if state != State.SETTLING:
		return
	_since_shot += delta
	if _since_shot > FIRE_LIMIT:
		for piece in _pieces:
			piece.extinguish()
	_still_for = _still_for + delta if _is_still() else 0.0
	if _still_for < STILL_FOR and _since_shot < MAX_SETTLE:
		return
	if lanterns_left == 0:
		_finish(true)
	elif arrows_left == 0:
		_finish(false)
	else:
		state = State.READY
		_update_status()


func _is_still() -> bool:
	if _in_flight > 0:
		return false
	for piece in _pieces:
		if piece.burning:
			return false
		if piece.kind == FestivalPiece.Kind.ROPE or (piece in _hanging and _since_shot > SWING_WAIT):
			continue
		if not piece.is_still():
			return false
	return true


func _on_hit(_event: HitEvent) -> void:
	if state == State.INTRO and _panel_age >= PANEL_DELAY:
		start.call_deferred()  # So this hit isn't also a shot.
	elif state == State.FINISHED and _panel_age >= PANEL_DELAY:
		var next := (level + 1) % FestivalLevels.LEVELS.size() if _was_cleared else level
		load_level.call_deferred(next)


func _on_shot(_event: HitEvent) -> void:
	arrows_left -= 1
	_in_flight += 1
	_since_shot = 0.0
	_still_for = 0.0
	state = State.SETTLING
	_update_status()


func _on_piece_gone(piece: FestivalPiece) -> void:
	_pieces.erase(piece)
	# Sleeping pieces don't notice when their support disappears, so wake them.
	for other in _pieces:
		other.sleeping = false
	if piece in _structure:  # Halves of a snapped piece don't count twice.
		_destroyed_when_gone += 1
	if piece.kind != FestivalPiece.Kind.LANTERN:
		return
	lanterns_left -= 1
	if lanterns_left == 0:
		_hud.show_pop("Clear!", _camera.unproject_position(piece.global_position))
	_update_status()
	if lanterns_left == 0 and slow_motion:
		Engine.time_scale = 0.3
		get_tree().create_timer(1.0, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)


func _finish(cleared: bool) -> void:
	state = State.FINISHED
	_was_cleared = cleared
	_panel_age = 0.0
	_launcher.enabled = false
	var down := destruction()
	var stars := 0
	if cleared:
		stars = 1 + int(arrows_left > 0) + int(down >= DEMOLISHED)
	_hud.set_status("")
	if cleared:
		_hud.show_panel("%d of 3 stars" % stars,
			"All lanterns broken\nArrows left: %d\nDestruction: %d%%\n\nThrow for the next level"
			% [arrows_left, roundi(down * 100.0)])
	else:
		_hud.show_panel("Out of arrows", "%d still glowing\n\nThrow to try again" % lanterns_left)
	finished.emit(cleared, stars)


func _update_status() -> void:
	if state == State.READY or state == State.SETTLING:
		_hud.set_status("Lanterns %d      Arrows %d      %s" % [lanterns_left, arrows_left,
			"Throw!" if state == State.READY else "..."])


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_R:
		load_level(level)
	elif key.keycode >= KEY_1 and key.keycode < KEY_1 + FestivalLevels.LEVELS.size():
		load_level(key.keycode - KEY_1)


# --- Building ---------------------------------------------------------------

func _add_piece(kind: FestivalPiece.Kind, center: Vector3, size: Vector3) -> FestivalPiece:
	var piece := FestivalPiece.create(kind, center, size)
	_stage.add_child(piece)
	_pieces.append(piece)
	_track(piece)
	return piece


func _track(piece: FestivalPiece) -> void:
	piece.gone.connect(_on_piece_gone)
	piece.snapped.connect(func(half: FestivalPiece) -> void:
		_pieces.append(half)
		_track(half))


func _add_scenery(center: Vector3, size: Vector3, color := Color(0.42, 0.43, 0.46), parent: Node3D = _stage) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.collision_layer = FestivalPiece.LAYER_PIECES | FestivalPiece.LAYER_SCENERY
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	visual.mesh = mesh
	body.add_child(visual)
	parent.add_child(body)


func _build_world() -> void:
	_camera = Camera3D.new()
	_camera.fov = 36.0
	_camera.position = Vector3(0.0, 2.1, 0.8)
	add_child(_camera)
	_camera.look_at(Vector3(0.0, 1.65, STAGE_Z))
	_camera.make_current()

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.45, 0.42, 0.68)
	sky_mat.sky_horizon_color = Color(0.98, 0.68, 0.48)
	sky_mat.ground_horizon_color = Color(0.98, 0.68, 0.48)
	sky_mat.ground_bottom_color = Color(0.4, 0.36, 0.42)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.78, 0.9)
	env.ambient_light_energy = 0.45
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	_add_scenery(Vector3(0.0, -0.5, -20.0), Vector3(80.0, 1.0, 60.0), Color(0.50, 0.48, 0.50), self)
