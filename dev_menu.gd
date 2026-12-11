extends CanvasLayer
# F1 developer menu: everything that used to hang on separate F keys (flight
# values, nozzle display) plus view switches, tests and the scene loader.
# F4 opens it on the scene list; digits 1–9 load a scene directly.

const Scenes := preload("res://dev_scenes.gd")
const Session := preload("res://game_session.gd")
const INK := Color("#e1f3ff")
const CYAN := Color("#74e0eb")

var flight: Node
var panel := PanelContainer.new()
var pages := TabContainer.new()
var toggles: Dictionary = {}

func setup(owner_flight: Node) -> void:
	visible = false
	flight = owner_flight
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var backdrop := ColorRect.new()
	backdrop.color = Color("#07111dcc")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	backdrop.resized.connect(func(): fit_panel(backdrop.size))
	fit_panel(backdrop.size)
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#182631")
	surface.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", surface)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title := Label.new()
	title.text = "Spielmenü"
	title.add_theme_color_override("font_color", CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "Schließen · Esc"
	close.pressed.connect(hide_menu)
	header.add_child(close)
	box.add_child(pages)
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	build_scene_page()
	build_tuning_page()
	build_view_page()
	build_test_page()
	hide_menu()

func fit_panel(view: Vector2) -> void:
	var extent := (view - Vector2(32, 32)).min(Vector2(650, 540)).max(Vector2.ONE)
	panel.offset_left = -extent.x / 2
	panel.offset_right = extent.x / 2
	panel.offset_top = -extent.y / 2
	panel.offset_bottom = extent.y / 2

func page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pages.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list

func button(list: VBoxContainer, text: String, action: Callable) -> Button:
	var entry := Button.new()
	entry.text = text
	entry.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	entry.tooltip_text = text
	entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
	entry.focus_mode = Control.FOCUS_ALL
	entry.pressed.connect(action)
	list.add_child(entry)
	return entry

func toggle(list: VBoxContainer, id: String, text: String, on: bool, action: Callable) -> void:
	var entry := CheckButton.new()
	entry.text = text
	entry.button_pressed = on
	entry.focus_mode = Control.FOCUS_ALL
	entry.toggled.connect(action)
	list.add_child(entry)
	toggles[id] = entry

func build_scene_page() -> void:
	var list := page("Szenen")
	button(list, "Neues Zufallsgebiet", func(): random_sector())
	button(list, "Startgebiet (Solar)", func(): authored_sector())
	for index in range(Scenes.SCENES.size()):
		var id: String = Scenes.SCENES[index].id
		button(list, "%d · %s" % [index + 1, Scenes.SCENES[index].label], func(): load_scene(id))
	button(list, "Zufällige Szene", func(): load_scene(Scenes.SCENES[randi() % Scenes.SCENES.size()].id))


func random_sector() -> void:
	hide_menu()
	Session.sector_selected_in_menu = true
	Session.sector_seed = randi_range(1, 1_000_000_000)
	get_tree().reload_current_scene()

func authored_sector() -> void:
	hide_menu()
	Session.sector_selected_in_menu = true
	Session.sector_seed = 0
	get_tree().reload_current_scene()

func build_tuning_page() -> void:
	var list := page("Flugwerte")
	var parameters: Array = flight.tuning_panel.PARAMETERS
	for index in range(parameters.size()):
		var at := index
		button(list, parameters[index].label, func():
			hide_menu()
			flight.tuning_panel.open(at))

func build_view_page() -> void:
	var list := page("Anzeige")
	toggle(list, "hud", "HUD und Zielmarker", true, func(on: bool): flight.pilot_hud.get_parent().visible = on)
	toggle(list, "sight", "Sichtweiten nach Objektklasse", true, func(on: bool): flight.sight_ranges.enabled = on)
	toggle(list, "gravity", "Gravitationsradar am Schiffsring", true, func(on: bool): flight.gravity_radar.enabled = on)
	toggle(list, "topdown", "Highway/Cruise in Draufsicht (Zoom + Vorlauf)", true, func(on: bool): flight.highway_view.topdown = on)
	toggle(list, "streaks", "Geschwindigkeitsschlieren (leicht)", false, func(on: bool): flight.highway_view.streaks = on)
	toggle(list, "tunnel", "Highway-Tunneleffekt", true, func(on: bool): flight.highway_tunnel.enabled = on)
	toggle(list, "nozzles", "Düsen zeigen echten Schub", flight.nozzles_show_real_thrust, func(on: bool):
		flight.tuning_panel.values["thrust_view"] = 1.0 if on else 0.0
		flight.apply_flight_tuning(flight.tuning_panel.values)
		flight.store_tuning_file(flight.tuning_panel.values))
	toggle(list, "help", "Kurzhilfe einblenden", false, func(on: bool):
		flight.pilot_hud.help_visible = on
		flight.update_desktop_input_mode())

func build_test_page() -> void:
	var list := page("Tests")
	button(list, "Neustart (R)", func():
		hide_menu()
		flight.restart())
	button(list, "Testflug Testbucht (T)", func():
		hide_menu()
		flight.start_test_flight())
	button(list, "Kollisionstest (Shift+T)", func():
		hide_menu()
		flight.open_test_bay())

func load_scene(id: String) -> void:
	hide_menu()
	Scenes.load_scene(flight, id)

func show_menu(tab := -1) -> void:
	if tab >= 0:
		pages.current_tab = tab
	toggles.nozzles.set_pressed_no_signal(flight.nozzles_show_real_thrust)
	toggles.help.set_pressed_no_signal(flight.pilot_hud.help_visible)
	visible = true
	get_tree().paused = true
	var scroll := pages.get_current_tab_control() as ScrollContainer
	scroll.get_child(0).get_child(0).grab_focus()
	flight.update_desktop_input_mode()

func hide_menu() -> void:
	if visible and is_inside_tree():
		get_tree().paused = false
	visible = false
	if flight != null:
		flight.update_desktop_input_mode()

# While the flight scene is paused the menu owns its shortcuts. Let the GUI
# handle navigation, scrolling and activation of the focused control.
func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo:
		if handle_key(event.physical_keycode):
			get_viewport().set_input_as_handled()

# Returns true when the key was used by the menu.
func handle_key(key: Key) -> bool:
	if key != KEY_TAB:  # the map may be opened during a scripted pass
		hold_velocity = Vector3.ZERO
		course.clear()
	if key == KEY_F1:
		if visible:
			hide_menu()
		else:
			show_menu()
		return true
	if key == KEY_F4:
		if visible and pages.current_tab == 0:
			hide_menu()
		else:
			show_menu(0)
		return true
	if not visible:
		return false
	if key == KEY_ESCAPE:
		hide_menu()
		return true
	if pages.current_tab == 0 and key >= KEY_1 and key <= KEY_9:
		var index := int(key - KEY_1)
		if index < Scenes.SCENES.size():
			load_scene(Scenes.SCENES[index].id)
		return true
	return false

# Quick checks without flying there: `-- --scene=highway --shots=2,6 --shot-dir=/tmp/x`
# loads the scene, saves a screenshot at each listed second, then quits.
var shot_times: Array[float] = []
# Scenes that need a dead-straight pass at fixed speed set this; any key clears it.
var hold_velocity := Vector3.ZERO
# Timed course changes for a held pass: [{at: seconds after load, velocity}].
var course: Array[Dictionary] = []
var course_clock := 0.0
var presses: Array[Dictionary] = []
var shot_dir := ""
var shot_clock := 0.0

func start_from_command_line() -> void:
	var scene := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			scene = argument.trim_prefix("--scene=")
		elif argument.begins_with("--shots="):
			for value in argument.trim_prefix("--shots=").split(","):
				shot_times.append(float(value))
		elif argument.begins_with("--menu="):
			show_menu.call_deferred(int(argument.trim_prefix("--menu=")))
		elif argument.begins_with("--press="):
			# --press=F@2.5,F@9 taps a key at that second.
			for entry in argument.trim_prefix("--press=").split(","):
				var parts := entry.split("@")
				presses.append({"key": OS.find_keycode_from_string(parts[0]), "at": float(parts[1])})
		elif argument == "--streaks":
			flight.highway_view.streaks = true
			toggles.streaks.set_pressed_no_signal(true)
		elif argument.begins_with("--shot-dir="):
			shot_dir = argument.trim_prefix("--shot-dir=")
	if not scene.is_empty():
		Scenes.load_scene.call_deferred(flight, scene)
	set_process(not shot_times.is_empty())

func _physics_process(dt: float) -> void:
	if get_tree().paused:
		return
	course_clock += dt
	while not course.is_empty() and course_clock >= course[0].at:
		hold_velocity = course.pop_front().velocity
	if hold_velocity != Vector3.ZERO:
		flight.velocity = hold_velocity
		flight.ship.velocity = hold_velocity

func _process(dt: float) -> void:
	shot_clock += dt
	while not presses.is_empty() and shot_clock >= presses[0].at:
		var key: Key = presses.pop_front().key
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			event.pressed = down
			Input.parse_input_event(event)
	if shot_times.is_empty() or shot_clock < shot_times[0]:
		return
	var path := "%s/shot_%05.1f.png" % [shot_dir if not shot_dir.is_empty() else "user://", shot_times.pop_front()]
	get_viewport().get_texture().get_image().save_png(path)
	print("DEV_SHOT ", path, "  view %.0f m  station %.0f m  wreck %.0f m" % [
		flight.camera.size,
		flight.ship.position.distance_to(flight.relay_run.waystation),
		flight.ship.position.distance_to(flight.relay_run.landmark)])
	if shot_times.is_empty():
		get_tree().quit()
