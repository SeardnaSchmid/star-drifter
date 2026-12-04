extends Control

const INK := Color("#e1f3ff")
const QUIET := Color("#8da8be")
const CYAN := Color("#74e0eb")
const GOLD := Color("#ffc982")
const HOSTILE := Color("#ff8c83")
const RADAR_RANGE := 1500.0
const RING_CONTACT_LIMIT := 5
const RING_RADIUS := 88.0
const RING_RANGE := 650.0
const HIGHWAY_COLOR := Color("#7db9ff")

enum ContactKind { HIGHWAY, STATION, ROCK, SHIP, WRECK }

class Contact:
	var relative: Vector3
	var distance_squared: float
	var kind: ContactKind
	var label: String
	var locked: bool

	func _init(offset: Vector3, type: ContactKind, title: String, is_locked: bool) -> void:
		relative = Vector3(offset.x, 0.0, offset.z)
		distance_squared = relative.length_squared()
		kind = type
		label = title
		locked = is_locked

var flight
var destination := Vector3.ZERO
var destination_name := ""
var navigation_note := ""
var mode := ""
var help_visible := false
var surface := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.bg_color = Color("#0a1524eb")
	surface.border_color = Color("#36546a")
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(7)

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	if flight == null or not is_instance_valid(flight.ship):
		return
	var tuning: bool = flight.tuning_panel.visible
	var available: bool = flight.player_hp > 0 and not flight.needs_calibration and not flight.standby
	var show_cues: bool = available and not flight.docked and not flight.overview_selected
	if flight.overview_selected:
		draw_map_caption()
	else:
		var contacts: Array[Contact] = []
		if not tuning or show_cues:
			contacts = collect_contacts()
		if not tuning:
			draw_radar(Rect2(18, size.y - 192, 174, 174), contacts)
		draw_ship_readout(Rect2(size.x * 0.5 - 119, size.y - 68, 238, 50))
		if show_cues:
			draw_flight_cues(contacts)
	if help_visible:
		draw_shorthelp()

func text_at(point: Vector2, value: String, color := INK, font_size := 13, width := -1.0, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, point, value, alignment, width, font_size, color)

func panel(box: Rect2, heading: String) -> void:
	draw_style_box(surface, box)
	draw_line(box.position + Vector2(10, 0), box.position + Vector2(43, 0), CYAN, 2.0, true)
	text_at(box.position + Vector2(12, 19), heading, QUIET, 11)

func radar_position(center: Vector2, radius: float, point: Vector3) -> Vector2:
	var relative: Vector3 = point - flight.ship.position
	return center + Vector2(relative.x, relative.z) * (radius / RADAR_RANGE)

func collect_contacts() -> Array[Contact]:
	var contacts: Array[Contact] = []
	for highway_ring in flight.highway_rings:
		add_contact(contacts, highway_ring.position, ContactKind.HIGHWAY, "Plasmaring")
	for stop in range(flight.STOPS.size()):
		add_contact(contacts, flight.stop_position(stop), ContactKind.STATION, flight.STOPS[stop])
	add_contact(contacts, flight.stop_position(flight.TEST_HUB) + flight.TEST_BUOY_OFFSET, ContactKind.STATION, "Boje B")
	for rock in flight.sensor_asteroids:
		add_contact(contacts, rock.position, ContactKind.ROCK, "Asteroid")
	for target in flight.targets():
		if target.visible:
			add_contact(contacts, target.position, ContactKind.SHIP, flight.target_name(target), target == flight.locked)
	add_contact(contacts, flight.wreck_field, ContactKind.WRECK, "Wrackfeld")
	contacts.sort_custom(func(a: Contact, b: Contact): return a.distance_squared < b.distance_squared)
	return contacts

func add_contact(contacts: Array[Contact], point: Vector3, kind: ContactKind, label: String, locked := false) -> void:
	var relative: Vector3 = point - flight.ship.position
	var planar_distance := Vector2(relative.x, relative.z).length_squared()
	if planar_distance <= RADAR_RANGE * RADAR_RANGE:
		contacts.append(Contact.new(relative, kind, label, locked))

func contact_color(contact: Contact) -> Color:
	match contact.kind:
		ContactKind.HIGHWAY: return HIGHWAY_COLOR
		ContactKind.STATION: return CYAN
		ContactKind.SHIP: return GOLD if contact.locked else HOSTILE
		ContactKind.WRECK: return GOLD
		_: return INK

