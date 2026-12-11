extends Node3D

@export_range(100, 10000) var mass_kg := 2000.0
@export_range(1, 8, 0.1) var length_m := 2.8
@export_range(1, 8, 0.1) var beam_m := 2.5
@export_range(100, 20000) var thrust_n := 10000.0
@export_range(100, 20000) var reverse_force_n := 7200.0
@export_range(0, 10000) var lateral_force_n := 5200.0
@export_range(1, 20) var cruise_speed_mps := 6.0
# Hard limit for all motion, including gravity slingshots.
@export_range(1, 30) var max_speed_mps := 8.0
# Passive speed loss per second (~8 %/s): barely noticeable, but drift settles.
@export_range(0, 0.5, 0.005) var passive_damping := 0.08
const REST_SPEED := 0.03
const Catalog := preload("res://ship_catalog.gd")
const Session := preload("res://game_session.gd")
const SCENE_SELECT := "res://scene_select.tscn"
# Active hull (see ship_catalog.gd); overrides the exports above in _ready.
var hull: Dictionary
var hull_inertia := 1.0
var hull_torque := 1.0
var max_turn_deg := 85.0
# Camera / visuals scale with ship size (1 = medium fighter).
var zoom := 1.0
var exhaust: Array[Node3D] = []
var exhaust_materials: Array[Array] = []
var drive_light: OmniLight3D
# true: nozzles show the thrust that really changes the velocity (quiet at the
# speed cap); false: they show the pilot's input.
var nozzles_show_real_thrust := true
var yaw_rate := 0.0
# Course prediction (debug line, radar warning): smoothed acceleration in the
# ship's own frame, so thrust keeps pointing along the nose as it turns.
var predicted_acceleration := Vector3.ZERO
var prediction_previous_velocity := Vector3.ZERO
# Smoothing of that acceleration (1/s): higher follows input changes faster.
const PREDICTION_RESPONSE := 12.0
var target_heading := 0.0
# 2.5D arcade bank: the hull rolls into turns and leans against strafes, like
# the wings of an old-school space shooter. Purely visual on the hull node;
# it never changes the flight model or the collider behaviour.
var bank_angle := 0.0
const BANK_MAX_DEG := 14.0
const BANK_RESPONSE := 9.0

var ship := CharacterBody3D.new()
var camera := Camera3D.new()
# Mouse look-ahead: the camera leads toward the pointer by this share of its
# distance from screen centre, but never more than POINTER_LOOK_MAX of the
# view height, so the hull always stays near the middle of the screen.
const POINTER_LOOK_AHEAD := 0.20
const POINTER_LOOK_MAX := 0.08
const CAMERA_RESPONSE := 7.0
var camera_lead := Vector3.ZERO
var brake_thrust_multiplier := 1.0
var mouse_flight := OS.has_feature("pc") and DisplayServer.get_name() != "headless"
# Xbox controller (any SDL-mapped gamepad). The last device used owns the aim:
# touching the pad hands it over, moving the mouse takes it back.
# Live-tunable via tuning.cfg [controls]: stick deadzones, response curves
# (1 = linear, 2 = finer round the centre) and the trigger deadzone.
var pad_deadzone_left := 0.18
var pad_deadzone_right := 0.18
# Right stick up/down: fine forward/back thrust (docking), share of full thrust.
var pad_fine_thrust := 0.35
var pad_steer_curve := 1.5
var pad_trigger_curve := 1.0
var pad_trigger_deadzone := 0.08
const PAD_TRIGGER := 0.35
# Left stick turns the hull; full deflection asks for the full turn rate.
const PAD_TURN_LEAD := PI / 2
var pad_active := false
var pad_device := 0
var last_mouse := Vector2.INF
var cargo: Node3D
var cargo_beacon: MeshInstance3D
var carried_cargo: MeshInstance3D
var dock_guides: Node3D
var mission_audio := AudioStreamPlayer.new()
var mission_hint := Label.new()
var status := Label.new()
var velocity := Vector3.ZERO
var controls := preload("res://thumb_controls.gd").new()
# Tilt asks for a force toward that screen direction (full tilt = main engine).
# The ship only turns when its fixed thrusters cannot deliver that force
# without turning (side and reverse thrusters are weaker than the main engine).
const TURN_TRIGGER := 1.1
const FULL_TURN_DONE_DEGREES := 8.0
# Within thruster capacity the nose still eases toward the push direction,
# scaled by tilt strength (deg/s at full tilt).
@export_range(0, 90) var soft_align_deg_per_s := 25.0
var full_turn := false
# Overload must persist this long before the ship turns around.
const TURN_DELAY := 0.3
var overload_time := 0.0
# Counter-tilt against the current drift is braking: never flip for it.
const BRAKE_INTENT_DOT := -0.5
const BRAKE_INTENT_SPEED := 0.5
# Fixed home pose: phone tipped this far toward the player, level sideways.
@export_range(10, 80) var home_pitch_deg := 25.0
var neutral_pitch := deg_to_rad(25)
var tilt_input := Vector2.ZERO
@export_range(0, 0.6, 0.01) var gravity_strength := 0.28
# Effective radii in metres; larger objects exert a stronger pull at a distance.
var gravity_sources: Dictionary[Node3D, float] = {}
var neutral_tilt := 0.0
# Guide into the home pose: within tolerance for this long, then thrust is live.
const ALIGN_TOLERANCE_DEGREES := 6.0
const ALIGN_HOLD_SECONDS := 0.35
# Deadzone and full-thrust tilt per direction come from Session.tilt (scene picker).
# Flight telemetry to logcat (debug builds on Android), read by tools/analyze_flight.py.
var flight_log := OS.is_debug_build() and OS.has_feature("android")
const LOG_INTERVAL := 0.1
var log_timer := 0.0
var tilt_degrees := Vector2.ZERO
var was_colliding := false
var calibration_feedback := 0.0
var sensor_wait := 0.0
var calibration_time := 0.0
var needs_calibration := false
# Offset from the home pose in game terms (deg): x = push right, y = push up.
var pose_offset := Vector2.ZERO
var current_pitch_deg := 0.0
const CALIBRATION_DONE_FLASH := 0.6
# Phone lying flat and still (on a table): ignore tilt and hold position.
const FLAT_ENTER_DEGREES := 6.0
# Full forward thrust may lie flat too, so "on the table" means flat AND
# dead still. The gyroscope tells a table from a hand within a fraction of a
# second; without one, fall back to slow gravity-angle stillness.
const GYRO_QUIET := 0.03
const GYRO_DELAY := 3.5
const STILL_DEGREES := 0.4
const STANDBY_DELAY := 1.5
var gyro_seen := false
# Flight history, to undo the put-down and the waiting time: the ship ends up
# where and how fast it was before the phone went down.
const PUT_DOWN_SECONDS := 0.8
const HISTORY_SIZE := 360
var velocity_history: Array[Vector3] = []
var position_history: Array[Vector3] = []
# Standby shorter than this was a false alarm: resume without the pose guide.
const STANDBY_SHORT := 3.0
var standby_time := 0.0
const STANDBY_EXIT_DEGREES := 5.0
var standby := false
var still_reference := Vector3.ZERO
var still_time := 0.0
var shots: Dictionary[MeshInstance3D, float] = {}
var elapsed := 0.0
# Player turrets, identical in every scene: two per side, they follow the locked target.
var turrets: Array[Node3D] = []
var locked: Node3D
var ring := Control.new()
var lock_button := Button.new()
var restart_button := Button.new()
var hangar_button := Button.new()
# 320 degrees of traverse each; the dead sector faces across the own hull.
const TRAVERSE_SPEED := 220.0 * PI / 180
const FIRE_INTERVAL := 0.12
var fire_cooldown := 0.0
const SHOT_SPEED := 36.0
# Starter freighter's single fixed bow gun (tuning.cfg [bow_gun]): slow, heavy
# rounds instead of the frigate's four fast turrets. Speed is scaled by zoom
# like SHOT_SPEED; recoil pushes the ship back by this many m/s per shot.
var bow_gun_interval := 0.55
var bow_gun_damage := 12
var bow_gun_heat := 14.0
var bow_gun_speed := 60.0
var bow_gun_size := 2.2
var bow_gun_recoil := 2.0
const SHOT_LIFETIME := 1.8
enum Recovery { INTERCEPT, RETURN, DELIVERED }
var recovery := Recovery.INTERCEPT
var capture_time := 0.0
var cargo_velocity := Vector3.ZERO
const START := Vector3(0, 0, 10)
const CARGO_START := Vector3(8, 0, -23)
const CARGO_MASS_KG := 650.0
const CAPTURE_RADIUS := 2.8
const CAPTURE_SPEED := 1.4
const CAPTURE_HOLD := 0.45
const DOCK_RADIUS := 2.5
const DOCK_SPEED := 0.9

# Painted metal plating: semi-metallic so it picks up the sky (space_light.gdshader),
# with a shared world-space noise breaking up the roughness into worn patches.
static var hull_wear: NoiseTexture2D

static func hull_material(color: Color) -> StandardMaterial3D:
	if hull_wear == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.04
		noise.fractal_octaves = 4
		hull_wear = NoiseTexture2D.new()
		hull_wear.noise = noise
		hull_wear.seamless = true
		# Remap to roughness 0.45-0.85: worn patches, never mirror-smooth.
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.45, 0.45, 0.45))
		ramp.set_color(1, Color(0.85, 0.85, 0.85))
		hull_wear.color_ramp = ramp
		hull_wear.width = 256
		hull_wear.height = 256
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.45
	material.metallic_specular = 0.6
	material.roughness = 1.0
	material.roughness_texture = hull_wear
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.05
	return material

