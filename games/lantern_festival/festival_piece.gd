class_name FestivalPiece
extends RigidBody3D
## One building piece of a festival tower: paper, bamboo, timber, stone, a
## lantern, or one short length of rope. Knows how heavy it is, what an arrow
## does to it, how it burns, and (for lanterns) when it breaks.
##
## Fire follows fixed rules, not a simulation: a burning piece lights the
## flammable pieces touching it after `spread` seconds. After `burn` seconds
## paper, rope and bamboo are gone; timber goes out, blackened but standing.
## Fire weakens each time it spreads, so it can't eat a whole tower. Lanterns are
## the exception: they catch from anything burning that touches them, and are
## gone fastest of all. One that burns up where it stands lights nothing else.

enum Kind { PAPER, BAMBOO, TIMBER, STONE, LANTERN, ROPE }

## The piece has broken or burned away (it frees itself right after).
signal gone(piece: FestivalPiece)
## The piece has snapped, and `half` is one of its two halves (sent twice).
signal snapped(half: FestivalPiece)

## density is in kg per cubic meter, far lighter than real materials so one
## arrow can shift a tower. burn 0 = doesn't burn. chars = survives its fire.
const RULES := {
	Kind.PAPER: {"density": 4.0, "friction": 0.6, "burn": 2.0, "spread": 0.5, "color": Color(0.86, 0.85, 0.80)},
	Kind.BAMBOO: {"density": 14.0, "friction": 0.5, "burn": 4.0, "spread": 1.0, "color": Color(0.58, 0.64, 0.50)},
	Kind.TIMBER: {"density": 28.0, "friction": 0.6, "burn": 6.0, "spread": 1.5, "chars": true, "color": Color(0.55, 0.49, 0.44)},
	Kind.STONE: {"density": 90.0, "friction": 0.7, "burn": 0.0, "spread": 0.0, "color": Color(0.42, 0.43, 0.46)},
	Kind.LANTERN: {"density": 8.0, "friction": 0.5, "burn": 1.5, "spread": 0.0, "color": Color(1.0, 0.62, 0.18)},
	Kind.ROPE: {"density": 60.0, "friction": 0.6, "burn": 2.0, "spread": 0.4, "color": Color(0.80, 0.68, 0.45)},
}
## A lantern breaks when something changes its speed this suddenly (m/s): a
## drop of about 20 cm, or a block landing on it.
const LANTERN_BREAK_SPEED := 1.8
## A standing lantern that ends up this much lower breaks however softly it
## landed, so a good shot isn't spoiled by a lucky lantern (meters).
const LANTERN_FALL := 0.5
## A fallen lantern that rolls this far away breaks too (meters).
const LANTERN_ROLL := 5.0
## How close counts as touching, for fire (meters).
const TOUCH := 0.06
## A breaking lantern lights flammable pieces within this distance (meters).
const LANTERN_FIRE_REACH := 0.4
## How many times fire can jump from piece to piece after a lantern lights the
## first one.
const LANTERN_HEAT := 2
## Burning pieces look for lanterns touching them this often (seconds).
const LANTERN_CHECK := 0.25
## Length of wood lost to splinters where a piece snaps (meters).
const SNAP_GAP := 0.08
## Neither half may be shorter than this (meters).
const SHORTEST_HALF := 0.2

# Collision layers. Rope only bumps into the ground and fixed scenery.
const LAYER_PIECES := 1
const LAYER_ROPE := 2
const LAYER_SCENERY := 4
## The generous invisible area around a rope that arrows aim at.
const LAYER_ROPE_AIM := 8

## Arrows snap wood thinner than this (meters). Thicker wood only gets shoved.
const SNAPS_BELOW := 0.45
## Moved this far or tilted this much = knocked down (for the destruction score).
const MOVED := 0.5
const TILTED_DEG := 40.0

var kind: Kind
var size: Vector3
var burning := false
var is_gone := false
## Hung on a rope, so hanging lower after a cut doesn't count as a fall.
var on_rope := false

var _start: Transform3D
var _heat := 0
var _burned_out := false
var _burn_time := 0.0
var _has_spread := false
var _next_lantern_check := 0.0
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
		if kind == Kind.ROPE:
			collision_layer = LAYER_ROPE
			collision_mask = LAYER_SCENERY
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
## `heat` is how many more times this fire can spread.
func ignite(heat := LANTERN_HEAT) -> void:
	if burning or is_gone or _burned_out or not is_flammable():
		return
	burning = true
	_heat = heat
	_burn_time = 0.0
	_has_spread = false
	_flames = _make_flames()
	add_child(_flames)


## Put the fire out. What's left stays standing, scorched.
func extinguish() -> void:
	if not burning:
		return
	if kind == Kind.LANTERN:
		remove(true)  # A lantern that has caught fire is lost either way.
		return
	burning = false
	_flames.queue_free()


