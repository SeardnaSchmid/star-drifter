extends Node3D
# Renders the player frigate from a few fixed angles and quits.
#   godot --path . res://tools/ship_preview.tscn -- --out=/tmp/x [--thrust=1] [--hull=tramp_freighter]
# Views: game (flight camera angle), rear (3/4 from behind), side, top.

const Catalog := preload("res://ship_catalog.gd")
const VIEWS := {
	"game": Vector3(0, 33, 19),
	"rear": Vector3(-14, 16, 30),
	"side": Vector3(-38, 6, 4),
	"top": Vector3(0, 45, 0.01),
}

func _ready() -> void:
	var out := "/tmp"
	var thrust := 0.0
	var hull_id := Catalog.PLAYER_FRIGATE
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--thrust="):
			thrust = float(argument.trim_prefix("--thrust="))
		elif argument.begins_with("--hull="):
			hull_id = argument.trim_prefix("--hull=")
	DirAccess.make_dir_recursive_absolute(out)
	var Flight := load("res://flight.gd")
	var builder: Node3D = Flight.new()
	builder.hull = Catalog.build(hull_id)
	builder.length_m = builder.hull.length
	builder.beam_m = builder.hull.beam
	builder.zoom = pow(builder.length_m / 2.8, 0.65)
	var body: CharacterBody3D = builder.ship
	add_child(body)
	builder.build_ship_visual(body, builder.hull)
	builder.build_weapon_mounts(body, builder.hull)
	var nozzles := Catalog.tramp_nozzles(builder.length_m, builder.beam_m) if hull_id == Catalog.TRAMP_FREIGHTER \
		else Catalog.patrol_nozzles(builder.length_m, builder.beam_m)
	for nozzle in nozzles:
		builder.add_exhaust(nozzle.at, nozzle.direction, nozzle.plume,
			nozzle.radius * (0.5 if nozzle.direction == Vector3.BACK else 0.38), nozzle.direction == Vector3.BACK)
	# Main thrust plus a turn, so both drive and attitude jets show.
	builder.show_nozzles(Vector2(0, thrust), 0.6 if thrust > 0 else 0.0)
	Flight.add_mood_lights(self)
	var env := WorldEnvironment.new()
	env.environment = Flight.mood_environment()
	# Tuning overrides: --exposure=1.2 --agx_white=4 --agx_contrast=1.3 --glow=1.2
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=")
		if pair.size() != 2:
			continue
		match pair[0]:
			"exposure": env.environment.tonemap_exposure = float(pair[1])
			"agx_white": env.environment.tonemap_agx_white = float(pair[1])
			"agx_contrast": env.environment.tonemap_agx_contrast = float(pair[1])
			"glow": env.environment.glow_intensity = float(pair[1])
			"tonemap": env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC \
				if pair[1] == "filmic" else Environment.TONE_MAPPER_AGX
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#070d1a")
	add_child(env)
	var camera := Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 52
	camera.far = 500
	camera.make_current()
	for view: String in VIEWS:
		camera.position = VIEWS[view] * 2.0
		camera.look_at(Vector3.ZERO, Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var path := "%s/ship_%s.png" % [out, view]
		get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)
	builder.free()
	get_tree().quit()
