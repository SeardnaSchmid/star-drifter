extends Control
# Hangar for the open world.

const Catalog := preload("res://ship_catalog.gd")
const Session := preload("res://game_session.gd")
var info := Label.new()

func _ready() -> void:
	get_tree().set_quit_on_go_back(true)
	Session.load_settings()
	var background := ColorRect.new()
	background.color = Color("#0b1220")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	column.add_child(heading("Patrouillenfregatte"))
	info.add_theme_font_size_override("font_size", 15)
	info.modulate = Color("#c0d3e4")
	info.custom_minimum_size.y = 86
	column.add_child(info)
	var launch := Button.new()
	launch.text = "Vom Frachthafen starten"
	launch.custom_minimum_size.y = 48
	launch.pressed.connect(func(): get_tree().change_scene_to_file("res://konvoi.tscn"))
	column.add_child(launch)
	# Controller: A starts right away.
	launch.grab_focus.call_deferred()
	column.add_child(heading("Steuerung: Neigung"))
	var sliders := GridContainer.new()
	sliders.columns = 3
	sliders.add_theme_constant_override("h_separation", 14)
	column.add_child(sliders)
	add_slider(sliders, "Grundhaltung (zu dir geneigt)", "home_pitch", 0, 70)
	add_slider(sliders, "Vollschub vorwärts nach", "tilt_forward", 5, 45)
	add_slider(sliders, "Vollschub rückwärts nach", "tilt_back", 5, 45)
	add_slider(sliders, "Vollschub links / rechts nach", "tilt_side", 5, 45)
	add_slider(sliders, "Totzone", "deadzone", 0, 10)
	var reset := Button.new()
	reset.text = "Standardwerte"
	reset.custom_minimum_size = Vector2(0, 44)
	reset.pressed.connect(func():
		Session.tilt = Session.TILT_DEFAULTS.duplicate()
		Session.save_settings()
		get_tree().reload_current_scene())
	column.add_child(reset)
	refresh()

func add_slider(grid: GridContainer, text: String, key: String, low: float, high: float) -> void:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 260
	grid.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 1
	slider.value = Session.tilt[key]
	slider.custom_minimum_size = Vector2(0, 44)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size.x = 50
	value.text = "%d°" % roundi(slider.value)
	grid.add_child(value)
	slider.value_changed.connect(func(v: float):
		Session.tilt[key] = v
		value.text = "%d°" % roundi(v)
		Session.save_settings())

func heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.modulate = Color("#7fffd4")
	return label

func refresh() -> void:
	var hull := Catalog.build(Catalog.PLAYER_FRIGATE)
	var fixed := 0
	var swiveling := 0
	for mount: Vector4 in Catalog.weapon_mounts(hull.id):
		if mount.w > 0.0:
			swiveling += 1
		else:
			fixed += 1
	info.text = Catalog.summary(hull) + "\nGeschütze · %d starr · %d schwenkbar" % [fixed, swiveling]
