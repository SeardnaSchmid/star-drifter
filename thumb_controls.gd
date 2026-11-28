extends Control

signal primary_action

const ACTIONS := [&"thrust_left", &"thrust_right", &"thrust_forward", &"thrust_reverse"]
var stick: VirtualJoystick
var fire_finger := -1
var brake_finger := -1
var drift := Vector2.ZERO
var thrust_arrow := Vector2.ZERO
var fire_position := Vector2.ZERO

func _ready() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	clear()

func clear() -> void:
	if stick:
		remove_child(stick)
		stick.queue_free()
	for action in ACTIONS:
		Input.action_release(action)
	stick = VirtualJoystick.new()
	stick.joystick_mode = VirtualJoystick.JOYSTICK_DYNAMIC
	stick.visibility_mode = VirtualJoystick.VISIBILITY_WHEN_TOUCHED
	stick.joystick_size = 126
	stick.tip_size = 48
	stick.deadzone_ratio = 0.08
	stick.action_left = ACTIONS[0]
	stick.action_right = ACTIONS[1]
	stick.action_up = ACTIONS[2]
	stick.action_down = ACTIONS[3]
	add_child(stick)
	stick.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	stick.anchor_left = 0.5
	stick.offset_left = 0
	fire_finger = -1
	brake_finger = -1
	queue_redraw()

func thrust_input() -> Vector2:
	return Vector2(Input.get_axis(ACTIONS[0], ACTIONS[1]), Input.get_axis(ACTIONS[3], ACTIONS[2]))

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_XBUTTON1 and event.pressed:
		primary_action.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if not event.pressed and event.index == brake_finger:
			brake_finger = -1
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif event.pressed and not event.canceled and brake_finger < 0 and brake_area().has_point(event.position):
			brake_finger = event.index
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == fire_finger:
			fire_finger = -1
			queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		if fire_finger < 0 and event.position.x < size.x * 0.5:
			fire_finger = event.index
			fire_position = event.position
			primary_action.emit()
			queue_redraw()
			get_viewport().set_input_as_handled()

func brake_area() -> Rect2:
	return Rect2(22, size.y - 90, 154, 66)

func show_drift(value: Vector2) -> void:
	if not drift.is_equal_approx(value):
		drift = value
		queue_redraw()

func show_thrust(value: Vector2) -> void:
	if not thrust_arrow.is_equal_approx(value):
		thrust_arrow = value
		queue_redraw()

func _draw() -> void:
	if DisplayServer.is_touchscreen_available():
		var area := brake_area()
		draw_rect(area, Color("#24646a") if brake_finger >= 0 else Color("#162938e8"))
		draw_rect(area, Color("#77c9ca"), false, 2)
		draw_string(ThemeDB.fallback_font, area.position + Vector2(0, 40), "Bremse halten",
			HORIZONTAL_ALIGNMENT_CENTER, area.size.x, 18)
	if drift.length() > 0.15:
		var direction := drift.normalized()
		var start := size * 0.5 + direction * 25
		var end := start + (drift * 11).limit_length(72)
		draw_dashed_line(start, end, Color("#e4e9f5"), 2, 5, true, true)
	if recovery_visible:
		draw_recovery_target()
	if thrust_arrow.length() > 0.06:
		var direction := Vector2(thrust_arrow.x, -thrust_arrow.y).normalized()
		var start := size * 0.5 + direction * 24
		var end := start + direction * (10 + thrust_arrow.length() * 36)
		var tail := end - direction * 7
		var wing := direction.orthogonal() * 4
		draw_line(start, end, Color.AQUAMARINE, 2, true)
		draw_polyline(PackedVector2Array([tail + wing, end, tail - wing]), Color.AQUAMARINE, 2, true)
	if fire_finger >= 0:
		draw_arc(fire_position, 34, 0, TAU, 48, Color.SKY_BLUE, 2, true)

var recovery_target := Vector2.ZERO
var relative_motion := Vector2.ZERO
var recovery_color := Color.WHITE
var recovery_visible := false
var show_relative_motion := false

func show_recovery_target(point: Vector2, motion: Vector2, color: Color, show_motion: bool) -> void:
	recovery_target = point
	relative_motion = motion
	recovery_color = color
	recovery_visible = true
	show_relative_motion = show_motion
	queue_redraw()

func hide_recovery_target() -> void:
	recovery_visible = false
	queue_redraw()

func draw_recovery_target() -> void:
	var margin := Vector2(30, 100)
	var marker := recovery_target.clamp(margin, size - margin)
	if marker.distance_squared_to(recovery_target) > 1.0:
		var direction := marker.direction_to(recovery_target)
		var wing := direction.orthogonal() * 7
		draw_polyline(PackedVector2Array([marker - direction * 12 + wing, marker,
			marker - direction * 12 - wing]), recovery_color, 3, true)
		return
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tip: Vector2 = marker + corner * 27
		draw_polyline(PackedVector2Array([tip - Vector2(corner.x * 9, 0), tip,
			tip - Vector2(0, corner.y * 9)]), recovery_color, 2, true)
	if show_relative_motion and relative_motion.length_squared() > 0.04:
		var delta := (relative_motion * 17).limit_length(75)
		var direction := delta.normalized()
		var start := marker + direction * 30
		var end := start + delta
		draw_line(start, end, recovery_color, 2, true)
		draw_polyline(PackedVector2Array([end - direction.rotated(0.6) * 7, end,
			end - direction.rotated(-0.6) * 7]), recovery_color, 2, true)