func block(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	part.mesh = shape
	part.material_override = hull_material(color)
	parent.add_child(part)
	part.position = pos
	return part

func add_exhaust(nozzle: Vector3, direction: Vector3, reach: float, width := 0.16, main := false) -> void:
	var jet := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	reach *= zoom
	cone.height = reach
	var shader_material: ShaderMaterial = null
	var plume := Node3D.new()
	ship.add_child(plume)
	plume.position = nozzle
	plume.quaternion = Quaternion(Vector3.UP, direction)
	var materials: Array[ShaderMaterial] = []
	if main:
		# The torch lights its own stern and anything flying close behind.
		drive_light = OmniLight3D.new()
		drive_light.light_color = Color("#7fb8ff")
		drive_light.omni_range = reach * 1.1
		drive_light.omni_attenuation = 1.6
		drive_light.shadow_enabled = false
		drive_light.visible = false
		ship.add_child(drive_light)
		drive_light.position = nozzle + direction * reach * 0.12
	if main and (hull.id == Catalog.PLAYER_FRIGATE or hull.id == Catalog.TRAMP_FREIGHTER):
		# One thin pale streak per drive bell.
		for offset: Vector2 in drive_bells():
			var streak := CylinderMesh.new()
			streak.height = reach
			streak.bottom_radius = DRIVE_BELL_RADIUS * 0.7
			streak.top_radius = DRIVE_BELL_RADIUS * 0.25
			streak.radial_segments = 10
			var streak_material := ShaderMaterial.new()
			streak_material.shader = preload("res://frigate_exhaust.gdshader")
			streak_material.set_shader_parameter("plume_length", reach)
			streak.material = streak_material
			var streak_jet := MeshInstance3D.new()
			streak_jet.mesh = streak
			streak_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plume.add_child(streak_jet)
			streak_jet.position = plume.quaternion.inverse() * Vector3(offset.x, offset.y, 0) + Vector3.UP * reach * 0.5
			materials.append(streak_material)
		plume.hide()
		exhaust.append(plume)
		exhaust_materials.append(materials)
		return
	if hull.id == Catalog.PLAYER_FRIGATE or hull.id == Catalog.TRAMP_FREIGHTER:
		shader_material = ShaderMaterial.new()
		shader_material.set_shader_parameter("plume_length", reach)
		# Cold-gas thruster: a pale puff that widens as it leaves the nozzle.
		shader_material.shader = preload("res://cold_gas.gdshader")
		cone.bottom_radius = width * zoom * 0.45
		cone.top_radius = width * zoom * 2.4
		# Bright cyan gas core right at the nozzle, inside the white puff.
		var core := CylinderMesh.new()
		core.height = reach * 0.4
		core.bottom_radius = width * zoom * 0.42
		core.top_radius = width * zoom * 0.12
		var core_material := ShaderMaterial.new()
		core_material.shader = preload("res://rcs_core.gdshader")
		core_material.set_shader_parameter("plume_length", reach * 0.4)
		core.material = core_material
		var core_jet := MeshInstance3D.new()
		core_jet.mesh = core
		core_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.add_child(core_jet)
		core_jet.position.y = reach * 0.2
		materials.append(core_material)
		cone.material = shader_material
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("#74eeff")
		cone.bottom_radius = width * zoom
		cone.top_radius = 0
		cone.material = material
	jet.mesh = cone
	plume.add_child(jet)
	jet.position.y = reach * 0.5
	plume.hide()
	if shader_material:
		materials.append(shader_material)
	exhaust.append(plume)
	exhaust_materials.append(materials)

func build_course() -> void:
	var points := [Vector2(-4.8, 7), Vector2(3, -3), Vector2(-3, -10), Vector2(4, -18),
		Vector2(-5, -26), Vector2(2, -34), Vector2(12, -30), Vector2(17, -22),
		Vector2(14, -5), Vector2(10, 5), Vector2(-21, 5), Vector2(21, 16)]
	for i in range(points.size()):
		var rock := StaticBody3D.new()
		add_child(rock)
		rock.position = Vector3(points[i].x, 0, points[i].y)
		var radius := 2.15 - 0.30 * (i % 3)
		if i >= 10:
			radius = 4.8 if i == 10 else 3.3
		gravity_sources[rock] = radius
		var collider := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = radius
		cylinder.height = radius * 2
		collider.shape = cylinder
		rock.add_child(collider)
		var mesh := SphereMesh.new()
		mesh.radial_segments = 7
		mesh.rings = 3
		mesh.radius = radius
		mesh.height = radius * 1.65
		var surface := MeshInstance3D.new()
		surface.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#89909d")
		surface.material_override = material
		surface.rotation.y = i * 0.76
		rock.add_child(surface)
		block(rock, Vector3.UP * radius * 0.8, Vector3(0.38, 0.32, 0.38), Color.AQUAMARINE)

func _ready() -> void:
	add_mood_lights(self)
	add_child(ship)
	ship.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	apply_hull()
	build_ship_visual(ship, hull)
	turrets = build_weapon_mounts(ship, hull)
	if hull.id == Catalog.PLAYER_FRIGATE or hull.id == Catalog.TRAMP_FREIGHTER:
		var nozzles := Catalog.patrol_nozzles(length_m, beam_m) if hull.id == Catalog.PLAYER_FRIGATE \
			else Catalog.tramp_nozzles(length_m, beam_m)
		for nozzle in nozzles:
			add_exhaust(nozzle.at, nozzle.direction, nozzle.plume, nozzle.radius * (0.5 if nozzle.direction == Vector3.BACK else 0.38), nozzle.direction == Vector3.BACK)
	else:
		add_exhaust(Vector3.BACK * length_m / 2, Vector3.BACK, 1.2)
		add_exhaust(Vector3.FORWARD * length_m / 2, Vector3.FORWARD, 0.7)
		add_exhaust(Vector3(-beam_m / 2, 0, length_m / 4), Vector3.LEFT, 0.65)
		add_exhaust(Vector3(beam_m / 2, 0, length_m / 4), Vector3.RIGHT, 0.65)
	build_level()
	build_space_background()
	add_child(mission_audio)
	mission_audio.stream = docking_sound()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = (32.0 if mouse_flight else 22.0) * zoom
	camera.far = 200.0 * zoom
	camera.make_current()
	var hud := CanvasLayer.new()
	add_child(hud)
	hud.add_child(status)
	status.position = Vector2(20, 10)
	hud.add_child(mission_hint)
	mission_hint.position = Vector2(20, 32)
	mission_hint.add_theme_font_size_override("font_size", 14)
	mission_hint.modulate = Color("#c0d3e4")
	mission_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var reset := restart_button
	hud.add_child(reset)
	reset.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	reset.offset_left = -120
	reset.offset_right = -12
	reset.offset_top = 12
	reset.offset_bottom = 64
	reset.text = "Neustart  R"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(restart)
	var level := hangar_button
	hud.add_child(level)
	level.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	level.offset_left = -424 if DisplayServer.is_touchscreen_available() else -272
	level.offset_right = level.offset_left + 144
	level.offset_top = 12
	level.offset_bottom = 64
	level.text = "Hangar  L"
	level.focus_mode = Control.FOCUS_NONE
	level.pressed.connect(open_scene_select)
	get_tree().set_quit_on_go_back(false)
	hud.add_child(controls)
	hud.move_child(controls, 0)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.primary_action.connect(fire)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(ring)
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.draw.connect(draw_ring)
	hud.add_child(lock_button)
	lock_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	lock_button.offset_left = -120
	lock_button.offset_right = -12
	lock_button.offset_top = 72
	lock_button.offset_bottom = 124
	lock_button.text = "Ziel  Q"
	lock_button.focus_mode = Control.FOCUS_NONE
	lock_button.pressed.connect(cycle_target)
	get_window().focus_exited.connect(controls.clear)
	if DisplayServer.is_touchscreen_available():
		calibrate_tilt(true)
		get_window().focus_entered.connect(calibrate_tilt.bind(true))
		var calibrate := Button.new()
		hud.add_child(calibrate)
		calibrate.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		calibrate.offset_left = -272
		calibrate.offset_right = -128
		calibrate.offset_top = 12
		calibrate.offset_bottom = 64
		calibrate.text = "Grundhaltung"
		calibrate.focus_mode = Control.FOCUS_NONE
		calibrate.pressed.connect(calibrate_tilt)


	restart()

func restart() -> void:
	ship.position = START
	ship.rotation = Vector3.ZERO
	yaw_rate = 0
	bank_angle = 0
	target_heading = 0
	full_turn = false
	overload_time = 0
	ship.velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	elapsed = 0
	velocity_history.clear()
	position_history.clear()
	log_event("restart level=%s" % scene_file_path.get_file())
	mission_audio.stop()
	controls.clear()
	for shot in shots:
		shot.queue_free()
	shots.clear()
	locked = null
	fire_cooldown = 0
	for turret in turrets:
		turret.rotation.y = turret.get_meta("center")
		sync_barrel_collider(turret)
	reset_level()
	update_camera()
	lock_button.visible = not targets().is_empty()
	ring.show()
	ring.queue_redraw()

# --- Level hooks: overridden by other levels (see testgelaende.gd). ---

func build_level() -> void:
	build_course()
	var station := block(self, Vector3(-6, -0.9, 10), Vector3(7, 1.2, 9), Color.SLATE_GRAY)
	gravity_sources[station] = 3.8
	station.create_trimesh_collision()
	for z in range(7, 14, 2):
		block(self, Vector3(-2.7, -0.25, z), Vector3(0.45, 0.12, 0.75), Color.GOLD)
	for pos in [Vector3(-3, 0, 0), Vector3(4, 0, -8)]:
		var buoy := block(self, pos, Vector3(0.55, 1.6, 0.55), Color.AQUAMARINE)
		gravity_sources[buoy] = 0.45
	build_recovery_objects()

func reset_level() -> void:
	recovery = Recovery.INTERCEPT
	capture_time = 0
	update_cargo_drift()
	carried_cargo.hide()
	dock_guides.hide()
	cargo.show()

func update_level(dt: float) -> void:
	update_recovery(dt)

func extra_mass() -> float:
	return CARGO_MASS_KG if recovery == Recovery.RETURN else 0.0

func open_scene_select() -> void:
	get_tree().change_scene_to_file(SCENE_SELECT)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		open_scene_select()

# Flight values from the hull chosen in the scene picker.
func apply_hull() -> void:
	Session.load_settings()
	home_pitch_deg = Session.tilt.home_pitch
	neutral_pitch = deg_to_rad(home_pitch_deg)
	hull = Catalog.build(Session.hull_id, Session.nav_thrusters, Session.loaded)
	mass_kg = hull.mass
	length_m = hull.length
	beam_m = hull.beam
	thrust_n = hull.thrust
	reverse_force_n = hull.reverse
	lateral_force_n = hull.lateral
	hull_torque = hull.torque
	hull_inertia = hull.inertia
	max_turn_deg = hull.max_turn_deg
	cruise_speed_mps = hull.cruise
	max_speed_mps = hull.max_speed
	zoom = pow(length_m / 2.8, 0.65)
	# Heavy hulls keep their momentum: passive drift loss scales with thrust/mass.
	passive_damping *= Session.damping_percent / 100.0 * clampf(thrust_n / mass_kg / 5.0, 0.15, 1.0)
	log_event("hull %s mass=%.0f" % [hull.id, mass_kg])

# Make flat-shaded hull plating from a clockwise outline seen from above.
func hull_plate(parent: PhysicsBody3D, outline: PackedVector2Array, dimensions: Vector3, pos: Vector3,
		color: Color, bevel := 0.84) -> void:
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for point in outline:
		lower.append(Vector3(point.x * dimensions.x, -dimensions.y * 0.5, point.y * dimensions.z))
		upper.append(Vector3(point.x * dimensions.x * bevel, dimensions.y * 0.5, point.y * dimensions.z * bevel))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, upper.size() - 1):
		for vertex in [upper[0], upper[i], upper[i + 1], lower[0], lower[i + 1], lower[i]]:
			surface.add_vertex(vertex)
	for i in range(outline.size()):
		var next := (i + 1) % outline.size()
		for vertex in [lower[i], lower[next], upper[next], lower[i], upper[next], upper[i]]:
			surface.add_vertex(vertex)
	surface.generate_normals()
	var panel := MeshInstance3D.new()
	panel.mesh = surface.commit()
	panel.material_override = hull_material(color)
	parent.add_child(panel)
	panel.position = pos
	# Both the solver and the rendered panel use the same beveled outline.
	var collider := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = lower + upper
	collider.shape = shape
	parent.add_child(collider)
	collider.position = pos

