extends MultiMeshInstance3D
# Fine dust that rests in space. Flying through it shows speed and direction:
# each mote streaks along the ship's motion, stronger the faster you fly.
#
# Motes sit on world-fixed tiles whose size doubles per zoom level. Zooming
# blends between two neighbouring levels, so no mote slides across the world.
# Hull-hugging highlights live in hull_flow.gd. Placement runs in space_dust.gdshader; this script only feeds it
# a handful of values per frame.

# count: motes per tile; divisor: tile size relative to the backdrop tile;
# radius: ring radius as a fraction of the view height (0 = whole view).
const BANDS := [
	{"count": 640, "divisor": 1.0, "radius": 0.0},
]
# Smallest tile edge in metres; level n uses BASE_TILE * 2^n.
const BASE_TILE := 100.0
# Seconds of motion each streak shows.
const STREAK_TIME := 0.07
# Extra smear for the optional speed streaks (highway_view.gd).
var streak_scale := 1.0

var material := ShaderMaterial.new()

func _init() -> void:
	var count := 0
	for band in BANDS:
		count += int(band.count) * 2
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	material.shader = preload("res://space_dust.gdshader")
	quad.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = count
	# Even and odd zoom levels get their own pattern, so a level keeps its motes
	# while it moves from the fine to the coarse slot.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	var instance := 0
	for parity in 2:
		for band_index in BANDS.size():
			for index in int(BANDS[band_index].count):
				multimesh.set_instance_transform(instance, Transform3D.IDENTITY)
				multimesh.set_instance_custom_data(instance, Color(rng.randf(), rng.randf(),
					rng.randf_range(0.35, 1.0), parity * 3 + band_index))
				instance += 1
	# The shader moves every mote, so the engine must never cull the batch.
	custom_aabb = AABB(Vector3(-1e7, -1e3, -1e7), Vector3(2e7, 2e3, 2e7))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# focus: camera focus on the flight plane; view: camera height in metres.
# glow: brightness 0-1 picked by the flight scene for the current speed.
func refresh(focus: Vector3, view: float, velocity: Vector3, ship_position: Vector3, glow: float) -> void:
	var scale := log(view * 2.6 / BASE_TILE) / log(2.0)
	var level := int(floor(scale))
	var blend := scale - level
	var tiles := PackedFloat32Array()
	var weights := PackedFloat32Array([0.0, 0.0])
	tiles.resize(6)
	# Fine slot fades out as you zoom out; the coarse slot takes over.
	for slot in 2:
		var tile_level := level + 1 + slot
		var parity := posmod(tile_level, 2)
		weights[parity] = 1.0 - blend if slot == 0 else blend
		for band_index in BANDS.size():
			tiles[parity * 3 + band_index] = BASE_TILE * pow(2.0, tile_level) / float(BANDS[band_index].divisor)
	var radii := PackedFloat32Array([0.0, 0.0, 0.0])
	for band_index in BANDS.size():
		radii[band_index] = float(BANDS[band_index].radius) * view
	var speed := velocity.length()
	var dot_size := view * 0.0028
	material.set_shader_parameter("focus", focus)
	material.set_shader_parameter("ship", ship_position)
	material.set_shader_parameter("direction", velocity / speed if speed > 0.5 else Vector3.FORWARD)
	material.set_shader_parameter("streak_length", clampf(speed * STREAK_TIME * streak_scale, dot_size, view * 0.22 * streak_scale))
	material.set_shader_parameter("dot_size", dot_size)
	material.set_shader_parameter("visibility", glow)
	material.set_shader_parameter("tiles", tiles)
	material.set_shader_parameter("weights", weights)
	material.set_shader_parameter("radii", radii)
