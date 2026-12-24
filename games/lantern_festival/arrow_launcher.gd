class_name ArrowLauncher
extends Node3D
## Turns each wall hit into an arrow that flies dead straight to the spot that
## was hit. It does the same job as ImpactBridge, with an arrow in place of a
## ball: the projected wall is still the camera's view.
##
## What the arrow does depends on what it meets: it goes through paper, cuts
## rope, snuffs out lanterns, snaps thin wood in two, shoves thick wood and
## sticks in it, and glances off stone.

## The arrow has stopped or left the scene.
signal landed

## Push given to whatever it hits, in newton-seconds. Twice the Target
## Practice ball; a real arrow carries about 1.5. Pushing alone doesn't topple
## towers, even at 6 times that ball (tested with tools/lantern_probe.gd),
## which is why arrows snap thin wood.
@export var min_punch: float = 14.0
@export var max_punch: float = 30.0
@export var speed: float = 45.0
## Extra push on the broken ends when wood snaps, so a snapped post is
## knocked out from under its load, not left standing on its own stump.
@export var snap_kick: float = 3.0
## Share of the punch that reaches stone.
@export var stone_share: float = 0.5

const MAX_DISTANCE := 60.0
const LENGTH := 1.0
## Hidden for the first few meters, where it would cover the whole target.
const SHOW_AFTER := 3.0

var camera: Camera3D
var enabled := false
## Asked before each shot; the game says no while the tower is still moving.
var may_shoot: Callable

signal shot(event: HitEvent)

var _flying: Array[Dictionary] = []
var _flash_layer: CanvasLayer


func _ready() -> void:
	_flash_layer = CanvasLayer.new()
	_flash_layer.layer = 10
	add_child(_flash_layer)
	# Looked up at run time so test scripts can load this class (see CLAUDE.md).
	get_node("/root/HitBus").hit.connect(_on_hit)


func clear() -> void:
	for arrow in _flying:
		(arrow["node"] as Node3D).queue_free()
	_flying.clear()


func _on_hit(event: HitEvent) -> void:
	if not enabled:
		return
	var flash := ImpactBridge.HitFlash.new()
	flash.position = event.screen_pos
	_flash_layer.add_child(flash)
	if may_shoot.is_valid() and not may_shoot.call():
		flash.modulate = Color(0.6, 0.6, 0.6, 0.6)  # Seen, but not counted.
		return
	var direction := camera.project_ray_normal(event.screen_pos)
	var node := _make_arrow()
	node.visible = false
	add_child(node)
	node.look_at_from_position(camera.project_ray_origin(event.screen_pos) + direction * LENGTH,
		camera.project_ray_origin(event.screen_pos) + direction * 10.0)
	_flying.append({
		"node": node, "tip": camera.project_ray_origin(event.screen_pos), "direction": direction,
		"punch": lerpf(min_punch, max_punch, event.force), "travelled": 0.0, "cut": false, "passed": [] as Array[RID],
	})
	shot.emit(event)


func _physics_process(delta: float) -> void:
	for arrow in _flying.duplicate():
		if _fly(arrow, speed * delta):
			_flying.erase(arrow)
			landed.emit()


## Move one arrow along its line. Returns true once it has stopped.
func _fly(arrow: Dictionary, distance: float) -> bool:
	var node: Node3D = arrow["node"]
	var direction: Vector3 = arrow["direction"]
	var end: Vector3 = arrow["tip"] + direction * distance
	while true:
		var query := PhysicsRayQueryParameters3D.create(arrow["tip"], end)
		query.collide_with_areas = true
		query.collision_mask = FestivalPiece.LAYER_PIECES | FestivalPiece.LAYER_SCENERY | FestivalPiece.LAYER_ROPE_AIM
		query.exclude = arrow["passed"]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break
		var point: Vector3 = hit["position"]
		if hit["collider"] is Area3D:  # The aiming area around a length of rope.
			var link := (hit["collider"] as Area3D).get_parent() as FestivalPiece
			if not arrow["cut"]:  # One arrow cuts a rope once, not every length it brushes.
				arrow["cut"] = true
				link.remove()
			(arrow["passed"] as Array[RID]).append(hit["rid"])
			continue
		var piece := hit["collider"] as FestivalPiece
		if piece == null:  # The ground or fixed scenery.
			_stick(node, null, point)
			return true
		match piece.kind:
			FestivalPiece.Kind.PAPER:
				(arrow["passed"] as Array[RID]).append(hit["rid"])
			FestivalPiece.Kind.LANTERN:
				(arrow["passed"] as Array[RID]).append(hit["rid"])
				piece.remove(true)
			FestivalPiece.Kind.STONE:
				_shove(piece, point, direction * arrow["punch"] * stone_share)
				node.queue_free()
				return true
			_:
				if piece.snaps():
					_stick(node, piece.snap(point, direction * arrow["punch"] * snap_kick), point)
					return true
				_shove(piece, point, direction * arrow["punch"])
				_stick(node, piece, point)
				return true
	arrow["tip"] = end
	arrow["travelled"] += distance
	node.global_position = end
	node.visible = arrow["travelled"] > SHOW_AFTER
	if arrow["travelled"] > MAX_DISTANCE:
		node.queue_free()
		return true
	return false


func _shove(piece: FestivalPiece, point: Vector3, punch: Vector3) -> void:
	piece.sleeping = false
	piece.apply_impulse(punch, point - piece.global_position)


func _stick(node: Node3D, piece: FestivalPiece, point: Vector3) -> void:
	node.global_position = point
	node.visible = true
	if piece != null:
		node.reparent(piece)
	else:
		get_tree().create_timer(3.0, true, true).timeout.connect(func() -> void:
			if is_instance_valid(node):
				node.queue_free())


## An arrow whose tip sits at the node's origin, pointing along -Z.
func _make_arrow() -> Node3D:
	var root := Node3D.new()
	root.add_child(_part(Vector3(0.05, 0.05, LENGTH), Vector3(0.0, 0.0, LENGTH / 2.0), Color(0.35, 0.22, 0.12)))
	root.add_child(_part(Vector3(0.12, 0.12, 0.16), Vector3(0.0, 0.0, 0.05), Color(0.15, 0.15, 0.18)))
	for size in [Vector3(0.18, 0.02, 0.28), Vector3(0.02, 0.18, 0.28)]:
		root.add_child(_part(size, Vector3(0.0, 0.0, LENGTH - 0.14), Color(0.85, 0.15, 0.15)))
	return root


func _part(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box.material = mat
	part.mesh = box
	part.position = at
	return part
