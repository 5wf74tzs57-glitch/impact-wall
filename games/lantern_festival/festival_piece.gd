class_name FestivalPiece
extends RigidBody3D
## One building piece of a festival tower: paper, bamboo, timber, stone or a
## lantern. Knows how heavy it is, what an arrow does to it, how it burns, and
## (for lanterns) when it breaks.
##
## Fire follows fixed rules, not a simulation: a burning piece lights the
## flammable pieces touching it after `spread` seconds, and is gone after
## `burn` seconds. Fire doesn't break lanterns by itself: they break when what
## they stand on burns away and they fall, so the collapse is the payoff.

enum Kind { PAPER, BAMBOO, TIMBER, STONE, LANTERN }

## The piece has broken or burned away (it frees itself right after).
signal gone(piece: FestivalPiece)

## density is in kg per cubic meter, far lighter than real materials so one
## arrow can shift a tower. burn 0 = doesn't burn.
const RULES := {
	Kind.PAPER: {"density": 4.0, "friction": 0.6, "burn": 2.0, "spread": 0.5, "color": Color(0.86, 0.85, 0.80)},
	Kind.BAMBOO: {"density": 14.0, "friction": 0.5, "burn": 4.0, "spread": 1.0, "color": Color(0.58, 0.64, 0.50)},
	Kind.TIMBER: {"density": 28.0, "friction": 0.6, "burn": 6.0, "spread": 1.5, "color": Color(0.55, 0.49, 0.44)},
	Kind.STONE: {"density": 90.0, "friction": 0.7, "burn": 0.0, "spread": 0.0, "color": Color(0.42, 0.43, 0.46)},
	Kind.LANTERN: {"density": 8.0, "friction": 0.5, "burn": 0.0, "spread": 0.0, "color": Color(1.0, 0.62, 0.18)},
}
## A lantern breaks when something changes its speed this suddenly (m/s): a
## drop of about 20 cm, or a block landing on it.
const LANTERN_BREAK_SPEED := 1.8
## How close counts as touching, for fire (meters).
const TOUCH := 0.06
## A breaking lantern lights flammable pieces within this distance (meters).
const LANTERN_FIRE_REACH := 0.4
## Arrows split wood thinner than this (meters). Thicker wood only gets shoved.
const SPLITS_BELOW := 0.45
## Moved this far or tilted this much = knocked down (for the destruction score).
const MOVED := 0.5
const TILTED_DEG := 40.0

var kind: Kind
var size: Vector3
var burning := false
var is_gone := false

var _start: Transform3D
var _burn_time := 0.0
var _has_spread := false
var _last_velocity := Vector3.ZERO
var _material: StandardMaterial3D
var _flames: CPUParticles3D


static func create(p_kind: Kind, center: Vector3, p_size: Vector3) -> FestivalPiece:
	var piece := FestivalPiece.new()
	piece.kind = p_kind
	piece.size = p_size
	piece.position = center
	return piece


func _ready() -> void:
	var rules: Dictionary = RULES[kind]
	mass = maxf(size.x * size.y * size.z * rules["density"], 0.2)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = rules["friction"]

	_material = StandardMaterial3D.new()
	_material.albedo_color = rules["color"]
	var shape := CollisionShape3D.new()
	var visual := MeshInstance3D.new()
	if kind == Kind.LANTERN:
		# A short upright barrel, so lanterns stand still instead of rolling off.
		var cylinder := CylinderShape3D.new()
		cylinder.radius = size.x / 2.0
		cylinder.height = size.y
		shape.shape = cylinder
		var barrel := CylinderMesh.new()
		barrel.top_radius = size.x * 0.4
		barrel.bottom_radius = size.x * 0.5
		barrel.height = size.y
		visual.mesh = barrel
		_material.emission_enabled = true
		_material.emission = rules["color"]
		_material.emission_energy_multiplier = 1.2
		contact_monitor = true
		max_contacts_reported = 6
	else:
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		var mesh := BoxMesh.new()
		mesh.size = size
		visual.mesh = mesh
	visual.material_override = _material
	add_child(shape)
	add_child(visual)
	_start = global_transform


