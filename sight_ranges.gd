extends RefCounted
# Sight ranges by object size and role. Each part fades out (dithered, so no
# transparency sorting) over `margin` metres before `end`, measured from the
# pilot's eye: the chase camera on the highway. The camera's own distance to
# the ship is added on top, so the top-down view and the sector map, whose
# cameras hang far above the ship, still show everything they did before.
#
# Far proxies (a few fixed-size light points) stand in for a station beyond
# the range of its real model and hand over to it on the way in.

# [end, margin] in metres from the eye.
const RING_CONTOUR := [5200.0, 800.0]
const RING_DETAIL := [1500.0, 500.0]
const STATION_FORM := [3400.0, 800.0]
const STATION_DETAIL := [1200.0, 400.0]
const WRECK_FORM := [4000.0, 800.0]
const WRECK_DETAIL := [1500.0, 500.0]
const FREIGHTER := [2500.0, 600.0]
const SMALL_SHIP := [1500.0, 400.0]
# Proxy lights: appear from `far` (fade `margin`), give way to the model inside `near`.
const STATION_LIGHTS := {"far": 6500.0, "near": 1400.0, "margin": 600.0}
# Distance the chase camera sits from the ship on the highway (back 58, up 22).
const EYE_OFFSET := 62.0
const REFRESH_STEP := 2.0

var enabled := true
var entries: Dictionary = {}  # Material -> [end, margin]
var geometry: Dictionary = {}  # GeometryInstance3D -> [end, margin]
var proxies: Array[Dictionary] = []
var applied_offset := INF

func register(root: Node, tier: Array) -> void:
	if root is GeometryInstance3D:
		var material: Material = root.material_override
		if material is StandardMaterial3D or (material is ShaderMaterial and has_sight(material)):
			entries[material] = tier
			geometry[root] = tier
	for child in root.get_children():
		register(child, tier)
	applied_offset = INF

static func has_sight(material: ShaderMaterial) -> bool:
	for uniform in material.shader.get_shader_uniform_list():
		if uniform.name == "sight_end":
			return true
	return false

# A cluster of light points that marks a far station before its model shows.
func add_proxy(parent: Node3D, center: Vector3, points: Array, ranges: Dictionary) -> void:
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.position = center
	var materials: Array[StandardMaterial3D] = []
	for point in points:
		var dot := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * float(point.size)
		dot.mesh = quad
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.fixed_size = true
		material.albedo_color = point.color
		material.albedo_color.a = 0.0
		dot.material_override = material
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.position = point.at
		holder.add_child(dot)
		materials.append(material)
	proxies.append({"holder": holder, "materials": materials, "ranges": ranges,
		"alpha": points.map(func(point): return float(point.color.a))})

func refresh(camera: Camera3D, ship_position: Vector3) -> void:
	var offset := maxf(0.0, camera.global_position.distance_to(ship_position) - EYE_OFFSET)
	if not enabled:
		offset = 1e7
	if absf(offset - applied_offset) >= REFRESH_STEP:
		applied_offset = offset
		apply(offset)
	for proxy in proxies:
		var holder: Node3D = proxy.holder
		var ranges: Dictionary = proxy.ranges
		var distance := maxf(0.0, camera.global_position.distance_to(holder.global_position) - offset)
		var shown := 1.0 - smoothstep(ranges.far - ranges.margin, ranges.far, distance)
		shown *= smoothstep(ranges.near - ranges.margin, ranges.near, distance)
		if not enabled:
			shown = 0.0
		holder.visible = shown > 0.0
		for index in range(proxy.materials.size()):
			proxy.materials[index].albedo_color.a = shown * float(proxy.alpha[index])

func apply(offset: float) -> void:
	for material in entries:
		var tier: Array = entries[material]
		var end: float = tier[0] + offset
		var start: float = end - tier[1]
		if material is ShaderMaterial:
			material.set_shader_parameter("sight_end", end)
			material.set_shader_parameter("sight_margin", tier[1])
			material.set_shader_parameter("flare_far", RING_DETAIL[0] + offset)
			material.set_shader_parameter("flare_near", 250.0 + offset)
		else:
			# Reversed min/max: fully shown up to `start`, gone at `end`.
			material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
			material.distance_fade_min_distance = end
			material.distance_fade_max_distance = start
	for instance in geometry:
		instance.visibility_range_end = geometry[instance][0] + offset + 50.0
