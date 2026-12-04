extends "res://testgelaende.gd"
# Open space for every hull: no course, grid and buoys scale with the ship.

func _init() -> void:
	checkpoints = []

func build_level() -> void:
	var spacing := 4.0 * zoom
	build_grid(spacing, 40, -1.2 * zoom)
	# Reference buoys every 4 grid cells, so drift and turn radius are readable.
	for i in range(-8, 9):
		for j in range(-8, 9):
			if i == 0 and j == 0:
				continue
			var buoy := block(self, START + Vector3(i, 0, j) * spacing * 4, Vector3(0.5, 1.6, 0.5) * zoom, Color("#ffb066"))
			(buoy.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	setup_telemetry()

func update_level(dt: float) -> void:
	update_trail(dt)
	update_telemetry()
	controls.hide_recovery_target()
	status.text = "Freiflug  ·  %s" % hull.name
	mission_hint.text = "%.1f m/s  ·  %.0f m vom Start" % [velocity.length(), ship.position.distance_to(START)]
	last_position = ship.position