func is_flammable() -> bool:
	return RULES[kind]["burn"] > 0.0


## Start burning (does nothing to stone, or if already alight).
func ignite() -> void:
	if burning or is_gone or not is_flammable():
		return
	burning = true
	_burn_time = 0.0
	_has_spread = false
	_flames = _make_flames()
	add_child(_flames)


## Put the fire out. What's left stays standing, scorched.
func extinguish() -> void:
	if not burning:
		return
	burning = false
	_flames.queue_free()


## Can one arrow split this piece?
func splits() -> bool:
	return (kind == Kind.BAMBOO or kind == Kind.TIMBER) \
		and minf(size.x, minf(size.y, size.z)) < SPLITS_BELOW


## Break or burn away now. A `snuffed` lantern (shot by an arrow) goes out
## without starting a fire; one that falls or is crushed lights what's near.
func remove(snuffed := false) -> void:
	if is_gone:
		return
	is_gone = true
	burning = false
	if kind == Kind.LANTERN:
		if not snuffed:
			for piece in touching_pieces(LANTERN_FIRE_REACH):
				piece.ignite()
		_burst(Color(1.0, 0.7, 0.2), 28)
	else:
		_burst(_material.albedo_color, 30)
	gone.emit(self)
	queue_free()


## Knocked over, moved, broken or burned away?
func is_destroyed() -> bool:
	if is_gone:
		return true
	var tilt := rad_to_deg(global_basis.y.angle_to(_start.basis.y))
	return global_position.distance_to(_start.origin) > MOVED or tilt > TILTED_DEG


func is_still() -> bool:
	return freeze or sleeping or (linear_velocity.length() < 0.12 and angular_velocity.length() < 0.25)


## Other pieces within `reach` meters of this one's surface.
func touching_pieces(reach: float) -> Array[FestivalPiece]:
	var box := BoxShape3D.new()
	box.size = size + Vector3.ONE * reach * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = global_transform.orthonormalized()
	query.exclude = [get_rid()]
	var found: Array[FestivalPiece] = []
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 32):
		var piece := hit["collider"] as FestivalPiece
		if piece != null and not piece.is_gone:
			found.append(piece)
	return found


func _physics_process(delta: float) -> void:
	if is_gone:
		return
	if burning:
		_burn(delta)
	elif kind == Kind.LANTERN and _was_struck():
		remove()


func _burn(delta: float) -> void:
	_burn_time += delta
	var rules: Dictionary = RULES[kind]
	_material.albedo_color = (rules["color"] as Color).lerp(Color(0.08, 0.06, 0.05), clampf(_burn_time / rules["burn"], 0.0, 1.0))
	if not _has_spread and _burn_time >= rules["spread"]:
		_has_spread = true
		for piece in touching_pieces(TOUCH):
			piece.ignite()
	if _burn_time >= rules["burn"]:
		remove()


## Did something just jolt this lantern hard: a landing, or a block on top?
func _was_struck() -> bool:
	var jolt := (linear_velocity - _last_velocity).length()
	_last_velocity = linear_velocity
	if jolt > LANTERN_BREAK_SPEED:
		return true
	# A lantern on the ground can't be moved by a block landing on it, so also
	# check how hard its neighbors are pressing.
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	if state == null:
		return false
	for i in state.get_contact_count():
		if state.get_contact_impulse(i).length() / mass > LANTERN_BREAK_SPEED:
			return true
	return false


func _make_flames() -> CPUParticles3D:
	var flames := _particles(Color(1.0, 0.5, 0.12), 24, 0.7)
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = size / 2.0
	flames.gravity = Vector3(0.0, 2.5, 0.0)
	flames.initial_velocity_max = 0.4
	return flames


func _burst(color: Color, amount: int) -> void:
	var burst := _particles(color, amount, 0.8)
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.spread = 180.0
	burst.initial_velocity_min = 1.5
	burst.initial_velocity_max = 4.0
	get_parent().add_child(burst)
	burst.global_position = global_position
	burst.finished.connect(burst.queue_free)


func _particles(color: Color, amount: int, life: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = life
	particles.direction = Vector3.UP
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cube.material = mat
	particles.mesh = cube
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = shrink
	return particles
