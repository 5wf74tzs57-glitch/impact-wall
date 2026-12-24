class_name FestivalRope
extends Node3D
## A real rope: a chain of short, light pieces pinned end to end, so it sags,
## swings, and can be cut anywhere along its length. Whatever hangs below the
## cut falls, and the rest keeps swinging from the end that's still tied.
##
## Each length also has an invisible area around it that arrows aim at, because
## a thin rope is smaller than the wall hub's accuracy.

const LENGTH := 0.3
const THICKNESS := 0.07
const AIM_RADIUS := 0.17
const KNOT_AIM_RADIUS := 0.3
## Slows swinging, so lanterns come to rest in a few seconds.
const SWING_DAMP := 0.5
const TURN_DAMP := 2.0

## Makes a piece and adds it to the game: (kind, center, size) -> FestivalPiece.
var add_piece: Callable
## Lanterns hung on this rope, in the order they were added.
var lanterns: Array[FestivalPiece] = []


## Tie a rope from `from` to `to`, sagging by `sag` meters in the middle, with
## lanterns hung along it. Each hang is [how far along 0 to 1, drop in meters].
func string_between(from: Vector3, to: Vector3, tied_from: FestivalPiece, tied_to: FestivalPiece, sag: float, hangs: Array) -> void:
	var count := ceili(from.distance_to(to) / LENGTH)
	var points: Array[Vector3] = []
	for i in count + 1:
		var t := float(i) / count
		points.append(from.lerp(to, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	var links := _chain(points, tied_from)
	_pin(links[-1], tied_to, to)
	_add_knot(links[0], from)
	_add_knot(links[-1], to)
	for hang: Array in hangs:
		var i := clampi(roundi(hang[0] * count), 1, count - 1)
		hang_down(points[i], links[i], hang[1])


## Hang one lantern `drop` meters below `from`.
func hang_down(from: Vector3, tied_to: FestivalPiece, drop: float, knot := false) -> void:
	var count := maxi(roundi(drop / LENGTH), 1)
	var points: Array[Vector3] = []
	for i in count + 1:
		points.append(from + Vector3.DOWN * drop * i / count)
	var links := _chain(points, tied_to)
	if knot:
		_add_knot(links[0], from)
	var size := FestivalLevels.LANTERN_SIZE
	var lantern: FestivalPiece = add_piece.call(FestivalPiece.Kind.LANTERN, points[-1] + Vector3.DOWN * size.y / 2.0, size)
	lantern.on_rope = true
	_damp(lantern)
	_pin(links[-1], lantern, points[-1])
	lanterns.append(lantern)


func _chain(points: Array[Vector3], tied_to: FestivalPiece) -> Array[FestivalPiece]:
	var links: Array[FestivalPiece] = []
	var previous := tied_to
	for i in points.size() - 1:
		var from := points[i]
		var to := points[i + 1]
		var link: FestivalPiece = add_piece.call(FestivalPiece.Kind.ROPE, (from + to) / 2.0,
			Vector3(THICKNESS, from.distance_to(to), THICKNESS))
		link.basis = Basis(Quaternion(Vector3.DOWN, (to - from).normalized()))
		_damp(link)
		_add_aim(link, Vector3.ZERO, AIM_RADIUS)
		_pin(previous, link, from)
		links.append(link)
		previous = link
	return links


func _damp(piece: FestivalPiece) -> void:
	piece.linear_damp = SWING_DAMP
	piece.angular_damp = TURN_DAMP


## Pin two pieces together at a point (stage coordinates). The pin goes when
## either piece does, which is what cuts the rope.
func _pin(a: FestivalPiece, b: FestivalPiece, at: Vector3) -> void:
	var pin := PinJoint3D.new()
	pin.position = at
	add_child(pin)
	pin.node_a = pin.get_path_to(a)
	pin.node_b = pin.get_path_to(b)
	for piece: FestivalPiece in [a, b]:
		piece.gone.connect(pin.queue_free.unbind(1))


func _add_knot(link: FestivalPiece, at: Vector3) -> void:
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.13
	mesh.height = 0.26
	var mat := StandardMaterial3D.new()
	mat.albedo_color = FestivalPiece.RULES[FestivalPiece.Kind.ROPE]["color"]
	mesh.material = mat
	ball.mesh = mesh
	ball.position = link.transform.affine_inverse() * at
	link.add_child(ball)
	_add_aim(link, ball.position, KNOT_AIM_RADIUS)


func _add_aim(link: FestivalPiece, at: Vector3, radius: float) -> void:
	var area := Area3D.new()
	area.monitoring = false
	area.collision_layer = FestivalPiece.LAYER_ROPE_AIM
	area.collision_mask = 0
	area.position = at
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	area.add_child(shape)
	link.add_child(area)
