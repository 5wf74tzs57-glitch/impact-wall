class_name FestivalRope
extends Area3D
## A rope that holds pieces up until it's cut by an arrow, burned through, or
## one of the posts it's tied to moves.
##
## Not simulated: the held pieces simply hang still until the rope goes, then
## they fall. That keeps ropes cheap and the same every time.
##
## The part you aim at is much bigger than the rope looks, because a thin rope
## is smaller than the wall hub's accuracy.

signal cut

const BURN_SECONDS := 2.0
## Radius around a knot, and around the line itself, that counts as a hit.
const KNOT_REACH := 0.4
const LINE_REACH := 0.14
const ANCHOR_SLIP := 0.15

var is_cut := false
var _points: Array[Vector3] = []
var _knots: Array[Vector3] = []
var _held: Array[FestivalPiece] = []
var _anchors: Array[FestivalPiece] = []
var _anchor_starts: Array[Vector3] = []
var _burn_time := -1.0


## `lines` is a list of [from, to] pairs; `knots` are the places to aim at.
static func create(lines: Array, knots: Array, held: Array[FestivalPiece], anchors: Array[FestivalPiece]) -> FestivalRope:
	var rope := FestivalRope.new()
	for line: Array in lines:
		rope._points.append(line[0])
		rope._points.append(line[1])
	for knot: Vector3 in knots:
		rope._knots.append(knot)
	rope._held = held
	rope._anchors = anchors
	return rope


func _ready() -> void:
	monitoring = false  # Only found by the arrow's ray.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.80, 0.68, 0.45)
	for i in range(0, _points.size(), 2):
		_add_line(_points[i], _points[i + 1], mat)
	for knot in _knots:
		var ball := SphereMesh.new()
		ball.radius = 0.2
		ball.height = 0.4
		_add_part(ball, mat, Transform3D(Basis(), knot))
		var reach := SphereShape3D.new()
		reach.radius = KNOT_REACH
		_add_reach(reach, Transform3D(Basis(), knot))
	for piece in _held:
		piece.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		piece.freeze = true
	for anchor in _anchors:
		_anchor_starts.append(anchor.global_position)


func release() -> void:
	if is_cut:
		return
	is_cut = true
	for piece in _held:
		if is_instance_valid(piece) and not piece.is_gone:
			piece.freeze = false
			piece.sleeping = false
	cut.emit()
	queue_free()


func _physics_process(delta: float) -> void:
	if is_cut:
		return
	if _burn_time >= 0.0:
		_burn_time += delta
		if _burn_time >= BURN_SECONDS:
			release()
		return
	for i in _anchors.size():
		var anchor := _anchors[i]
		if not is_instance_valid(anchor) or anchor.is_gone \
				or anchor.global_position.distance_to(_anchor_starts[i]) > ANCHOR_SLIP:
			release()
			return
		if anchor.burning:
			_burn_time = 0.0


func _add_line(from: Vector3, to: Vector3, mat: Material) -> void:
	var length := from.distance_to(to)
	var along := (to - from).normalized()
	# Cylinders point up, so turn "up" to run along the rope.
	var turn := Basis(Quaternion(Vector3.UP, along)) if absf(along.dot(Vector3.UP)) < 0.999 else Basis()
	var xform := Transform3D(turn, (from + to) / 2.0)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.035
	mesh.bottom_radius = 0.035
	mesh.height = length
	_add_part(mesh, mat, xform)
	var reach := CylinderShape3D.new()
	reach.radius = LINE_REACH
	reach.height = length
	_add_reach(reach, xform)


func _add_part(mesh: Mesh, mat: Material, xform: Transform3D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.transform = xform
	add_child(part)


func _add_reach(shape: Shape3D, xform: Transform3D) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = xform
	add_child(col)
