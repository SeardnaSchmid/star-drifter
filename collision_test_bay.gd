extends Node3D

signal closed

const Catalog := preload("res://ship_catalog.gd")
const TEST_LAYER := 1 << 10
const ROCK_RADIUS := 7.0
const ROCK_MASS := 140000.0
const APPROACH_SPEED := 10.0
const SHIP_COLOR := Color("#63e3ef")
const ROCK_COLOR := Color("#ffb978")
const PRESETS := ["Jäger · mittig", "Jäger · seitlich", "Frachter · mittig", "Frachter · seitlich"]
enum Run { READY, MOVING, CONTACT, FINISHED, MISSED }

var active := false
var state := Run.READY
var preset := 0
var world: Node3D
var test_camera := Camera3D.new()
var hud := CanvasLayer.new()
var overlay := Control.new()
var start_button := Button.new()
var body_button := Button.new()
var show_bodies := false
var preset_buttons := ButtonGroup.new()
var status := Label.new()
var results := Label.new()
var craft: RigidBody3D
var rock: RigidBody3D
var platform: Dictionary
var run_time := 0.0
var impact_time := 0.0
var speeds_after: Array[Vector3] = []
var angular_after := Vector2.ZERO
var impact_positions: Array[Vector3] = []

func _ready() -> void:
	world = get_parent()
	add_child(test_camera)
	test_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	test_camera.position = Vector3(0, 250, 21)
	test_camera.far = 750.0
	for side in [-1, 1]:
		world.call("ship_light", self, Vector3(side * 50, -3, 43), Vector3(0.65, 0.25, 205), Color("#1f5262"))
	make_hud()
	hud.hide()
	set_physics_process(false)

func make_hud() -> void:
	add_child(hud)
	hud.layer = 12
	hud.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(draw_vectors)

	var panel := VBoxContainer.new()
	overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 18
	panel.offset_right = -18
	panel.offset_top = 14
	panel.add_theme_constant_override("separation", 6)
	var title := Label.new()
	title.text = "Kollisionstest am Solarhafen"
	title.add_theme_font_size_override("font_size", 22)
	panel.add_child(title)
	var choices := HBoxContainer.new()
	panel.add_child(choices)
	for index in range(PRESETS.size()):
		var choice := Button.new()
		choice.text = "%d  %s" % [index + 1, PRESETS[index]]
		choice.toggle_mode = true
		choice.button_group = preset_buttons
		choice.button_pressed = index == preset
		choice.focus_mode = Control.FOCUS_NONE
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.pressed.connect(reset_trial.bind(index))
		choices.add_child(choice)
	panel.add_child(status)

	var bottom := VBoxContainer.new()
	overlay.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 18
	bottom.offset_right = -18
	bottom.offset_bottom = -14
	bottom.offset_top = -115
	bottom.add_child(results)
	results.add_theme_font_size_override("font_size", 14)
	var actions := HBoxContainer.new()
	bottom.add_child(actions)
	start_button.text = "Start · Leertaste"
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.pressed.connect(start_trial)
	actions.add_child(start_button)
	var reset := Button.new()
	reset.text = "Reset · R"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func(): reset_trial(preset))
	actions.add_child(reset)
	body_button.text = "Kollisionskörper · G"
	body_button.toggle_mode = true
	body_button.focus_mode = Control.FOCUS_NONE
	body_button.toggled.connect(show_collision_bodies)
	actions.add_child(body_button)
	var back := Button.new()
	back.text = "Zurück zum Flug · T"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(close)
	actions.add_child(back)
	for button in actions.get_children():
		button.custom_minimum_size.y = 42

func open() -> void:
	active = true
	test_camera.make_current()
	hud.show()
	reset_trial(preset)
	set_physics_process(true)

func close() -> void:
	active = false
	hud.hide()
	set_physics_process(false)
	remove_bodies()
	closed.emit()

func show_collision_bodies(enabled: bool) -> void:
	show_bodies = enabled
	body_button.set_pressed_no_signal(enabled)
	update_readout()

