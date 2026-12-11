extends Control

const INK := Color("#e1f3ff")
const QUIET := Color("#8da8be")
const CYAN := Color("#74e0eb")
const GOLD := Color("#ffc982")
const HOSTILE := Color("#ff8c83")
const RADAR_RANGE := 1500.0
const HIGHWAY_COLOR := Color("#7db9ff")
# First-sighting bloom: seconds the discovery ring lives after a point of
# interest appeared on screen for the first time.
const BLOOM_TIME := 0.9

enum ContactKind { HIGHWAY, STATION, ROCK, SHIP, WRECK }

class Contact:
	var relative: Vector3
	var distance_squared: float
	var kind: ContactKind
	var label: String
	var locked: bool
	var extent := 0.0  # body radius in metres (rocks)
	var unknown := false  # never yet seen on screen: drawn as "?"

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
# Speed readout under the ship (tuning.cfg [hud]): number size px, unit size px,
# distance below the ship px, opacity 0–1.
var speed_size := 13.0
var speed_unit_size := 9.0
var speed_offset := 46.0
var speed_alpha := 0.75
var surface := StyleBoxFlat.new()
# Discovery memory: a point of interest stays "?" on the near radar until the
# pilot has actually seen it on screen. `seen` remembers the sighting for the
# whole route; `bloom` counts the discovery ring down once it has started.
var seen := {}     # label -> true once spotted in the camera view
var bloom := {}    # label -> seconds left of the first-sighting ring

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.bg_color = Color("#0a1524eb")
	surface.border_color = Color("#36546a")
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(7)

func _process(dt: float) -> void:
	for label in bloom.keys():
		bloom[label] = float(bloom[label]) - dt
		if float(bloom[label]) <= 0.0:
			bloom.erase(label)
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
			draw_lead_marker()
			draw_damage_flash()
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
	add_contact(contacts, flight.test_buoy_position(), ContactKind.STATION, "Boje B")
	for rock in flight.sensor_asteroids:
		var rock_contact := add_contact(contacts, rock.position, ContactKind.ROCK, "Asteroid")
		if rock_contact != null:
			rock_contact.extent = rock.get_meta("radius", 10.0)
	for target in flight.targets():
		if target.visible:
			add_contact(contacts, target.position, ContactKind.SHIP, flight.target_name(target), target == flight.locked)
	add_contact(contacts, flight.wreck_field, ContactKind.WRECK, "Wrackfeld")
	add_contact(contacts, flight.relay_run.landmark, ContactKind.WRECK, "Kreuzerwrack")
	add_contact(contacts, flight.relay_run.approach_point, ContactKind.STATION, "Anflugbake")
	add_contact(contacts, flight.relay_run.waystation, ContactKind.STATION, flight.relay_run.waystation_name)
	contacts.sort_custom(func(a: Contact, b: Contact): return a.distance_squared < b.distance_squared)
	return contacts

func add_contact(contacts: Array[Contact], point: Vector3, kind: ContactKind, label: String, locked := false) -> Contact:
	var relative: Vector3 = point - flight.ship.position
	var planar_distance := Vector2(relative.x, relative.z).length_squared()
	if planar_distance > RADAR_RANGE * RADAR_RANGE:
		return null
	var contact := Contact.new(relative, kind, label, locked)
	# Points of interest (gates, stations, wrecks) stay "?" until the pilot has
	# really seen them: the near radar is a sketchbook, not a truth table. Rocks
	# and ships keep showing – hiding hazards or bandits would be cheap tricks.
	if kind == ContactKind.HIGHWAY or kind == ContactKind.STATION or kind == ContactKind.WRECK:
		spot(contact, point)
		contact.unknown = not seen.has(label)
	contacts.append(contact)
	return contact