## Can one arrow snap this piece?
func snaps() -> bool:
	return (kind == Kind.BAMBOO or kind == Kind.TIMBER) \
		and minf(size.x, minf(size.y, size.z)) < SNAPS_BELOW \
		and size[size.max_axis_index()] > SHORTEST_HALF * 2.0 + SNAP_GAP


## Break in two across the long side, at `point` (world). Both halves are real
## pieces that carry on moving; `punch` (newton-seconds) kicks the broken ends.
## Returns the half with more left of it.
func snap(point: Vector3, punch: Vector3) -> FestivalPiece:
	var axis := size.max_axis_index()
	var half_length := size[axis] / 2.0
	var reach := half_length - SHORTEST_HALF - SNAP_GAP / 2.0
	var at := clampf(to_local(point)[axis], -reach, reach)
	is_gone = true
	collision_layer = 0
	collision_mask = 0
	var biggest: FestivalPiece = null
	for side: float in [-1.0, 1.0]:
		var length := half_length + side * -at - SNAP_GAP / 2.0
		var half_size := size
		half_size[axis] = length
		var offset := Vector3.ZERO
		offset[axis] = side * (half_length - length / 2.0)
		var half := FestivalPiece.create(kind, Vector3.ZERO, half_size)
		half.transform = transform * Transform3D(Basis(), offset)
		get_parent().add_child(half)
		half._add_jagged_end(axis, -side)
		half.linear_velocity = linear_velocity
		half.angular_velocity = angular_velocity
		half.apply_impulse(punch / 2.0, point - half.global_position)
		half._burned_out = _burned_out
		half._material.albedo_color = _material.albedo_color
		if burning:
			half.ignite(_heat)
			half._burn_time = _burn_time
			half._has_spread = _has_spread
		snapped.emit(half)
		if biggest == null or length > biggest.size[axis]:
			biggest = half
	_burst(_material.albedo_color, 12)
	gone.emit(self)
	queue_free()
	return biggest


## Uneven slivers on the broken end (for looks only).
func _add_jagged_end(axis: int, side: float) -> void:
	var across := (axis + 1) % 3
	for i in 4:
		var sliver_size := size * 0.98
		sliver_size[across] = size[across] / 4.0
		sliver_size[axis] = [0.10, 0.04, 0.13, 0.06][i if side > 0.0 else 3 - i]
		var at := Vector3.ZERO
		at[across] = (i - 1.5) * size[across] / 4.0
		at[axis] = side * size[axis] / 2.0
		var sliver := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = sliver_size
		sliver.mesh = mesh
		sliver.material_override = _material
		sliver.position = at
		add_child(sliver)


## Break or burn away now. A `snuffed` lantern (shot by an arrow) goes out
## without starting a fire, as does one that burns up where it stands; one that falls or is crushed lights what's near.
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
	return sleeping or (linear_velocity.length() < 0.12 and angular_velocity.length() < 0.25)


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
	if kind == Kind.LANTERN and _was_struck():
		remove()
	elif burning:
		_burn(delta)


func _burn(delta: float) -> void:
	_burn_time += delta
	var rules: Dictionary = RULES[kind]
	_material.albedo_color = (rules["color"] as Color).lerp(Color(0.08, 0.06, 0.05), clampf(_burn_time / rules["burn"], 0.0, 1.0))
	if kind != Kind.LANTERN and _burn_time >= maxf(rules["spread"], _next_lantern_check):
		_next_lantern_check = _burn_time + LANTERN_CHECK
		for piece in touching_pieces(TOUCH):
			if piece.kind == Kind.LANTERN:
				piece.ignite(0)
	if not _has_spread and _heat > 0 and _burn_time >= rules["spread"]:
		_has_spread = true
		for piece in touching_pieces(TOUCH):
			# Rope burns like a fuse, without using up the fire's heat.
			piece.ignite(_heat if kind == Kind.ROPE and piece.kind == Kind.ROPE else _heat - 1)
	if _burn_time >= rules["burn"]:
		if rules.has("chars"):
			_burned_out = true
			extinguish()
		else:
			remove(true)


## Did something just jolt this lantern hard: a landing, or a block on top?
func _was_struck() -> bool:
	var jolt := (linear_velocity - _last_velocity).length()
	_last_velocity = linear_velocity
	# A lantern on the ground can't be moved by a block landing on it, so also
	# check how hard its neighbors are pressing.
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	if state == null or state.get_contact_count() == 0:
		return false  # Swinging hard on a rope doesn't break it; hitting something does.
	if jolt > LANTERN_BREAK_SPEED:
		return true
	if not on_rope and _start.origin.y - global_position.y > LANTERN_FALL \
			and (linear_velocity.length() < 0.3 or _start.origin.distance_to(global_position) > LANTERN_ROLL):
		return true  # Rode the wreck down gently, but it still fell.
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