func make_body(body_mass: float, start: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = body_mass
	body.collision_layer = TEST_LAYER
	body.collision_mask = TEST_LAYER
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.axis_lock_linear_y = true
	body.axis_lock_angular_x = true
	body.axis_lock_angular_z = true
	body.can_sleep = false
	body.continuous_cd = true
	body.freeze = true
	var material := PhysicsMaterial.new()
	material.bounce = 0.18
	material.friction = 0.25
	body.physics_material_override = material
	add_child(body)
	body.position = start
	return body

func remove_bodies() -> void:
	for body in [craft, rock]:
		if is_instance_valid(body):
			remove_child(body)
			body.queue_free()
	craft = null
	rock = null

func reset_trial(index: int) -> void:
	remove_bodies()
	preset = index
	var choices := preset_buttons.get_buttons()
	for choice_index in range(choices.size()):
		choices[choice_index].set_pressed_no_signal(choice_index == preset)
	var heavy := preset >= 2
	var off_center := preset % 2 == 1
	platform = Catalog.build("heavy_freighter" if heavy else "light_fighter")
	var lateral: float = -(ROCK_RADIUS * 0.82 + platform.beam * 0.22) if off_center else 0.0
	var start_distance: float = platform.length * 0.5 + ROCK_RADIUS + 17.0
	craft = make_body(platform.mass, Vector3(lateral, 0, start_distance))
	craft.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	craft.center_of_mass = platform.center_of_mass
	craft.inertia = Vector3(0, platform.inertia, 0)
	world.call("build_ship_visual", craft, platform)
	world.call("build_weapon_mounts", craft, platform)
	rock = make_body(ROCK_MASS, Vector3.ZERO)
	rock.inertia = Vector3.ONE * (0.4 * ROCK_MASS * ROCK_RADIUS ** 2)
	var collider := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = ROCK_RADIUS
	collider.shape = shape
	rock.add_child(collider)
	var mesh := MeshInstance3D.new()
	var stone := SphereMesh.new()
	stone.radius = ROCK_RADIUS
	stone.height = ROCK_RADIUS * 2.0
	stone.radial_segments = 9
	stone.rings = 5
	var stone_material := StandardMaterial3D.new()
	stone_material.albedo_color = Color("#ae7855")
	stone.material = stone_material
	mesh.mesh = stone
	rock.add_child(mesh)
	# Surface markings reveal rotation even when the spherical collision shape is stationary.
	world.call("block", rock, Vector3(2.6, 6.0, -0.5), Vector3(2.5, 0.8, 3.2), Color("#593e36"))
	world.call("block", rock, Vector3(-2.2, 6.0, 2.2), Vector3(1.7, 0.6, 2.5), Color("#d69a72"))
	rock.contact_monitor = true
	rock.max_contacts_reported = 8
	rock.body_entered.connect(on_contact)
	test_camera.size = maxf(92.0, (platform.length + 64.0) * 1.18)
	test_camera.position.z = platform.length * 0.36 + 3.0
	test_camera.look_at(global_position + Vector3(0, 0, test_camera.position.z - 1.0))
	state = Run.READY
	run_time = 0.0
	speeds_after.clear()
	impact_positions.clear()
	start_button.disabled = false
	update_readout()

func start_trial() -> void:
	if not active or state != Run.READY:
		return
	craft.freeze = false
	rock.freeze = false
	craft.linear_velocity = Vector3.FORWARD * APPROACH_SPEED
	state = Run.MOVING
	start_button.disabled = true

func on_contact(body: Node) -> void:
	if state != Run.MOVING or body != craft:
		return
	impact_time = run_time
	impact_positions = [craft.global_position, rock.global_position]
	state = Run.CONTACT

func _physics_process(dt: float) -> void:
	if state in [Run.MOVING, Run.CONTACT]:
		run_time += dt
		if state == Run.CONTACT and run_time - impact_time >= 0.2 and speeds_after.is_empty():
			speeds_after = [craft.linear_velocity, rock.linear_velocity]
			angular_after = Vector2(craft.angular_velocity.y, rock.angular_velocity.y)
		if state == Run.CONTACT and run_time - impact_time >= 2.3:
			stop_trial(Run.FINISHED)
		elif state == Run.MOVING and run_time >= 8.0:
			stop_trial(Run.MISSED)
	update_readout()

func stop_trial(next_state: Run) -> void:
	if speeds_after.is_empty():
		speeds_after = [craft.linear_velocity, rock.linear_velocity]
		angular_after = Vector2(craft.angular_velocity.y, rock.angular_velocity.y)
	craft.freeze = true
	rock.freeze = true
	state = next_state

func update_readout() -> void:
	var phase: String = ["Bereit", "Anflug", "Kontakt", "Auswertung", "Ohne Kontakt"][state]
	status.text = "%s  ·  Schiff %.0f t  ·  Asteroid %.0f t  ·  Start %.0f m/s" % [
		phase, float(platform.mass) / 1000.0, ROCK_MASS / 1000.0, APPROACH_SPEED]
	if show_bodies:
		status.text += "\nSchwerpunkt %+.2f m zum Heck · Gierträgheit %.0f kg·m²" % [craft.center_of_mass.z, craft.inertia.y]
	var body_speed := craft.linear_velocity.length()
	var rock_speed := rock.linear_velocity.length()
	if not speeds_after.is_empty():
		body_speed = speeds_after[0].length()
		rock_speed = speeds_after[1].length()
		results.text = "Nach dem Stoß   Schiff %.2f m/s und %+.1f°/s   ·   Asteroid %.2f m/s und %+.1f°/s" % [
			body_speed, rad_to_deg(angular_after.x), rock_speed, rad_to_deg(angular_after.y)]
	else:
		results.text = "Schiff %.2f m/s   ·   Asteroid %.2f m/s" % [body_speed, rock_speed]
	results.text += "\nTürkis Schiff · Orange Asteroid · Gestrichelt Anflug · Durchgezogen nach Kontakt"
	overlay.queue_redraw()

func draw_vectors() -> void:
	if not active or not is_instance_valid(craft):
		return
	if show_bodies:
		draw_body_outline()
	var before := craft.global_position if impact_positions.is_empty() else impact_positions[0]
	draw_speed(before, Vector3.FORWARD * APPROACH_SPEED, SHIP_COLOR, true)
	var still_rock := rock.global_position if impact_positions.is_empty() else impact_positions[1]
	draw_speed(still_rock, Vector3.ZERO, Color(ROCK_COLOR, 0.58), true)
	if not speeds_after.is_empty():
		draw_speed(craft.global_position, speeds_after[0], SHIP_COLOR)
		draw_speed(rock.global_position, speeds_after[1], ROCK_COLOR)

func draw_body_outline() -> void:
	var color := Color(0.45, 1.0, 0.63, 0.75)
	for node in craft.get_children():
		var collider := node as CollisionShape3D
		if collider == null:
			continue
		var points := PackedVector3Array()
		if collider.shape is ConvexPolygonShape3D:
			points = collider.shape.points
		elif collider.shape is BoxShape3D:
			var half: Vector3 = collider.shape.size * 0.5
			for dx in [-1, 1]:
				for dy in [-1, 1]:
					for dz in [-1, 1]:
						points.append(half * Vector3(dx, dy, dz))
		var projected := PackedVector2Array()
		for point in points:
			projected.append(test_camera.unproject_position(collider.to_global(point)))
		if projected.size() > 2:
			overlay.draw_polyline(Geometry2D.convex_hull(projected), color, 1.0, true)
	var center := test_camera.unproject_position(craft.to_global(craft.center_of_mass))
	overlay.draw_line(center + Vector2(-7, 0), center + Vector2(7, 0), color, 2, true)
	overlay.draw_line(center + Vector2(0, -7), center + Vector2(0, 7), color, 2, true)

func draw_speed(origin: Vector3, motion: Vector3, color: Color, dashed := false) -> void:
	var start := test_camera.unproject_position(origin)
	var screen_motion := test_camera.unproject_position(origin + motion) - start
	if screen_motion.length_squared() < 0.00001:
		overlay.draw_arc(start, 5, 0, TAU, 20, color, 2, true)
		return
	var direction := screen_motion.normalized()
	var tip := start + direction * clampf(motion.length() * 8.0, 8.0, 116.0)
	var wing := direction.orthogonal() * 5.0
	if dashed:
		overlay.draw_dashed_line(start, tip, color, 2.0, 6.0, true, true)
	else:
		overlay.draw_line(start, tip, color, 2.5, true)
	overlay.draw_polyline(PackedVector2Array([tip - direction * 8 + wing, tip, tip - direction * 8 - wing]), color, 2.0, true)

func handle_key(key: Key) -> void:
	if key >= KEY_1 and key <= KEY_4:
		reset_trial(key - KEY_1)
	elif key == KEY_R:
		reset_trial(preset)
	elif key == KEY_SPACE:
		start_trial()
	elif key == KEY_G:
		show_collision_bodies(not show_bodies)
	elif key == KEY_T or key == KEY_ESCAPE:
		close()