# Records a first sighting: a point of interest counts as seen once it lies in
# the camera frustum AND its projection lands inside the viewport – so a contact
# only leaves the "?" when the pilot could actually have looked at it.
func spot(contact: Contact, point: Vector3) -> void:
	if seen.has(contact.label) or flight.camera == null:
		return
	if not flight.camera.is_position_in_frustum(point):
		return
	if not Rect2(Vector2.ZERO, size).has_point(flight.camera.unproject_position(point)):
		return
	seen[contact.label] = true
	bloom[contact.label] = BLOOM_TIME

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
	if contact.unknown:
		# Unidentified point of interest: a large "?" stands out of the field.
		var font := ThemeDB.fallback_font
		var mark := point + Vector2(-5.0, 6.0)
		draw_string_outline(font, mark, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 3, Color("#0a1524"))
		draw_string(font, mark, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, GOLD)
		return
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
			# Quiet outline at true size, so a field, a lone rock and the gaps read.
			var outline := maxf(1.6, contact.extent * scale_factor * RADAR_SCALE)
			draw_arc(point, outline, 0.0, TAU, 14, Color(QUIET, 0.8), 1.0, true)

# Near radar pixels per metre at symbol scale 1 (RADIUS 62 px over the range).
const RADAR_SCALE := 62.0 / RADAR_RANGE / 0.55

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
		draw_contact_name(point, contact)
		draw_sighting_bloom(point, contact)
	if not destination_name.is_empty():
		var waypoint := center + (radar_position(center, RADIUS, destination) - center).limit_length(RADIUS - 3.0)
		draw_circle(waypoint, 3.3, CYAN, false, 1.4, true)
	var nose := Vector2(-flight.ship.basis.z.x, -flight.ship.basis.z.z).normalized()
	draw_colored_polygon(PackedVector2Array([
		center + nose * 8.0, center - nose * 4.0 + nose.orthogonal() * 4.5,
		center - nose * 2.0, center - nose * 4.0 - nose.orthogonal() * 4.5,
	]), INK)

# The name of a point of interest appears once it has been seen on screen –
# naming IS the discovery reward. Rings stay unlabeled (they are many and all
# alike); wrecks and stations earn their text.
func draw_contact_name(point: Vector2, contact: Contact) -> void:
	if not seen.has(contact.label):
		return
	if contact.kind != ContactKind.STATION and contact.kind != ContactKind.WRECK:
		return
	var alpha := 1.0
	if bloom.has(contact.label):
		alpha = 1.0 - float(bloom[contact.label]) / BLOOM_TIME
	text_at(point + Vector2(6.0, 3.0), contact.label, Color(QUIET, alpha), 9)

# First-sighting ring: a halo that expands out of the symbol and fades.
func draw_sighting_bloom(point: Vector2, contact: Contact) -> void:
	if not bloom.has(contact.label):
		return
	var progress := 1.0 - float(bloom[contact.label]) / BLOOM_TIME
	draw_arc(point, 3.0 + progress * 9.0, 0.0, TAU, 24,
		Color(contact_color(contact), 1.0 - progress), 1.4, true)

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
	var box := Rect2(18, size.y - 78, minf(400, size.x - 36), 60)
	panel(box, "SEKTORKARTE · " + flight.level.display_name)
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
			"L · Spiel neu laden / Esc · Hangar, Fenster schließen", "F1 · Menü (Flugwerte, Anzeige, Tests) / F4 · Szenen"],
	]
	if flight.pad_active:
		columns = [
			["FLUG · CONTROLLER", "Linker Stick ←→ · Bug drehen", "RT · Schub vorwärts (stufenlos)", "Rechter Stick ←→ · Seitenschub",
				"Rechter Stick ↑↓ · Feinschub vor/zurück", "LT · Bremsen (stufenlos)", "LT im Stand halten · Rückwärts",
				"L3 halten · Nachbrenner", "X · Abdocken oder Cruise", "A · Andocken oder Highway einfädeln", "B · Assistenz umschalten"],
			["KARTE & SYSTEME", "Y / View · Sektorkarte öffnen / schließen", "R3 · Nächstes Ziel aufschalten",
				"RB · Feuer / LB · (Sekundärwaffe, später)", "Steuerkreuz ↑↓ · Flugzoom", "Steuerkreuz ← · Geschütze entlüften", "Steuerkreuz → · Nav-Ziel wechseln",
				"Start · Kurzhilfe / B · Schließen", "Maus bewegen · zurück zur Maus"],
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

func draw_flight_cues(_contacts: Array[Contact]) -> void:
	var center: Vector2 = flight.camera.unproject_position(flight.ship.position)
	var speed: float = flight.velocity.length()
	# Small, quiet number with a smaller unit, centred under the hull.
	var font := ThemeDB.fallback_font
	var number := "%d" % roundi(speed)
	var unit := " m/s"
	var number_width := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, int(speed_size)).x
	var unit_width := font.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, int(speed_unit_size)).x
	var point := Vector2(center.x - (number_width + unit_width) * 0.5, minf(center.y + speed_offset, size.y - 90.0))
	var shadow := Color("#080d17", 0.8 * speed_alpha)
	draw_string_outline(font, point, number, HORIZONTAL_ALIGNMENT_LEFT, -1, int(speed_size), 2, shadow)
	draw_string(font, point, number, HORIZONTAL_ALIGNMENT_LEFT, -1, int(speed_size), Color(INK, speed_alpha))
	var unit_point := point + Vector2(number_width, 0)
	draw_string_outline(font, unit_point, unit, HORIZONTAL_ALIGNMENT_LEFT, -1, int(speed_unit_size), 2, shadow)
	draw_string(font, unit_point, unit, HORIZONTAL_ALIGNMENT_LEFT, -1, int(speed_unit_size), Color(QUIET, speed_alpha))