func ship_light(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var lamp := block(parent, pos, size, color)
	(lamp.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func ship_collider(body: PhysicsBody3D, pos: Vector3, size: Vector3) -> CollisionShape3D:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = pos
	body.add_child(collider)
	return collider

func build_patrol_frigate(body: PhysicsBody3D, platform: Dictionary) -> void:
	var length := float(platform.length)
	var beam := float(platform.beam)
	var outline := PackedVector2Array(Catalog.PATROL_OUTLINE)
	var armor := Color("#6a8195")
	var pale_armor := Color("#b7c6ca")
	var dark := Color("#26384a")
	var stripe := Color("#61b6af")
	hull_plate(body, outline, Vector3(beam, 2.8, length), Vector3(0, -0.5, 0), dark, 0.94)
	hull_plate(body, outline, Vector3(beam * 0.92, 0.92, length * 0.96), Vector3(0, 1.0, -0.15), armor, 0.94)
	hull_plate(body, outline, Vector3(beam * 0.37, 1.2, length * 0.58),
		Vector3(0, 1.55, -length * 0.03), Color("#4b657a"), 0.87)
	hull_plate(body, outline, Vector3(beam * 0.33, 1.95, length * 0.16),
		Vector3(0, 2.0, -length * 0.27), pale_armor, 0.74)
	block(body, Vector3(0, 2.79, -length * 0.294), Vector3(beam * 0.24, 0.42, 2.0), Color("#173a52"))
	for window in [-1, 0, 1]:
		ship_light(body, Vector3(window * 1.03, 3.02, -length * 0.30), Vector3(0.69, 0.10, 0.63), Color("#86cde9"))
	for side in [-1, 1]:
		var armor_rail := Vector3(side * beam * 0.366, 1.50, length * 0.03)
		hull_plate(body, outline, Vector3(beam * 0.18, 0.76, length * 0.58), armor_rail, pale_armor, 0.82)
		block(body, armor_rail + Vector3(0, 0.38, -length * 0.095), Vector3(beam * 0.13, 0.19, 3.0), stripe)
		var radiator := Vector3(side * beam * 0.225, 1.48, length * 0.43)
		block(body, radiator, Vector3(beam * 0.28, 0.45, length * 0.11), dark)
		for fin in [-1, 0, 1]:
			block(body, radiator + Vector3(fin * 1.18, 0.33, 0.1), Vector3(0.38, 0.28, 3.7), armor)
		var nav_color := Color("#ef8580") if side < 0 else Color("#81dec0")
		ship_light(body, Vector3(side * beam * 0.45, 0.92, length * 0.04), Vector3(0.60, 0.23, 1.09), nav_color)
		ship_light(body, Vector3(side * beam * 0.20, 1.29, -length * 0.422),
			Vector3(0.48, 0.10, 1.64), Color("#cadfeb"))
	for panel_index in range(3):
		var z := 0.6 + panel_index * 3.0
		block(body, Vector3(0, 2.23, z), Vector3(4.0, 0.23, 2.6), dark)
		block(body, Vector3(0, 2.38, z - 0.5), Vector3(2.8, 0.08, 0.31), armor)
	for mount: Vector4 in Catalog.weapon_mounts(platform.id):
		var socket := Vector3(mount.x * beam, 1.66, mount.y * length)
		block(body, socket, Vector3(3.1, 0.54, 2.9), dark)
		ship_light(body, socket + Vector3(-1.25, 0.29, 0), Vector3(0.19, 0.08, 1.17), stripe)
	for nozzle in Catalog.patrol_nozzles(length, beam):
		if nozzle.direction == Vector3.BACK:
			build_drive_cluster(body, nozzle.at)
		else:
			build_patrol_nozzle(body, nozzle)

# Starter freighter: a worn, boxy tramp hauler with containers strapped along
# both sides of the spine and one oversized gun clamped on top of it.
const TRAMP_DECK := 1.9
const TRAMP_GUN_HEIGHT := 3.1

func build_tramp_freighter(body: PhysicsBody3D, platform: Dictionary) -> void:
	var length := float(platform.length)
	var beam := float(platform.beam)
	var outline := PackedVector2Array(Catalog.TRAMP_OUTLINE)
	var dark := Color("#2b3036")
	var plating := Color("#8d8064")
	var worn := Color("#5d5a52")
	var hazard := Color("#d9a43a")
	hull_plate(body, outline, Vector3(beam, 3.0, length), Vector3(0, -0.4, 0), dark, 0.94)
	hull_plate(body, outline, Vector3(beam * 0.9, 0.8, length * 0.94), Vector3(0, 1.5, 0), plating, 0.95)
	# Blunt bow bumper and keel spine under the gun.
	block(body, Vector3(0, 0.6, -length * 0.5), Vector3(beam * 0.66, 1.6, 1.1), worn)
	block(body, Vector3(0, TRAMP_DECK + 0.25, -length * 0.08), Vector3(2.6, 0.5, length * 0.62), worn)
	for side in [-1, 1]:
		block(body, Vector3(side * beam * 0.36, 0.6, -length * 0.5 - 0.3), Vector3(beam * 0.12, 0.5, 0.5), hazard)
		# Side rails and a hazard stripe along each flank.
		block(body, Vector3(side * beam * 0.49, 0.9, 0), Vector3(0.5, 0.7, length * 0.8), worn)
		block(body, Vector3(side * beam * 0.495, 0.95, -length * 0.3), Vector3(0.52, 0.3, length * 0.14), hazard)
		var nav_color := Color("#ef8580") if side < 0 else Color("#81dec0")
		ship_light(body, Vector3(side * beam * 0.5, 1.2, length * 0.1), Vector3(0.3, 0.25, 1.0), nav_color)
		# Lateral jet pods.
		block(body, Vector3(side * beam * 0.47, 0.4, length * 0.05), Vector3(1.2, 1.4, 1.8), dark)
	# Containers from the cargo modules, in mismatched colours.
	var cargo_dimensions := Catalog.cargo_size(beam, length)
	var colors := [Color("#8c4b32"), Color("#3d6e74"), Color("#6d7377"), Color("#7b6a3a")]
	var index := 0
	for module in platform.modules:
		if module.kind != Catalog.Kind.CARGO:
			continue
		var at := Vector3(module.pos.x, TRAMP_DECK + 1.1, -module.pos.y)
		var size := Vector3(cargo_dimensions.x * 0.95, 2.2, cargo_dimensions.y * 0.92)
		block(body, at, size, colors[index % colors.size()])
		ship_collider(body, at, size)
		for rib in [-1, 1]:
			block(body, at + Vector3(0, 0.15, size.z * 0.36 * rib), Vector3(size.x * 1.03, 2.1, 0.18), worn)
		index += 1
	# Bridge block at the stern, windows facing the bow.
	var bridge := Vector3(0, TRAMP_DECK + 1.5, length * 0.35)
	block(body, bridge, Vector3(beam * 0.4, 3.0, length * 0.12), plating)
	block(body, bridge + Vector3(0, 1.75, 0.4), Vector3(beam * 0.3, 0.5, length * 0.08), worn)
	for window in [-1, 0, 1]:
		ship_light(body, bridge + Vector3(window * 1.3, 0.8, -length * 0.061), Vector3(0.9, 0.35, 0.1), Color("#ffd99a"))
	ship_light(body, bridge + Vector3(0, 2.15, 0.4), Vector3(0.3, 0.3, 0.3), Color("#ff6b5a"))
	# Engine housing with two salvaged bells.
	var nozzle: Dictionary = Catalog.tramp_nozzles(length, beam)[0]
	var at_drive: Vector3 = nozzle.at
	block(body, at_drive + Vector3(0, 0, -1.3), Vector3(beam * 0.5, 3.0, 2.6), dark)
	block(body, at_drive + Vector3(0, 1.6, -1.4), Vector3(beam * 0.52, 0.2, 2.8), hazard)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	set_drive_glow(glow, 0.0)
	if body == ship:
		drive_glow = glow
	for offset: Vector2 in TRAMP_BELLS:
		var bell_at := at_drive + Vector3(offset.x, offset.y, 0)
		build_patrol_nozzle(body, {"at": bell_at, "direction": Vector3.BACK, "radius": 1.25})
		var core := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.95
		disc.bottom_radius = disc.top_radius
		disc.height = 0.04
		disc.radial_segments = 16
		core.mesh = disc
		core.material_override = glow
		body.add_child(core)
		core.position = bell_at - Vector3.BACK * 0.12
		core.rotation.x = PI / 2

# The big fixed gun: long barrel along the spine, sticking out past the bow,
# held by welded brackets. Returns the turret node fire() launches from.
func build_bow_gun(body: PhysicsBody3D, platform: Dictionary, mount: Vector4) -> Node3D:
	var length := float(platform.length)
	var dark := Color("#2b3036")
	var gunmetal := Color("#4c5257")
	var hazard := Color("#d9a43a")
	var turret := Node3D.new()
	body.add_child(turret)
	turret.position = Vector3(0, TRAMP_GUN_HEIGHT, mount.y * length)
	turret.set_meta("center", 0.0)
	turret.set_meta("arc", 0.0)
	var barrel_length := length * 0.5 + 6.0 + turret.position.z
	turret.set_meta("muzzle", barrel_length)
	# Breech, ammo box and recoil cylinders behind the mount.
	block(turret, Vector3(0, 0, 2.4), Vector3(2.3, 1.7, 5.0), gunmetal)
	block(turret, Vector3(1.75, -0.2, 2.8), Vector3(1.2, 1.2, 2.6), Color("#5d6b3d"))
	for side in [-1, 1]:
		block(turret, Vector3(side * 0.85, 0.55, -1.2), Vector3(0.35, 0.35, 4.0), dark)
	var barrel_center := Vector3.FORWARD * barrel_length * 0.5
	var barrel_size := Vector3(0.95, 0.95, barrel_length)
	block(turret, barrel_center, barrel_size, gunmetal)
	# Clamp rings, muzzle brake.
	for ring_index in range(4):
		block(turret, Vector3.FORWARD * (2.0 + ring_index * barrel_length * 0.22), Vector3(1.35, 1.35, 0.5), hazard if ring_index == 0 else dark)
	block(turret, Vector3.FORWARD * (barrel_length - 0.7), Vector3(1.6, 1.2, 1.5), dark)
	# Welded brackets down to the deck.
	for z in [0.5, -4.5]:
		block(body, Vector3(0, (TRAMP_DECK + TRAMP_GUN_HEIGHT) * 0.5 + 0.2, turret.position.z + z),
			Vector3(1.8, TRAMP_GUN_HEIGHT - TRAMP_DECK, 0.6), dark)
	var collider := ship_collider(body, Vector3.ZERO, barrel_size)
	turret.set_meta("barrel_collider", collider)
	turret.set_meta("barrel_center", barrel_center)
	sync_barrel_collider(turret)
	return turret

func build_patrol_nozzle(body: Node3D, nozzle: Dictionary) -> void:
	var at: Vector3 = nozzle.at
	var direction: Vector3 = nozzle.direction
	var radius: float = nozzle.radius
	for rim in [false, true]:
		var tube := CylinderMesh.new()
		tube.top_radius = radius * (0.78 if rim else 1.16)
		tube.bottom_radius = radius * (0.84 if rim else 1.0)
		tube.height = 0.26 if rim else radius * 1.04
		tube.radial_segments = 12
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#58bcda") if rim else Color("#263a4d")
		material.metallic = 0.1 if rim else 0.65
		if rim:
			material.emission_enabled = true
			material.emission = Color("#3f9dff")
			material.emission_energy_multiplier = 1.6
		tube.material = material
		var part := MeshInstance3D.new()
		part.mesh = tube
		body.add_child(part)
		part.position = at - direction * (0.05 if rim else tube.height * 0.5)
		part.quaternion = Quaternion(Vector3.UP, direction)

# Main drive: a 3 × 2 bank of small bells in a dark housing instead of one
# big bell. Offsets are seen from behind (x starboard, y up).
const DRIVE_BELLS := [Vector2(-1.9, -0.75), Vector2(0, -0.75), Vector2(1.9, -0.75),
	Vector2(-1.9, 0.75), Vector2(0, 0.75), Vector2(1.9, 0.75)]
const DRIVE_BELL_RADIUS := 0.74
# Starter freighter: two big salvaged bells side by side.
const TRAMP_BELLS := [Vector2(-1.7, 0), Vector2(1.7, 0)]

func drive_bells() -> Array:
	return TRAMP_BELLS if hull.id == Catalog.TRAMP_FREIGHTER else DRIVE_BELLS
# Shared by the player's bells so thrust can light them (see show_nozzles).
var drive_glow: StandardMaterial3D

func build_drive_cluster(body: PhysicsBody3D, at: Vector3) -> void:
	block(body, at + Vector3(0, 0, -1.0), Vector3(6.2, 3.1, 2.0), Color("#1d2833"))
	block(body, at + Vector3(0, 1.62, -1.1), Vector3(6.5, 0.16, 2.2), Color("#4b657a"))
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	set_drive_glow(glow, 0.0)
	if body == ship:
		drive_glow = glow
	for offset: Vector2 in DRIVE_BELLS:
		var bell_at := at + Vector3(offset.x, offset.y, 0)
		build_patrol_nozzle(body, {"at": bell_at, "direction": Vector3.BACK, "radius": DRIVE_BELL_RADIUS})
		var core := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = DRIVE_BELL_RADIUS * 0.72
		disc.bottom_radius = disc.top_radius
		disc.height = 0.04
		disc.radial_segments = 14
		core.mesh = disc
		core.material_override = glow
		body.add_child(core)
		core.position = bell_at - Vector3.BACK * 0.12
		core.rotation.x = PI / 2

# Bell throats: a faint blue pilot glow at rest, white-blue and blooming at
# full thrust, hotter still in cruise and boost.
func set_drive_glow(material: StandardMaterial3D, power: float) -> void:
	var throttle := clampf(power, 0.0, 1.0)
	var heat := clampf(power - 1.0, 0.0, 1.0)
	var color := Color("#0e2a63").lerp(Color("#bfe6ff"), throttle).lerp(Color.WHITE, heat * 0.6)
	material.albedo_color = color * lerpf(1.0, 2.6, throttle) * (1.0 + heat * 0.6)

func build_ship_visual(body: PhysicsBody3D, platform: Dictionary, hostile := false) -> void:
	if platform.id == Catalog.PLAYER_FRIGATE:
		build_patrol_frigate(body, platform)
		return
	if platform.id == Catalog.TRAMP_FREIGHTER:
		build_tramp_freighter(body, platform)
		return
	var length_m := float(platform.length)
	var beam_m := float(platform.beam)
	var height := 0.65 * sqrt(length_m / 2.8)
	var accent := Color("#de785a") if hostile else Color("#4dcde0")
	var plating := Color("#b2b1ad") if hostile else Color("#b5c8d1")
	var dark := Color("#293743")
	var glass := Color("#163b52")
	var bow := PackedVector2Array(Catalog.BOW_OUTLINE)
	var footprint := Catalog.hull_footprint(platform.role, length_m, beam_m)
	var swept_wing := PackedVector2Array([Vector2(-0.24, -0.5), Vector2(0.24, -0.5),
		Vector2(0.5, 0.25), Vector2(0.45, 0.5), Vector2(-0.45, 0.5), Vector2(-0.5, 0.25)])
	var fighter: bool = platform.role == "fighter"
	if fighter:
		var wing_length := 0.63
		match platform.id:
			"light_fighter":
				wing_length = 0.46
			"heavy_fighter":
				wing_length = 0.76
		hull_plate(body, swept_wing, Vector3(beam_m, height * 0.42, length_m * wing_length),
			Vector3(0, -height * 0.05, length_m * 0.10), dark, 0.93)
		hull_plate(body, bow, Vector3(footprint.x, height, footprint.y), Vector3.ZERO, plating)
		hull_plate(body, bow, Vector3(beam_m * 0.29, height * 0.54, length_m * 0.35),
			Vector3(0, height * 0.48, -length_m * 0.19), glass, 0.8)
		ship_light(body, Vector3(0, height * 0.76, -length_m * 0.21),
			Vector3(beam_m * 0.16, height * 0.03, length_m * 0.085), Color("#8ae4ff"))
	else:
		hull_plate(body, bow, Vector3(footprint.x, height, footprint.y), Vector3.ZERO, dark, 0.93)
		hull_plate(body, bow, Vector3(beam_m * 0.65, height * 1.14, length_m * 0.22),
			Vector3(0, height * 0.18, -length_m * 0.38), plating)
		block(body, Vector3(0, height * 0.75, -length_m * 0.365),
			Vector3(beam_m * 0.38, height * 0.24, length_m * 0.08), glass)
		for window in [-1, 0, 1]:
			ship_light(body, Vector3(window * beam_m * 0.105, height * 0.88, -length_m * 0.381),
				Vector3(beam_m * 0.065, height * 0.03, length_m * 0.027), Color("#a7eaff"))
		block(body, Vector3(0, height * 0.49, length_m * 0.05),
			Vector3(beam_m * 0.13, height * 0.24, length_m * 0.51), plating)

	if platform.role == "frigate":
		hull_plate(body, bow, Vector3(beam_m * 0.92, height * 1.16, length_m * 0.68),
			Vector3(0, 0, length_m * 0.04), plating, 0.88)
		for side in [-1, 1]:
			var shoulder := Vector3(side * beam_m * 0.34, height * 0.43, length_m * 0.05)
			hull_plate(body, bow, Vector3(beam_m * 0.17, height * 0.45, length_m * 0.45), shoulder, dark)
			ship_light(body, shoulder + Vector3(0, height * 0.25, length_m * 0.07),
				Vector3(beam_m * 0.034, height * 0.05, length_m * 0.23), accent)

	for side in [-1, 1]:
		var engine_pos := Vector3(side * beam_m * 0.28, 0, length_m * 0.34)
		hull_plate(body, bow, Vector3(beam_m * 0.24, height * 0.76, length_m * 0.28), engine_pos, plating)
		var nozzle := Vector3(engine_pos.x, height * 0.14, length_m * 0.472)
		var nozzle_size := Vector3(beam_m * 0.22, height * 0.58, length_m * 0.055)
		block(body, nozzle, nozzle_size, dark)
		ship_collider(body, nozzle, nozzle_size)
		ship_light(body, nozzle + Vector3(0, height * 0.296, length_m * 0.012),
			Vector3(beam_m * 0.14, height * 0.06, length_m * 0.038), Color("#66ddff"))
		var stripe := Vector3(side * beam_m * 0.38, height * 0.22, length_m * 0.22)
		block(body, stripe, Vector3(beam_m * 0.13, height * 0.17, length_m * 0.24), accent)
		var nav_color := Color("#ff806d") if side < 0 else Color("#75ffbc")
		ship_light(body, stripe + Vector3(side * beam_m * 0.027, height * 0.096, 0),
			Vector3(beam_m * 0.057, height * 0.055, length_m * 0.052), nav_color)

	var cargo_dimensions := Catalog.cargo_size(beam_m, length_m)
	var cargo_length := cargo_dimensions.y
	for module in platform.modules:
		var at := Vector3(module.pos.x, 0, -module.pos.y)
		match module.kind:
			Catalog.Kind.CARGO:
				var pallet := Vector3(cargo_dimensions.x, height * 0.8, cargo_length)
				var pallet_center := at + Vector3.UP * height * 0.18
				ship_collider(body, pallet_center, pallet)
				var cargo_color := accent if module.get("loaded", false) else Color("#526574")
				block(body, pallet_center, pallet, cargo_color)
				for strap in [-1, 1]:
					block(body, at + Vector3(0, height * 0.6, cargo_length * 0.3 * strap),
						Vector3(pallet.x * 1.04, height * 0.065, cargo_length * 0.1), plating)
			Catalog.Kind.RCS:
				var mount_x := clampf(at.x, -beam_m * 0.19, beam_m * 0.19)
				block(body, Vector3(mount_x, height * 0.48, at.z),
					Vector3(beam_m * 0.08, height * 0.16, length_m * 0.065), dark)
			Catalog.Kind.ARMOR:
				hull_plate(body, bow, Vector3(beam_m * 0.23, height * 0.34, length_m * 0.39),
					at + Vector3.UP * height * 0.3, Color.SLATE_GRAY)

func build_recovery_objects() -> void:
	cargo = Node3D.new()
	add_child(cargo)
	block(cargo, Vector3.ZERO, Vector3(1.8, 1, 1.2), Color.CORAL)
	block(cargo, Vector3(0, 0.51, 0), Vector3(1.9, 0.12, 0.24), Color("#ffd794"))
	cargo_beacon = block(cargo, Vector3(0, 0.66, 0), Vector3(0.42, 0.20, 0.42), Color.WHITE)
	var beacon_material := cargo_beacon.material_override as StandardMaterial3D
	beacon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_material.albedo_color = Color("#ffdd89")
	gravity_sources[cargo] = 0.9
	carried_cargo = block(ship, Vector3(0, 0.58, 0.65), Vector3(0.9, 0.45, 0.75), Color.CORAL)

	dock_guides = Node3D.new()
	add_child(dock_guides)
	dock_guides.position = START
	for x in [-1.75, 1.75]:
		for z in [-1.75, 1.75]:
			var corner := Vector3(x, -0.24, z)
			block(dock_guides, corner - Vector3(signf(x) * 0.32, 0, 0), Vector3(0.64, 0.1, 0.10), Color.AQUAMARINE)
			block(dock_guides, corner - Vector3(0, 0, signf(z) * 0.32), Vector3(0.10, 0.1, 0.64), Color.AQUAMARINE)

func docking_sound() -> AudioStreamWAV:
	var pcm := PackedByteArray()
	var sample_rate := 22050
	pcm.resize(2 * sample_rate / 4)
	for i in range(pcm.size() / 2):
		var t := float(i) / sample_rate
		var note_time := fmod(t, 0.125)
		var envelope := sin(PI * note_time / 0.125)
		var frequency := 520.0 if t < 0.125 else 780.0
		pcm.encode_s16(i * 2, roundi(sin(TAU * frequency * note_time) * envelope * 6000))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = sample_rate
	sound.data = pcm
	return sound

func update_cargo_drift() -> void:
	var phase := elapsed * 0.32
	cargo.position = CARGO_START + Vector3(3.4 * sin(phase), 0, 2.2 * sin(phase * 0.5))
	cargo_velocity = Vector3(1.088 * cos(phase), 0, 0.352 * cos(phase * 0.5))
	cargo_beacon.visible = fmod(elapsed, 0.9) < 0.42

func update_recovery(dt: float) -> void:
	match recovery:
		Recovery.INTERCEPT:
			update_cargo_drift()
			var distance := ship.position.distance_to(cargo.position)
			var relative_velocity := cargo_velocity - velocity
			if distance <= CAPTURE_RADIUS and relative_velocity.length() <= CAPTURE_SPEED:
				capture_time += dt
				if capture_time >= CAPTURE_HOLD:
					recovery = Recovery.RETURN
					velocity = (velocity * mass_kg + cargo_velocity * CARGO_MASS_KG) / (mass_kg + CARGO_MASS_KG)
					cargo.hide()
					carried_cargo.show()
					dock_guides.show()
					mission_audio.play()
			else:
				capture_time = 0
			status.text = "Fracht abfangen  ·  %.0f m" % distance
			mission_hint.text = "Schlepper: Container verloren. Gleich seinen Drift an." if distance > 9.0 else "Relativtempo %.1f m/s  ·  Ziel ≤ %.1f m/s" % [relative_velocity.length(), CAPTURE_SPEED]
			if capture_time > 0:
				mission_hint.text = "Greifer koppelt  ·  %d %%" % mini(100, roundi(100 * capture_time / CAPTURE_HOLD))
			controls.show_recovery_target(camera.unproject_position(cargo.position), screen_motion(relative_velocity), Color("#ffd794"), distance <= 9.0)
		Recovery.RETURN:
			var distance := ship.position.distance_to(START)
			status.text = "Fracht zum Dock bringen  ·  %.0f m" % distance
			mission_hint.text = "Fracht an Bord  ·  +%.0f kg" % CARGO_MASS_KG if distance > 9.0 else "Tempo %.1f m/s  ·  Dock ≤ %.1f m/s" % [velocity.length(), DOCK_SPEED]
			controls.show_recovery_target(camera.unproject_position(START), Vector2.ZERO, Color.AQUAMARINE, false)
			if distance <= DOCK_RADIUS and velocity.length() <= DOCK_SPEED:
				recovery = Recovery.DELIVERED
				carried_cargo.hide()
				mission_audio.play()
		Recovery.DELIVERED:
			status.text = "✓ Bergung abgeschlossen"
			mission_hint.text = "Station: Fracht übernommen. Gute Arbeit."
			controls.hide_recovery_target()

func screen_motion(motion: Vector3) -> Vector2:
	return Vector2(motion.dot(camera.basis.x), -motion.dot(camera.basis.y))

var sky_material: ShaderMaterial
var space_dust := preload("res://space_dust.gd").new()
var hull_flow := preload("res://hull_flow.gd").new()

# Night-blue mood: a cool key light from ahead-left and a faint blue rim from
# behind, so hull edges catch light and the emissive parts carry the scene.
static func add_mood_lights(parent: Node) -> void:
	var sun := DirectionalLight3D.new()
	parent.add_child(sun)
	sun.rotation_degrees = Vector3(-55, -25, 0)
	sun.light_color = Color("#d4e2ff")
	sun.light_energy = 0.6
	var rim := DirectionalLight3D.new()
	parent.add_child(rim)
	rim.rotation_degrees = Vector3(-20, 160, 0)
	rim.light_color = Color("#3d7dff")
	rim.light_energy = 0.4

static func mood_environment() -> Environment:
	var environment := Environment.new()
	# Ambient and reflections come from a lighting-only sky; the visible backdrop
	# stays the canvas layer (BG_CANVAS), so this sky is never drawn.
	var light_sky := ShaderMaterial.new()
	light_sky.shader = preload("res://space_light.gdshader")
	environment.sky = Sky.new()
	environment.sky.sky_material = light_sky
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_256
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Filmic over AgX: AgX dulls the unshaded plumes unless every emissive is
	# pushed into HDR (compared with tools/ship_preview --tonemap=agx).
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	# Bloom only for what outshines lit hull: nozzles, lamps, plumes.
	environment.glow_enabled = true
	environment.glow_intensity = 0.9
	environment.glow_strength = 1.1
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	return environment

func build_space_background() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = mood_environment()
	environment.environment.background_mode = Environment.BG_CANVAS
	environment.environment.background_canvas_max_layer = -1
	add_child(environment)

	var background := CanvasLayer.new()
	background.layer = -1
	add_child(background)
	var sky := ColorRect.new()
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_material = ShaderMaterial.new()
	sky_material.shader = preload("res://space_background.gdshader")
	sky.material = sky_material
	background.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(space_dust)
	add_child(hull_flow)

func pointer_in_view() -> bool:
	# The pad steers the hull directly: no pointer, no camera look-ahead.
	if pad_active:
		return false
	return mouse_flight and get_window().has_focus() and get_viewport().get_visible_rect().has_point(get_viewport().get_mouse_position())

func flight_plane_point(pixel: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(pixel)
	var ray := camera.project_ray_normal(pixel)
	return origin + ray * ((ship.position.y - origin.y) / ray.y)

func camera_offset() -> Vector3:
	return Vector3(0, 33, 19) * zoom

func camera_look_ahead() -> Vector3:
	var center := get_viewport().get_visible_rect().get_center()
	var lead := (flight_plane_point(get_viewport().get_mouse_position()) - flight_plane_point(center)) * POINTER_LOOK_AHEAD
	return lead.limit_length(camera.size * POINTER_LOOK_MAX)

# Stick with a radial deadzone, rescaled to 0..1 past it. Screen axes (y down).
func pad_stick(x_axis: JoyAxis, y_axis: JoyAxis, deadzone := 0.18, curve := 1.0) -> Vector2:
	var raw := Vector2(Input.get_joy_axis(pad_device, x_axis), Input.get_joy_axis(pad_device, y_axis))
	var length := raw.length()
	if length < deadzone:
		return Vector2.ZERO
	return raw / length * pow(minf(1.0, (length - deadzone) / (1.0 - deadzone)), maxf(curve, 0.1))

# Right trigger travel past a small deadzone, 0..1.
func pad_throttle() -> float:
	var travel := clampf(inverse_lerp(pad_trigger_deadzone, 1.0, Input.get_joy_axis(pad_device, JOY_AXIS_TRIGGER_RIGHT)), 0.0, 1.0)
	return pow(travel, maxf(pad_trigger_curve, 0.1))

# Reverse thrust from the pad (levels with LT reverse override this).
func pad_reverse_input() -> float:
	return 0.0

func pad_trigger(axis: JoyAxis) -> bool:
	return Input.get_joy_axis(pad_device, axis) > PAD_TRIGGER

func pad_held(button: JoyButton) -> bool:
	return pad_active and Input.is_joy_button_pressed(pad_device, button)

# Stick or trigger motion hands control to the pad; a real mouse move takes it back.
func update_input_device() -> void:
	var mouse := get_viewport().get_mouse_position()
	if last_mouse != Vector2.INF and mouse.distance_squared_to(last_mouse) > 25.0:
		pad_active = false
	last_mouse = mouse
	for device in Input.get_connected_joypads():
		for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			if absf(Input.get_joy_axis(device, axis)) > 0.5:
				pad_device = device
				pad_active = true
				return

func update_camera(dt := 0.0) -> void:
	if dt == 0.0:
		camera_lead = Vector3.ZERO
	else:
		var desired := Vector3.ZERO
		if pointer_in_view():
			desired = camera_look_ahead()
		camera_lead = camera_lead.lerp(desired, 1.0 - exp(-CAMERA_RESPONSE * dt))
	var focus := ship.position + camera_lead
	camera.position = focus + camera_offset()
	camera.look_at(focus, Vector3.UP)
	# Dust only reads at flight zoom; the sector overview hides it.
	space_dust.visible = camera.size < 2500.0
	hull_flow.visible = space_dust.visible
	if space_dust.visible:
		var glow := dust_glow(velocity.length())
		space_dust.refresh(focus, camera.size, velocity, ship.position, glow)
		hull_flow.refresh(velocity, ship, String(hull.role), beam_m, length_m, camera.size, glow)
	if sky_material:
		# Slow parallax: one screen height of near nebula per ~25 km flown.
		sky_material.set_shader_parameter("drift", Vector2(fmod(focus.x, 2.0e6), fmod(focus.z, 2.0e6)) / 1000.0)

# Dust brightness (0-1) for a speed: grows with speed up to the hull's top speed.
func dust_glow(speed: float) -> float:
	return clampf(speed / maxf(max_speed_mps, 1.0), 0.0, 1.0)

# L: start a fresh copy of the game with the same command line and quit this
# one, so every script, scene and asset changed on disk is loaded anew.
func relaunch() -> void:
	var args := OS.get_cmdline_args()
	# Godot drops --path from this list; name the project folder explicitly.
	if not args.has("--path"):
		args = PackedStringArray(["--path", ProjectSettings.globalize_path("res://")]) + args
	var user_args := OS.get_cmdline_user_args()
	if not user_args.is_empty():
		args.append("--")
		args.append_array(user_args)
	print("RELAUNCH ", OS.get_executable_path(), " ", " ".join(args))
	OS.create_process(OS.get_executable_path(), args)
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		pad_device = event.device
		pad_active = true
		if event.button_index == JOY_BUTTON_Y:
			cycle_target()
		elif event.button_index == JOY_BUTTON_BACK:
			open_scene_select()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			restart()
		elif event.physical_keycode == KEY_F or (not mouse_flight and event.physical_keycode == KEY_SPACE):
			fire()
		elif event.physical_keycode == KEY_Q:
			cycle_target()
		elif event.physical_keycode == KEY_L:
			relaunch()
		elif event.physical_keycode == KEY_ESCAPE:
			open_scene_select()

# --- Turret and target lock (same in every level). ---

# Lockable contacts, in Q cycling order; levels with opponents override this.
func targets() -> Array[Node3D]:
	return []

func target_name(_target: Node3D) -> String:
	return ""

func combat_active() -> bool:
	return true

func target_hint() -> String:
	return "Ziel: %s  ·  Q Zielwechsel  ·  M1 / F Dauerfeuer" % ("keins" if locked == null else target_name(locked))

func cycle_target() -> void:
	var contacts := targets()
	if contacts.is_empty() or not combat_active():
		return
	locked = contacts[(contacts.find(locked) + 1) % contacts.size()]
	ring.queue_redraw()

func build_weapon_mounts(body: PhysicsBody3D, platform: Dictionary) -> Array[Node3D]:
	var height := 0.65 * sqrt(float(platform.length) / 2.8)
	var result: Array[Node3D] = []
	for mount: Vector4 in Catalog.weapon_mounts(platform.id):
		if platform.id == Catalog.TRAMP_FREIGHTER:
			result.append(build_bow_gun(body, platform, mount))
			continue
		var turret := Node3D.new()
		body.add_child(turret)
		var beam: float = platform.beam
		var size := sqrt(beam / 2.5)
		var barrel_length := maxf(0.85, beam * (0.17 if mount.w == 0 else 0.23))
		var deck := 2.15 if platform.id == Catalog.PLAYER_FRIGATE else height * 0.63
		turret.position = Vector3(mount.x * beam, deck, mount.y * float(platform.length))
		turret.rotation.y = deg_to_rad(mount.z)
		turret.set_meta("center", turret.rotation.y)
		turret.set_meta("arc", deg_to_rad(mount.w))
		turret.set_meta("muzzle", barrel_length)
		block(turret, Vector3.ZERO, Vector3(0.58, 0.34, 0.6) * size, Color("#60717a"))
		var barrel_center := Vector3.FORWARD * barrel_length * 0.5
		var barrel_size := Vector3(barrel_length * 0.19, height * 0.18, barrel_length)
		block(turret, barrel_center, barrel_size, Color("#e6bc7e"))
		var collider := ship_collider(body, Vector3.ZERO, barrel_size)
		turret.set_meta("barrel_collider", collider)
		turret.set_meta("barrel_center", barrel_center)
		sync_barrel_collider(turret)
		result.append(turret)
	return result

func sync_barrel_collider(turret: Node3D) -> void:
	var collider: CollisionShape3D = turret.get_meta("barrel_collider")
	var center: Vector3 = turret.get_meta("barrel_center")
	collider.transform = turret.transform.translated_local(center)

func update_turrets(dt: float) -> void:
	ring.visible = combat_active()
	ring.queue_redraw()
	fire_cooldown = maxf(0, fire_cooldown - dt)
	if not ring.visible or standby or needs_calibration:
		return
	if locked != null and not targets().has(locked):
		locked = null
	for turret in turrets:
		var center: float = turret.get_meta("center")
		# Without a lock the guns point forward.
		var bearing := 0.0
		if locked != null:
			var delta_local := ship.to_local(locked.global_position) - turret.position
			bearing = atan2(-delta_local.x, -delta_local.z)
		# Work relative to the arc center so a turret never swings through its dead sector.
		var arc: float = turret.get_meta("arc")
		var desired := clampf(angle_difference(center, bearing), -arc, arc)
		var current := angle_difference(center, turret.rotation.y)
		turret.rotation.y = center + move_toward(current, desired, TRAVERSE_SPEED * dt)
		sync_barrel_collider(turret)
	if trigger_held():
		fire()

func trigger_held() -> bool:
	if controls.firing_enabled and pad_held(JOY_BUTTON_RIGHT_SHOULDER):
		return true
	return controls.trigger_held() or (not mouse_flight and (Input.is_physical_key_pressed(KEY_F) or Input.is_physical_key_pressed(KEY_SPACE)))

func turret_ring_direction(yaw: float) -> Vector2:
	var direction := ship.basis * Vector3.FORWARD.rotated(Vector3.UP, yaw)
	return screen_motion(direction).normalized()

func draw_ring() -> void:
	var center := camera.unproject_position(ship.position)
	var radius := minf(ring.size.x, ring.size.y) * 0.18
	ring.draw_arc(center, radius, 0, TAU, 96, Color(0.65, 0.83, 0.88, 0.35), 1.0, true)
	for turret in turrets:
		var barrel := turret_ring_direction(turret.rotation.y)
		ring.draw_line(center + barrel * (radius - 10), center + barrel * radius, Color.WHITE, 2.0, true)
	for contact in targets():
		var pixel := camera.unproject_position(contact.position)
		var direction := screen_motion(contact.position - Vector3(ship.position.x, contact.position.y, ship.position.z)).normalized()
		if direction.is_zero_approx():
			continue
		var point := center + direction * radius
		var color := Color.GOLD if contact == locked else Color.SALMON
		ring.draw_colored_polygon(PackedVector2Array([point + direction * 7, point - direction * 4 + direction.orthogonal() * 4, point - direction * 4 - direction.orthogonal() * 4]), color)
		if contact == locked:
			ring.draw_arc(point, 10, 0, TAU, 24, color, 1.5, true)
			ring.draw_rect(Rect2(pixel - Vector2(12, 12), Vector2(24, 24)), color, false, 1.5)

func has_bow_gun() -> bool:
	return hull.id == Catalog.TRAMP_FREIGHTER

func player_shot_speed() -> float:
	return bow_gun_speed if has_bow_gun() else SHOT_SPEED

func fire() -> void:
	if fire_cooldown > 0 or not combat_active() or standby or needs_calibration:
		return
	fire_cooldown = bow_gun_interval if has_bow_gun() else FIRE_INTERVAL
	for turret in turrets:
		launch(turret, turret.get_meta("muzzle"), false)
	if has_bow_gun():
		velocity += ship.global_basis.z.normalized() * bow_gun_recoil
		ship.velocity = velocity

func launch(source: Node3D, muzzle: float, hostile: bool) -> void:
	var direction := -source.global_basis.z.normalized()
	var color := Color.ORANGE_RED if hostile else Color.GOLD
	var heavy := not hostile and has_bow_gun()
	var size := Vector3(0.16, 0.16, 0.7) * zoom * (bow_gun_size if heavy else 1.0)
	var shot := block(self, source.global_position + direction * muzzle, size, Color("#ffcf6b") if heavy else color)
	shot.position.y = ship.position.y
	shot.global_basis = source.global_basis.orthonormalized()
	if hostile:
		shot.add_to_group("enemy_shots")
	elif heavy:
		shot.set_meta("speed", bow_gun_speed)
		shot.set_meta("damage", bow_gun_damage)
	shots[shot] = SHOT_LIFETIME

func update_shots(dt: float) -> void:
	for shot: MeshInstance3D in shots.keys():
		shot.position -= shot.basis.z * float(shot.get_meta("speed", SHOT_SPEED)) * zoom * dt
		shots[shot] -= dt
		if shots[shot] <= 0:
			shots.erase(shot)
			shot.queue_free()

# Show the home-pose guide; tilt control resumes once the phone is in it.
func calibrate_tilt(_automatic := false) -> void:
	calibration_feedback = 0
	sensor_wait = 0
	calibration_time = 0
	needs_calibration = true
	tilt_input = Vector2.ZERO
	standby = false
	still_time = 0

func pitch_angle(direction: Vector3) -> float:
	return atan2(-direction.y, -direction.z)

func tilt_axis(angle: float, full_positive: float, full_negative: float) -> float:
	var degrees := rad_to_deg(absf(angle))
	var full := full_positive if angle >= 0 else full_negative
	var deadzone: float = Session.tilt.deadzone
	var response := clampf(inverse_lerp(deadzone, maxf(full, deadzone + 1), degrees), 0, 1)
	return signf(angle) * pow(response, 1.7)

func update_steering(dt: float, gravity: Vector3) -> void:
	calibration_feedback = maxf(0, calibration_feedback - dt)
	if gravity.length_squared() < 1:
		if needs_calibration:
			sensor_wait += dt
		return
	sensor_wait = 0
	var direction := gravity.normalized()
	if update_standby(dt, direction):
		return
	if needs_calibration:
		current_pitch_deg = rad_to_deg(pitch_angle(direction))
		pose_offset = Vector2(rad_to_deg(roll_angle(direction)), home_pitch_deg - current_pitch_deg)
		if pose_offset.length() <= ALIGN_TOLERANCE_DEGREES:
			calibration_time += dt
			if calibration_time >= ALIGN_HOLD_SECONDS:
				neutral_tilt = 0
				neutral_pitch = deg_to_rad(home_pitch_deg)
				needs_calibration = false
				calibration_feedback = 2.5
				log_event("home pose reached roll=%.1f pitch=%.1f" % [pose_offset.x, current_pitch_deg])
		else:
			calibration_time = 0
		return
	var offset := roll_angle(direction) - neutral_tilt
	var blend := 1 - exp(-16 * dt)
	var pitch := wrapf(neutral_pitch - pitch_angle(direction), -PI, PI)
	var side: float = Session.tilt.tilt_side
	tilt_input = tilt_input.lerp(Vector2(tilt_axis(offset, side, side),
		tilt_axis(pitch, Session.tilt.tilt_forward, Session.tilt.tilt_back)).limit_length(), blend)
	tilt_degrees = Vector2(rad_to_deg(offset), rad_to_deg(pitch))

# True while the phone rests flat: tilt input is zeroed and the ship holds position.
func update_standby(dt: float, direction: Vector3) -> bool:
	if standby:
		standby_time += dt
		if direction.angle_to(still_reference) > deg_to_rad(STANDBY_EXIT_DEGREES):
			log_event("standby off after=%.1f" % standby_time)
			if standby_time < STANDBY_SHORT:
				standby = false
				still_time = 0
				return false
			# Picked up again: guide into the home pose before thrusting.
			calibrate_tilt(true)
		return true
	var flat := absf(direction.z) > cos(deg_to_rad(FLAT_ENTER_DEGREES))
	var gyro := Input.get_gyroscope()
	gyro_seen = gyro_seen or not gyro.is_zero_approx()
	var quiet := gyro.length() < GYRO_QUIET if gyro_seen else direction.angle_to(still_reference) <= deg_to_rad(STILL_DEGREES)
	if not flat or still_time == 0 or not quiet:
		still_reference = direction
		still_time = dt if flat else 0.0
		return false
	still_time += dt
	if still_time < (GYRO_DELAY if gyro_seen else STANDBY_DELAY):
		return false
	standby = true
	standby_time = 0
	tilt_input = Vector2.ZERO
	# Laying the phone down tilts it through "forward": take that push back.
	var lookback := ceili((still_time + PUT_DOWN_SECONDS) / dt)
	if velocity_history.size() > 0:
		var index := maxi(0, velocity_history.size() - lookback)
		var before := velocity_history[index]
		if before.length() < velocity.length():
			velocity = before
			ship.position = position_history[index]
		velocity_history.clear()
		position_history.clear()
	log_event("standby on gyro=%d" % int(gyro_seen))
	return true

func log_event(text: String) -> void:
	if flight_log:
		print("SDEV t=%.2f %s" % [elapsed, text])

func log_frame(dt: float, translation: Vector2, braking: bool) -> void:
	if not flight_log:
		return
	log_timer += dt
	if log_timer < LOG_INTERVAL:
		return
	log_timer = 0
	var nozzles := nozzle_commands(screen_force(translation))
	print("SDLOG t=%.2f x=%.2f z=%.2f vx=%.2f vz=%.2f head=%.1f yaw=%.1f tx=%.2f ty=%.2f roll=%.1f pitch=%.1f load=%.2f full=%d brake=%d standby=%d cal=%d gyro=%.3f" % [
		elapsed, ship.position.x, ship.position.z, velocity.x, velocity.z,
		rad_to_deg(ship.rotation.y), rad_to_deg(yaw_rate), translation.x, translation.y,
		tilt_degrees.x, tilt_degrees.y, maxf(absf(nozzles.x), absf(nozzles.y)),
		int(full_turn), int(braking), int(standby), int(needs_calibration), Input.get_gyroscope().length()])

func roll_angle(direction: Vector3) -> float:
	# A shallow pitch makes screen-plane roll noisy. Limit gain near flat.
	return atan2(direction.x, maxf(absf(direction.y), 0.45))

func brake_requested() -> bool:
	return false

func _physics_process(dt: float) -> void:
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var accelerate := Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var reverse := Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	velocity_history.append(velocity)
	position_history.append(ship.position)
	if velocity_history.size() > HISTORY_SIZE:
		velocity_history.pop_front()
		position_history.pop_front()
	update_steering(dt, Input.get_gravity())
	update_shots(dt)
	update_input_device()
	var stick := controls.thrust_input()
	var keys := Vector2(int(right) - int(left), int(accelerate) - int(reverse))
	var pad_turn := 0.0
	if pad_active:
		# RT = throttle (analog), LT at a standstill = reverse, left stick
		# sideways = turn (up/down unused), right stick sideways = lateral
		# thrust (up/down zooms, see konvoi.gd).
		var left_stick := pad_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, pad_deadzone_left, pad_steer_curve)
		pad_turn = left_stick.x
		var right_stick := pad_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, pad_deadzone_right)
		var fine := -right_stick.y * pad_fine_thrust
		keys = (keys + Vector2(right_stick.x, pad_throttle() - pad_reverse_input() + fine)).limit_length()
	var translation := keys if mouse_flight else (tilt_input + keys).limit_length()
	var braking := standby or brake_requested()
	var turn_limit := deg_to_rad(max_turn_deg)
	if mouse_flight:
		full_turn = false
		target_heading = ship.rotation.y
		if pad_active:
			target_heading = ship.rotation.y - pad_turn * PAD_TURN_LEAD
			turn_limit *= absf(pad_turn)
		elif pointer_in_view():
			var pixel := get_viewport().get_mouse_position()
			if pixel.distance_squared_to(camera.unproject_position(ship.position)) > 16.0:
				var aim := flight_plane_point(pixel) - ship.position
				target_heading = atan2(-aim.x, -aim.z)
	elif stick.length_squared() > 0.18 * 0.18:
		target_heading = atan2(-stick.x, stick.y)
		full_turn = false
	elif not braking and not translation.is_zero_approx():
		# Track the push direction continuously; how fast depends on whether
		# the thrusters can deliver it without turning.
		var push := Vector3(translation.x, 0, -translation.y).normalized()
		var braking_intent := velocity.length() > BRAKE_INTENT_SPEED and push.dot(velocity.normalized()) < BRAKE_INTENT_DOT
		var nozzles := nozzle_commands(screen_force(translation))
		var overloaded := maxf(absf(nozzles.x), absf(nozzles.y)) > TURN_TRIGGER
		overload_time = overload_time + dt if overloaded and not braking_intent else 0.0
		if braking_intent and not full_turn:
			# Brake with whatever the thrusters give; keep the nose where it is.
			target_heading = ship.rotation.y
		else:
			target_heading = atan2(-translation.x, translation.y)
			if overload_time >= TURN_DELAY:
				full_turn = true
			elif absf(angle_difference(ship.rotation.y, target_heading)) < deg_to_rad(FULL_TURN_DONE_DEGREES):
				full_turn = false
			if not full_turn:
				turn_limit = deg_to_rad(soft_align_deg_per_s) * translation.length()
	elif not full_turn:
		overload_time = 0
		target_heading = ship.rotation.y
	if full_turn and absf(angle_difference(ship.rotation.y, target_heading)) < deg_to_rad(1.0):
		full_turn = false

	var applied_force := advance_flight(dt, translation, braking, turn_limit)
	log_frame(dt, translation, braking)
	var thrust_indicator := Vector2.ZERO if braking else translation
	if mouse_flight:
		var projected := screen_motion(applied_force / thrust_n)
		thrust_indicator = Vector2(projected.x, -projected.y)
	# Mouse flight shows thrust on the nozzles themselves instead of an arrow.
	controls.show_thrust(Vector2.ZERO if mouse_flight else thrust_indicator.limit_length(), camera.unproject_position(ship.position))
	# Mouse flight reads motion from the passing dust instead of a drift arrow.
	controls.show_drift(Vector2.ZERO if mouse_flight else screen_motion(velocity))

	var pull := gravity_at(ship.position)
	velocity += pull * dt
	velocity *= exp(-passive_damping * dt)
	velocity = velocity.limit_length(flight_speed_limit())
	# Settle tiny leftover drift, but never fight a gravity well.
	if (passive_damping > 0 or braking) and velocity.length() < REST_SPEED and translation.is_zero_approx() and pull.length() < 0.01:
		velocity = Vector3.ZERO
	move_player(dt)
	velocity.y = 0
	track_acceleration(dt)
	elapsed += dt
	update_camera(dt)
	update_level(dt)
	update_turrets(dt)
	if standby:
		status.text = "Standby  ·  Handy liegt flach, Schiff hält Position"
	elif needs_calibration:
		status.text = "Warte auf den Lagesensor …" if sensor_wait >= 1 else "Grundhaltung einnehmen"
	update_calibration_overlay()

func track_acceleration(dt: float) -> void:
	if dt <= 0.0:
		return
	var measured := (velocity - prediction_previous_velocity) / dt
	prediction_previous_velocity = velocity
	measured.y = 0.0
	var local := ship.basis.inverse() * measured
	predicted_acceleration = predicted_acceleration.lerp(local, 1.0 - exp(-PREDICTION_RESPONSE * dt))

# Where the ship will be over the next `seconds`, one point per `step` (first
# point = now): current velocity, measured acceleration turning with the
# current yaw rate, speed capped as in flight. Heading at point i is
# ship.rotation.y + yaw_rate * i * step. Knows nothing of future input,
# gravity wells or collisions.
func predicted_path(seconds: float, step: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var position := ship.position
	var moving := velocity
	var limit := maxf(flight_speed_limit(), moving.length())
	step = maxf(step, 0.005)
	points.append(position)
	var t := 0.0
	while t < seconds - 0.0001:
		var turned := Basis(Vector3.UP, yaw_rate * t) * ship.basis
		moving = (moving + turned * predicted_acceleration * step).limit_length(limit)
		moving.y = 0.0
		position += moving * step
		t += step
		points.append(position)
	return points

func move_player(_dt: float) -> void:
	ship.velocity = velocity
	var impact_speed := velocity.length()
	ship.move_and_slide()
	log_player_collision(ship.get_slide_collision_count() > 0, impact_speed)
	for i in range(ship.get_slide_collision_count()):
		var normal := ship.get_slide_collision(i).get_normal()
		if velocity.dot(normal) < 0:
			velocity = velocity.slide(normal)

func log_player_collision(colliding: bool, impact_speed: float) -> void:
	if colliding and not was_colliding:
		log_event("collision speed=%.2f x=%.2f z=%.2f" % [impact_speed, ship.position.x, ship.position.z])
	was_colliding = colliding

func update_calibration_overlay() -> void:
	if standby:
		controls.show_calibration(controls.Calibration.NONE)
	elif needs_calibration:
		controls.show_calibration(controls.Calibration.ALIGN, calibration_time / ALIGN_HOLD_SECONDS,
			pose_offset / ALIGN_TOLERANCE_DEGREES, current_pitch_deg, home_pitch_deg)
	elif calibration_feedback > 2.5 - CALIBRATION_DONE_FLASH:
		controls.show_calibration(controls.Calibration.DONE, 1.0 - (calibration_feedback - (2.5 - CALIBRATION_DONE_FLASH)) / CALIBRATION_DONE_FLASH)
	else:
		controls.show_calibration(controls.Calibration.NONE)

func gravity_at(point: Vector3) -> Vector3:
	var pull := Vector3.ZERO
	for source in gravity_sources:
		if not source.visible:
			continue
		var delta := source.position - point
		delta.y = 0
		var radius: float = gravity_sources[source]
		var softened_distance_sq := delta.length_squared() + radius * radius
		pull += delta * radius * radius / pow(softened_distance_sq, 1.5)
	return pull.limit_length() * gravity_strength

func screen_force(translation: Vector2) -> Vector3:
	return Vector3(translation.x, 0, -translation.y) * thrust_n

func flight_speed_limit() -> float:
	return max_speed_mps

func thrust_is_ship_relative() -> bool:
	return mouse_flight

func powered_speed_limit(boost: float) -> float:
	return lerpf(cruise_speed_mps, max_speed_mps, boost)

# Main-engine thrust factor while boost is held (forward input only).
var boost_thrust := 3.0

# Levels with a collision model refuse turns that grind the hull into a wall.
func yaw_blocked(_body: CharacterBody3D, _before: Transform3D) -> bool:
	return false

func afterburner_power(_dt: float, _braking: bool) -> float:
	return 0.0

func assisted_translation(translation: Vector2, _dt: float) -> Vector2:
	return translation

func advance_flight(dt: float, translation: Vector2, braking := false, turn_limit := deg_to_rad(max_turn_deg)) -> Vector3:
	# Inertia from hull + modules; carried cargo scales it up.
	var flight_mass := mass_kg + extra_mass()
	var inertia := hull_inertia * flight_mass / mass_kg
	var angular_accel := hull_torque / inertia
	var remaining := angle_difference(ship.rotation.y, target_heading)
	# Start counter-steering early enough to settle on the selected heading.
	var stopping_rate := sqrt(2.0 * angular_accel * absf(remaining))
	var desired_rate := signf(remaining) * minf(turn_limit, stopping_rate)
	var previous_yaw_rate := yaw_rate
	yaw_rate = move_toward(yaw_rate, desired_rate, angular_accel * dt)
	var step := yaw_rate * dt
	var before_turn := ship.transform
	if signf(step) == signf(remaining) and absf(step) >= absf(remaining):
		ship.rotation.y = target_heading
		yaw_rate = 0
	else:
		ship.rotate_y(step)
	if not is_zero_approx(step) and yaw_blocked(ship, before_turn):
		# The hull would turn into a wall: hold the heading, stop the turn.
		ship.transform = before_turn
		yaw_rate = 0

	# Wings roll with the turn rate; a full strafe leans the hull the other way.
	var bank_target := clampf(yaw_rate / maxf(deg_to_rad(max_turn_deg), 0.001), -1.0, 1.0)
	if absf(translation.x) > 0.08:
		bank_target = clampf(bank_target * 0.55 + translation.x * 0.8, -1.0, 1.0)
	bank_angle = move_toward(bank_angle, bank_target * deg_to_rad(BANK_MAX_DEG),
		deg_to_rad(BANK_MAX_DEG * BANK_RESPONSE) * dt)
	ship.rotation.z = bank_angle

	if braking:
		# Request only enough counterthrust to reach zero, including this tick's gravity.
		var stop_force := -(velocity / dt + gravity_at(ship.position)) * flight_mass
		var nozzles := nozzle_commands(stop_force / brake_thrust_multiplier)
		translation = nozzles / maxf(1.0, maxf(absf(nozzles.x), absf(nozzles.y)))
	elif not thrust_is_ship_relative() and not translation.is_zero_approx():
		# Deliver the requested force with the thrusters as they point now, capped per nozzle.
		var nozzles := nozzle_commands(screen_force(translation))
		translation = nozzles / maxf(1.0, maxf(absf(nozzles.x), absf(nozzles.y)))
	var boost := afterburner_power(dt, braking)
	if boost > 0.0:
		# Boost overrides the speed limiter instead of flying itself: the pilot's
		# own forward input drives the ship, with the main engine pushed harder.
		if translation.y > 0.0:
			translation.y *= lerpf(1.0, boost_thrust, boost)
	elif not braking:
		translation = assisted_translation(translation, dt)
	var yaw_command := 0.0
	if hull.id == Catalog.PLAYER_FRIGATE:
		yaw_command = clampf((yaw_rate - previous_yaw_rate) / maxf(0.001, angular_accel * dt), -1.0, 1.0)
		# The opposite fore and aft jets share their output with lateral translation.
		translation.x *= 1.0 - absf(yaw_command)
	var longitudinal_force := thrust_n if translation.y >= 0 else reverse_force_n
	var force := ship.basis.x * translation.x * lateral_force_n - ship.basis.z * translation.y * longitudinal_force
	if braking:
		force *= brake_thrust_multiplier
	var powered_speed := powered_speed_limit(boost)
	var before := velocity
	velocity = (velocity + force * dt / flight_mass).limit_length(maxf(powered_speed, velocity.length()))
	# Real-thrust view: nozzles only fire as hard as they actually change the
	# velocity, so the main engine goes quiet once the speed cap is reached.
	var shown := translation
	if nozzles_show_real_thrust and not force.is_zero_approx():
		shown *= clampf((velocity - before).length() * flight_mass / (force.length() * dt), 0.0, 1.0)
	show_nozzles(shown, yaw_command)
	return force

func show_nozzles(command: Vector2, yaw_command: float) -> void:
	var nozzle_power: Array[float]
	if hull.id == Catalog.PLAYER_FRIGATE:
		var fore := command.x - yaw_command
		var aft := command.x + yaw_command
		nozzle_power = [command.y, -command.y, -command.y, fore, -fore, aft, -aft]
	else:
		nozzle_power = [command.y, -command.y, command.x, -command.x]
	if drive_glow:
		set_drive_glow(drive_glow, maxf(nozzle_power[0], 0.0))
	if drive_light:
		var drive := maxf(nozzle_power[0], 0.0)
		drive_light.visible = drive > 0.01
		drive_light.light_energy = 2.2 * sqrt(drive)
	for index in range(exhaust.size()):
		var power: float = nozzle_power[index]
		var plume := exhaust[index]
		plume.visible = power > 0.01
		# Above full thrust (cruise, boost) the torch grows less than linearly
		# and gets a little wider, so the modes stay readable without huge plumes.
		var overdrive := maxf(power - 1.0, 0.0)
		var length := minf(power, 1.0) + overdrive * 0.5
		var girth := 1.0 + overdrive * 0.15
		plume.scale = Vector3(girth, maxf(0.01, length), girth)
		for material: ShaderMaterial in exhaust_materials[index]:
			material.set_shader_parameter("power", power)

func nozzle_commands(world_force: Vector3) -> Vector2:
	var local := ship.basis.inverse() * world_force
	var axial_force := thrust_n if local.z <= 0 else reverse_force_n
	return Vector2(local.x / maxf(lateral_force_n, 0.01), -local.z / axial_force)