func draw_contact_symbol(point: Vector2, contact: Contact, scale_factor: float) -> void:
	var color := contact_color(contact)
	var radius := 4.5 * scale_factor
	var stroke := maxf(1.0, 1.65 * scale_factor)
	match contact.kind:
		ContactKind.HIGHWAY:
			draw_arc(point, radius, 0.0, TAU, 16, color, stroke, true)
		ContactKind.STATION:
			draw_rect(Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), color, false, stroke)
		ContactKind.SHIP:
			draw_colored_polygon(PackedVector2Array([point + Vector2.UP * radius * 1.3, point + Vector2.RIGHT * radius,
				point + Vector2.DOWN * radius * 1.3, point + Vector2.LEFT * radius]), color)
			if contact.locked:
				draw_arc(point, radius * 1.9, 0.0, TAU, 20, color, stroke, true)
		ContactKind.WRECK:
			draw_line(point - Vector2.ONE * radius, point + Vector2.ONE * radius, color, stroke, true)
			draw_line(point - Vector2(-1, 1) * radius, point + Vector2(-1, 1) * radius, color, stroke, true)
		ContactKind.ROCK:
			draw_circle(point, 2.7 * scale_factor, color, true, -1.0, true)

func draw_radar(box: Rect2, contacts: Array[Contact]) -> void:
	panel(box, "NAHRADAR")
	text_at(box.position + Vector2(113, 19), "1,5 km", QUIET, 11)
	var center := box.position + Vector2(box.size.x * 0.5, 96.0)
	const RADIUS := 62.0
	for fraction in [0.33, 0.66, 1.0]:
		draw_arc(center, RADIUS * fraction, 0.0, TAU, 48, Color("#294156"), 1.0, true)
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(center + direction * 13, center + direction * RADIUS, Color("#203549"), 1.0, true)
	text_at(center + Vector2(-4, -RADIUS + 11), "N", QUIET, 9.0)
	for contact in contacts:
		var point := center + Vector2(contact.relative.x, contact.relative.z) * (RADIUS / RADAR_RANGE)
		draw_contact_symbol(point, contact, 0.55)
	if not destination_name.is_empty():
		var waypoint := center + (radar_position(center, RADIUS, destination) - center).limit_length(RADIUS - 3.0)
		draw_circle(waypoint, 3.3, CYAN, false, 1.4, true)
	var nose := Vector2(-flight.ship.basis.z.x, -flight.ship.basis.z.z).normalized()
	draw_colored_polygon(PackedVector2Array([
		center + nose * 8.0, center - nose * 4.0 + nose.orthogonal() * 4.5,
		center - nose * 2.0, center - nose * 4.0 - nose.orthogonal() * 4.5,
	]), INK)

func draw_ship_readout(box: Rect2) -> void:
	draw_style_box(surface, box)
	var systems = flight.player_systems
	var weapons := "%d Geschütze" % flight.turrets.size()
	if systems.venting:
		weapons = "Geschütze entlüften"
	elif systems.overload > 0.0:
		weapons = "Geschütze überlastet"
	text_at(box.position + Vector2(9, 15), weapons, HOSTILE if systems.overload > 0.0 else QUIET, 10)
	var pos := box.position + Vector2(9, 33)
	draw_meter(pos, "Hülle", float(flight.player_hp) / flight.MAX_HP, CYAN)
	draw_meter(pos + Vector2(76, 0), "Reserve", flight.boost_charge / flight.BOOST_SECONDS, Color("#81b4fb"))
	draw_meter(pos + Vector2(152, 0), "Hitze", systems.heat / 100.0, HOSTILE if systems.heat >= 75 else GOLD)

func draw_meter(point: Vector2, label: String, amount: float, color: Color) -> void:
	var fraction := clampf(amount, 0.0, 1.0)
	text_at(point, label, INK, 9)
	text_at(point + Vector2(37, 0), "%d%%" % roundi(fraction * 100), color, 9, 31, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(point + Vector2(0, 6), Vector2(68, 3)), Color("#263c50"))
	draw_rect(Rect2(point + Vector2(0, 6), Vector2(68 * fraction, 3)), color)

func distance_to_destination() -> String:
	var distance: float = flight.ship.position.distance_to(destination)
	return "%.2f km" % (distance / 1000.0) if distance >= 1000.0 else "%.0f m" % distance