# Firing solution: where a shot loosed right now will meet a locked hostile,
# iterated twice so the lead converges even at short range. Fly the nose so the
# diamond sits on the bandit.
func draw_lead_marker() -> void:
	var target: CharacterBody3D = flight.locked
	if target == null or not flight.combat_active() or not flight.is_hostile(target):
		return
	var shot_speed: float = flight.player_shot_speed() * flight.zoom
	if shot_speed <= 0.0:
		return
	var muzzle: Vector3 = flight.ship.to_global(Vector3(0, 0.5, -0.7 * flight.zoom))
	var target_position: Vector3 = target.global_position
	var target_speed: Vector3 = target.velocity
	var predicted: Vector3 = target_position
	for _pass in range(2):
		var to_target: Vector3 = predicted - muzzle
		to_target.y = 0.0
		var time_of_flight: float = to_target.length() / shot_speed
		predicted = target_position + target_speed * time_of_flight
	var aim_pixel: Vector2 = flight.camera.unproject_position(predicted)
	var target_pixel: Vector2 = flight.camera.unproject_position(target_position)
	var range_to_target: float = target_position.distance_to(flight.ship.position)
	if aim_pixel.distance_to(target_pixel) < 4.0 or range_to_target < 12.0:
		# Close or effectively stationary: the solution is the target itself.
		draw_circle(target_pixel, 5.0, GOLD, false, 2.0, true)
		return
	# Dashed rail from the bandit to where the shots land.
	var segments := 9
	for i in range(segments):
		var from := target_pixel.lerp(aim_pixel, float(i) / segments)
		var to := target_pixel.lerp(aim_pixel, float(i + 1) / segments)
		if i % 2 == 0:
			draw_line(from, to, Color(GOLD, 0.55), 1.6, true)
	# Aim diamond, brighter when the bandit is inside effective range.
	var hot := range_to_target < 700.0
	var color := Color.WHITE if hot else GOLD
	draw_colored_polygon(PackedVector2Array([aim_pixel + Vector2.UP * 8, aim_pixel + Vector2.RIGHT * 5,
		aim_pixel + Vector2.DOWN * 8, aim_pixel + Vector2.LEFT * 5]), color)
	var range_text := "%dm" % roundi(range_to_target)
	text_at(aim_pixel + Vector2(10, -10), range_text, color, 12)

# Red/blue vignette that flares with the last hit taken: cyan for shield hits,
# red for hull hits.
func draw_damage_flash() -> void:
	var systems: Variant = flight.player_systems
	var amount: float = maxf(float(systems.shield_flash) / 0.2, float(systems.hull_flash) / 0.16)
	if amount <= 0.0:
		return
	var flash: float = clampf(amount, 0.0, 1.0)
	var color := Color("#63e1fc") if float(systems.shield_flash) > 0.0 else Color("#ff5d55")
	var border := 34.0 * flash
	draw_rect(Rect2(0, 0, size.x, border), Color(color, 0.55 * flash))
	draw_rect(Rect2(0, size.y - border, size.x, border), Color(color, 0.55 * flash))
	draw_rect(Rect2(0, 0, border, size.y), Color(color, 0.55 * flash))
	draw_rect(Rect2(size.x - border, 0, border, size.y), Color(color, 0.55 * flash))
