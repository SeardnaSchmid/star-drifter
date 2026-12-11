@tool
extends Node3D

const LevelData := preload("res://levels/level_data.gd")
const SectorGenerator := preload("res://levels/sector_generator.gd")
const Session := preload("res://game_session.gd")
const DEFAULT_LEVEL := "res://levels/sector_solar.tres"

# The editor previews the authored layout. At runtime the session owns the sector.
var level: LevelData = null

var preview := ImmediateMesh.new()
var last_positions := PackedVector3Array()

func _ready() -> void:
	set_process(Engine.is_editor_hint())
	if level == null:
		level = initial_level()
	if Engine.is_editor_hint():
		for station in level.stop_names():
			var marker := get_node_or_null(NodePath(station)) as Marker3D
			if marker:
				add_station_label(marker)
		var lines := MeshInstance3D.new()
		lines.mesh = preview
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		lines.material_override = material
		add_child(lines, false, Node.INTERNAL_MODE_BACK)

func initial_level() -> LevelData:
	if Engine.is_editor_hint():
		return load(DEFAULT_LEVEL)
	for argument in OS.get_cmdline_user_args():
		if not Session.sector_selected_in_menu and argument.begins_with("--seed="):
			return SectorGenerator.generate(int(argument.trim_prefix("--seed=")))
	if Session.sector_seed == 0 and not Session.sector_selected_in_menu:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		Session.sector_seed = rng.randi_range(1, 1_000_000_000)
	if Session.sector_seed != 0:
		return SectorGenerator.generate(Session.sector_seed)
	return load(DEFAULT_LEVEL)

# World positions of the stops in metres: the level data, not the markers.
func world_positions() -> PackedVector3Array:
	return level.world_positions(transform)

func add_station_label(marker: Marker3D) -> void:
	var label := Label3D.new()
	label.text = "◆  " + str(marker.name)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.offset = Vector2(-9, 15)
	if marker.name in [&"Relaisstation", &"Kühlmitteldepot", &"Testbucht"]:
		label.text = str(marker.name) + "  ◆"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.offset.x = 9
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.no_depth_test = true
	label.font_size = 32
	label.pixel_size = 0.0012
	label.outline_size = 8
	label.outline_modulate = Color("#132231")
	marker.add_child(label, false, Node.INTERNAL_MODE_BACK)

func _process(_delta: float) -> void:
	# Editor map overlay: the links in map units, straight from the level data.
	var points := PackedVector3Array()
	for stop in level.stops:
		points.append(stop.pos)
	if points == last_positions:
		return
	last_positions = points
	preview.clear_surfaces()
	if points.is_empty():
		return
	preview.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for link in level.links:
		var start: Vector3 = points[level.stop_index(link.a)]
		var end: Vector3 = points[level.stop_index(link.b)]
		draw_link(start, end, Color.ORANGE if link.closed else Color.AQUAMARINE)
	preview.surface_end()

func draw_link(start: Vector3, end: Vector3, color: Color) -> void:
	var side := (end - start).cross(Vector3.UP).normalized() * (42.0 / level.metres_per_map_unit)
	preview.surface_set_color(color)
	for vertex in [start - side, start + side, end + side, start - side, end + side, end - side]:
		preview.surface_add_vertex(vertex)