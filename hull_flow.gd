extends MultiMeshInstance3D
# Dust the hull ploughs through: motes rest in space and light up once the
# ship's silhouette has swept over them, then fade out slowly behind the
# stern. Placement runs in hull_flow.gdshader; the tile follows the afterglow
# length, not the zoom, so the motes stay fixed in the world.

const Catalog := preload("res://ship_catalog.gd")
# Must match OUTLINE_SIZE in hull_flow.gdshader.
const OUTLINE_SIZE := 10
# Motes per tile; only the few the hull sweeps over ever show.
const COUNT := 1500
# Seconds a lit mote glows, held between these hull lengths of travel.
const AFTERGLOW_TIME := 0.6
const MIN_LIFE_HULLS := 1.5
const MAX_LIFE_HULLS := 3.5
# Peak brightness, kept low so the glow stays subtle.
const STRENGTH := 1.0
# Seconds of relative motion each streak traces, capped in hull lengths.
const TRACE_TIME := 0.12
const MAX_TRACE_HULLS := 1.0

var material := ShaderMaterial.new()

func _init() -> void:
	var strip := PlaneMesh.new()
	strip.size = Vector2.ONE
	# A few segments so the tail fades smoothly.
	strip.subdivide_depth = 4
	material.shader = preload("res://hull_flow.gdshader")
	strip.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = strip
	multimesh.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for index in COUNT:
		multimesh.set_instance_transform(index, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(index, Color(rng.randf(), rng.randf(), rng.randf_range(0.4, 1.0), rng.randf()))
	custom_aabb = AABB(Vector3(-1e7, -1e3, -1e7), Vector3(2e7, 2e3, 2e7))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Hull silhouette in metres (x = starboard, y = toward the stern), padded to
# OUTLINE_SIZE with repeated corners, which the shader skips as zero edges.
static func silhouette(role: String, beam: float, length: float) -> PackedVector2Array:
	var shape: Array = Catalog.PATROL_OUTLINE if role == Catalog.PLAYER_FRIGATE else Catalog.BOW_OUTLINE
	var footprint := Catalog.hull_footprint(role, length, beam)
	var points := PackedVector2Array()
	for index in OUTLINE_SIZE:
		points.append(Vector2(shape[mini(index, shape.size() - 1)]) * footprint)
	return points

# glow: brightness 0-1 picked by the flight scene for the current speed.
func refresh(velocity: Vector3, ship: Node3D, role: String, beam: float, length: float, view: float, glow: float) -> void:
	var speed := velocity.length()
	var life := clampf(speed * AFTERGLOW_TIME, length * MIN_LIFE_HULLS, length * MAX_LIFE_HULLS)
	material.set_shader_parameter("ship", ship.position)
	material.set_shader_parameter("side", ship.basis.x.normalized())
	material.set_shader_parameter("back", ship.basis.z.normalized())
	var outline := silhouette(role, beam, length)
	material.set_shader_parameter("outline", outline)
	material.set_shader_parameter("keep", wake_share(outline, velocity, ship, beam))
	material.set_shader_parameter("direction", velocity / speed if speed > 0.5 else Vector3.FORWARD)
	material.set_shader_parameter("streak_length", minf(speed * TRACE_TIME, length * MAX_TRACE_HULLS))
	material.set_shader_parameter("width", view * 0.0035)
	material.set_shader_parameter("visibility", glow * STRENGTH)
	material.set_shader_parameter("life", life)
	# Big enough that a mote stays in one place for its whole glow.
	material.set_shader_parameter("tile", maxf(length * 5.0, life * 2.2))

# Share of motes to keep so the wake is as dense flying sideways as flying
# bow first: a broadside hull sweeps a wider band and would light more motes.
static func wake_share(outline: PackedVector2Array, velocity: Vector3, ship: Node3D, beam: float) -> float:
	var flat := Vector2(velocity.x, velocity.z)
	if flat.length_squared() < 0.25:
		return 1.0
	var across := Vector2(-flat.y, flat.x).normalized()
	var axis := Vector2(across.dot(Vector2(ship.basis.x.x, ship.basis.x.z).normalized()),
		across.dot(Vector2(ship.basis.z.x, ship.basis.z.z).normalized()))
	var low := INF
	var high := -INF
	for point in outline:
		low = minf(low, point.dot(axis))
		high = maxf(high, point.dot(axis))
	return clampf(beam / maxf(high - low, 0.01), 0.0, 1.0)
