extends RefCounted
# The cruiser wreck of a landmark: broken hull halves, a standing mast and
# seeded debris. Palette entries ("rust", "dark", "glow") fall back to the
# stock colours; the debris layout comes from the def's seed.

static func build(flight, def) -> Dictionary:
	var wreck := Node3D.new()
	flight.add_child(wreck)
	wreck.name = def.id
	wreck.position = flight.landmark_position(def)
	wreck.rotation.y = def.rot
	var rust: Color = def.palette.get("rust", Color("#8b5b41"))
	var dark: Color = def.palette.get("dark", Color("#3d3330"))
	var glow: Color = def.palette.get("glow", Color("#ffb45c"))
	var blinkers: Array[StandardMaterial3D] = []
	# A broken cruiser: long forward half, a stern section knocked askew, a
	# standing mast. The gap between the halves is the readable silhouette.
	var bow: MeshInstance3D = flight.block(wreck, Vector3(0, 0, -62), Vector3(34, 16, 120), rust)
	bow.create_trimesh_collision()
	flight.block(wreck, Vector3(0, 9, -78), Vector3(18, 8, 46), dark)
	var stern: MeshInstance3D = flight.block(wreck, Vector3(26, -2, 62), Vector3(40, 18, 78), rust)
	stern.rotation.y = 0.6
	stern.create_trimesh_collision()
	flight.block(wreck, Vector3(48, 5, 92), Vector3(30, 10, 22), dark).rotation.y = 0.6
	flight.block(wreck, Vector3(-4, 20, -20), Vector3(5, 40, 5), dark)
	flight.block(wreck, Vector3(-4, 38, -20), Vector3(36, 3, 3), dark)
	lamp(flight, wreck, Vector3(-4, 42, -20), Vector3(9, 4, 9), glow)
	blinkers.append(lamp(flight, wreck, Vector3(0, 10, -122), Vector3(12, 3, 6), glow).material_override)
	var rng := RandomNumberGenerator.new()
	rng.seed = def.seed
	for index in range(14):
		var drift := Vector3(rng.randf_range(-130, 130), rng.randf_range(-3, 3), rng.randf_range(-150, 160))
		var size := rng.randf_range(4, 13)
		var piece: MeshInstance3D = flight.block(wreck, drift, Vector3(size, size * 0.4, size * 1.7), rust.darkened(rng.randf_range(0.0, 0.35)))
		piece.rotation.y = rng.randf_range(0, TAU)
	flight.sight_ranges.register(wreck, flight.sight_ranges.WRECK_DETAIL)
	for form in [bow, stern]:
		flight.sight_ranges.register(form, flight.sight_ranges.WRECK_FORM)
	return {"node": wreck, "blinkers": blinkers}

static func lamp(flight, parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var light: MeshInstance3D = flight.block(parent, at, size, color)
	var material := light.material_override as StandardMaterial3D
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return light