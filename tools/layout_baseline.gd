extends SceneTree
# Regression baseline: deterministic fingerprint of the konvoi.tscn world.
# Run before and after a refactor; the output must be identical.
#   godot --headless --path . --script tools/layout_baseline.gd > /tmp/opencode/baseline.txt
# Part one: key geometry (stops, lanes, rings, landmarks). Part two: a full
# fingerprint of the scene tree — every node's transform, mesh, material,
# shader parameters, collision shape and label text.

func _init() -> void:
	var scene = load("res://konvoi.tscn").instantiate()
	scene.ready.connect(func():
		dump(scene)
		print("--- fingerprint ---")
		fingerprint(scene)
		print("--- end fingerprint ---")
		quit())
	root.add_child(scene)

func dump(f) -> void:
	print("STOPS: ", f.STOPS)
	for index in range(f.legs.size()):
		var leg = f.legs[index]
		print("leg %d: %s -> %s (link %d, opposite %d)" % [index, leg.from, leg.to, leg.link_index, leg.opposite])
	for stop in range(f.STOPS.size()):
		print("stop %d: %s" % [stop, v(f.stop_position(stop))])
	for leg_index in range(f.legs.size()):
		print("leg %d: entry %s exit %s heading %s axis %s" % [leg_index,
			v(f.lane_entry(leg_index)), v(f.lane_exit(leg_index)), v(f.lane_heading(leg_index)), v(f.lane_axis(leg_index))])
	for index in range(f.highway_rings.size()):
		var ring = f.highway_rings[index]
		print("ring %d: leg %d pos %s" % [index, ring.leg, v(ring.position)])
	print("dock: ", v(f.dock.position))
	print("test_bay: ", v(f.test_bay.position))
	print("asteroid_station: ", v(f.asteroid_station))
	print("wreck_field: ", v(f.wreck_field))
	print("landmark: ", v(f.relay_run.landmark))
	print("waystation: ", v(f.relay_run.waystation))
	print("approach: ", v(f.relay_run.approach_point))
	print("traffic_origin: ", v(f.relay_run.traffic_origin))
	print("crossing: ", v(f.relay_run.crossing))
	print("gravity_marks: ", f.gravity_marks.size())

func fingerprint(node: Node) -> void:
	var line: String = "%s [%s]" % [node.name, node.get_class()]
	if node is Node3D:
		var b: Basis = node.transform.basis
		line += " t=%s b=%s|%s|%s" % [v(node.position), v(b.x), v(b.y), v(b.z)]
		if not node.visible:
			line += " HIDDEN"
	if node is Light3D:
		line += " light e=%s c=%s" % [node.light_energy, c(node.light_color)]
	if node is Camera3D:
		line += " cam size=%s proj=%d" % [node.size, node.projection]
	if node is MeshInstance3D:
		line += mesh_line(node.mesh)
		line += " override=%s" % material_line(node.material_override)
	if node is Label3D:
		line += " text='%s'" % node.text
	if node is CollisionShape3D and node.shape != null:
		line += " shape=%s" % shape_line(node.shape)
	print(line)
	for child in node.get_children():
		fingerprint(child)

func mesh_line(mesh: Mesh) -> String:
	if mesh == null:
		return " mesh=none"
	var line := " mesh=%s aabb=%s" % [mesh.get_class(), v(mesh.get_aabb().size)]
	if mesh is BoxMesh:
		line += " size=%s" % v(mesh.size)
	elif mesh is SphereMesh:
		line += " r=%.3f h=%.3f" % [mesh.radius, mesh.height]
	elif mesh is CylinderMesh:
		line += " rt=%.3f rb=%.3f h=%.3f seg=%d" % [mesh.top_radius, mesh.bottom_radius, mesh.height, mesh.radial_segments]
	elif mesh is TorusMesh:
		line += " ir=%.3f or=%.3f rings=%d seg=%d" % [mesh.inner_radius, mesh.outer_radius, mesh.rings, mesh.ring_segments]
	elif mesh is PlaneMesh:
		line += " size=%s" % str(mesh.size)
	elif mesh is QuadMesh:
		line += " size=%s" % str(mesh.size)
	elif mesh is ArrayMesh:
		for surface in mesh.get_surface_count():
			line += " s%d:n=%d" % [surface, mesh.surface_get_array_len(surface)]
	for surface in mesh.get_surface_count():
		var surface_material = mesh.surface_get_material(surface)
		if surface_material != null:
			line += " s%d:mat=%s" % [surface, material_line(surface_material)]
	return line

func material_line(mat: Material) -> String:
	if mat == null:
		return "none"
	var line := mat.get_class()
	if mat is StandardMaterial3D:
		line += " c=%s shade=%d transp=%d cull=%d emit=%s" % [c(mat.albedo_color),
			mat.shading_mode, mat.transparency, mat.cull_mode, mat.emission]
	elif mat is ShaderMaterial:
		var shader: Shader = mat.shader
		line += " shader=%s" % (shader.resource_path.get_file() if shader != null else "?")
		if shader != null:
			var names: Array[String] = []
			for uniform in shader.get_shader_uniform_list():
				names.append(str(uniform["name"]))
			names.sort()
			for name in names:
				line += " %s=%s" % [name, str(mat.get_shader_parameter(name))]
	return line

func shape_line(shape: Shape3D) -> String:
	var line := shape.get_class()
	if shape is SphereShape3D:
		line += " r=%.6f" % shape.radius
	elif shape is BoxShape3D:
		line += " size=%s" % v(shape.size)
	elif shape is ConcavePolygonShape3D:
		line += " faces=%d" % shape.get_faces().size()
	elif shape is ConvexPolygonShape3D:
		line += " points=%d" % shape.points.size()
	return line

func v(value: Vector3) -> String:
	return "%.6f, %.6f, %.6f" % [value.x, value.y, value.z]

func c(value: Color) -> String:
	return "%.6f, %.6f, %.6f, %.6f" % [value.r, value.g, value.b, value.a]