func draw_map_caption() -> void:
	var box := Rect2(18, size.y - 78, 298, 60)
	panel(box, "SEKTORKARTE")
	text_at(box.position + Vector2(12, 44), "%s · %s" % [destination_name, distance_to_destination()], CYAN, 13, 276)

func draw_shorthelp() -> void:
	var box := Rect2(size * 0.5 - Vector2(291, 204), Vector2(582, 408))
	panel(box, "KURZHILFE · F1")
	var columns := [
		["FLUG", "WASD · Schub und Seitenschub", "Maus · Ausrichten", "Ohne Schub · Automatisch bremsen", "C · Highway verlassen / Cruise abbrechen",
			"X · Abdocken oder Cruise", "F · Andocken oder Highway einfädeln", "Shift halten · Nachbrenner",
			"Z · Assistenz umschalten", "Mausrad · Flugzoom", "R · Neustart"],
		["KARTE & SYSTEME", "Tab · Sektorkarte öffnen / schließen", "Linksklick auf Karte · Ziel wählen",
			"Rechtsklick auf Karte · Temporärer Wegpunkt", "N · Nav-Ziel wechseln", "Q · Ziel aufschalten",
			"Maus 1 · Feuer", "V · Geschütze entlüften", "T / Shift+T · Testflug / Kollisionstest",
			"L · Hangar / Esc · Fenster schließen", "F4–F10 · Flugwerte, Zoomgrenzen unter F4"],
	]
	for column in range(columns.size()):
		var point := box.position + Vector2(16 + column * 285, 52)
		text_at(point, columns[column][0], CYAN, 12)
		for row in range(1, columns[column].size()):
			text_at(point + Vector2(0, row * 22), columns[column][row], INK, 12)
	var info := box.position + Vector2(16, 317)
	draw_line(info - Vector2(0, 15), info + Vector2(550, -15), Color("#36546a"), 1.0, true)
	text_at(info, "%s · %s" % [destination_name, distance_to_destination()], CYAN, 14, 550)
	var systems := "%s · Nachbrenner %d%%" % [mode, roundi(100.0 * flight.boost_charge / flight.BOOST_SECONDS)]
	if not navigation_note.is_empty():
		systems += " · " + navigation_note
	text_at(info + Vector2(0, 25), systems, QUIET, 12, 550)
	if is_instance_valid(flight.locked):
		var range_to_target: float = flight.ship.position.distance_to(flight.locked.position)
		text_at(info + Vector2(0, 50), "Ziel erfasst · %s · %.0f m" % [flight.target_name(flight.locked), range_to_target], GOLD, 12, 550)
	text_at(info + Vector2(0, 74), "Flugwerte: Mausrad ändern · Linksklick speichern · Esc verwerfen", QUIET, 11)

func draw_flight_cues(contacts: Array[Contact]) -> void:
	var center: Vector2 = flight.camera.unproject_position(flight.ship.position)
	var speed: float = flight.velocity.length()
	draw_contact_bearings(center, contacts)
	var point := Vector2(center.x - 54.0, minf(center.y + 60.0, size.y - 90.0))
	var label := "%.0f m/s" % speed
	draw_string_outline(ThemeDB.fallback_font, point, label, HORIZONTAL_ALIGNMENT_CENTER, 108, 18, 3, Color("#080d17"))
	text_at(point, label, INK, 18, 108, HORIZONTAL_ALIGNMENT_CENTER)

func draw_contact_bearings(center: Vector2, contacts: Array[Contact]) -> void:
	var directions: Array[Vector2] = []
	for contact in contacts:
		if contact.distance_squared > RING_RANGE * RING_RANGE:
			break
		if contact.distance_squared < 1.0:
			continue
		var bearing: Vector2 = flight.screen_motion(contact.relative).normalized()
		if directions.any(func(other: Vector2): return other.dot(bearing) > 0.968):
			continue
		if directions.is_empty():
			draw_arc(center, RING_RADIUS, 0.0, TAU, 80, Color("#6a99b829"), 1.0, true)
		var proximity := 1.0 - sqrt(contact.distance_squared) / RING_RANGE
		var angle := bearing.angle()
		var span := lerpf(0.055, 0.16, proximity)
		draw_arc(center, RING_RADIUS, angle - span, angle + span, 12, Color(0.76, 0.89, 0.94, 0.24 + 0.58 * proximity), 2.3, true)
		directions.append(bearing)
		if directions.size() >= RING_CONTACT_LIMIT:
			return
