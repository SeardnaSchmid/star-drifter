extends RefCounted
# Ship platforms (hulls) and their hardpoint modules. Flight stats derive from
# the modules: forces add up, and every module's mass adds to total mass and
# rotational inertia (heavier = slower to accelerate, turn and stop).

enum Kind { MAIN, RETRO, LATERAL, RCS, CARGO, ARMOR }
const PLAYER_FRIGATE := "patrol_frigate"
# Starter ship: an old tramp freighter with one big fixed gun bolted to the bow.
const TRAMP_FREIGHTER := "tramp_freighter"
const TRAMP_OUTLINE := [
	Vector2(-0.34, -0.5), Vector2(0.34, -0.5), Vector2(0.5, -0.36),
	Vector2(0.5, 0.42), Vector2(0.42, 0.5), Vector2(-0.42, 0.5),
	Vector2(-0.5, 0.42), Vector2(-0.5, -0.36),
]
# Bow gun mount: fraction of length toward the bow (negative y = forward).
const TRAMP_GUN_Y := -0.12
const PATROL_OUTLINE := [
	Vector2(-0.19, -0.5), Vector2(0.19, -0.5), Vector2(0.34, -0.36),
	Vector2(0.5, -0.08), Vector2(0.46, 0.35), Vector2(0.34, 0.5),
	Vector2(-0.34, 0.5), Vector2(-0.46, 0.35), Vector2(-0.5, -0.08), Vector2(-0.34, -0.36),
]
const PATROL_RCS_ARM := 0.35

# id, name, role, length m, beam m, stock mass kg, main accel m/s²,
# reverse / lateral force as share of main, turn accel deg/s², max turn deg/s,
# cruise m/s, max m/s. Stock = hull with its standard modules, unloaded.
const BOW_OUTLINE := [
	Vector2(-0.15, -0.5), Vector2(0.15, -0.5), Vector2(0.5, -0.16),
	Vector2(0.5, 0.36), Vector2(0.31, 0.5), Vector2(-0.31, 0.5),
	Vector2(-0.5, 0.36), Vector2(-0.5, -0.16),
]
const PLATFORMS := [
	["light_fighter", "Light Fighter", "fighter", 14.0, 9.0, 26000.0, 8.0, 0.7, 0.72, 220.0, 105.0, 9.0, 12.0],
	["medium_fighter", "Medium Fighter", "fighter", 23.0, 15.0, 72000.0, 5.0, 0.72, 0.52, 115.0, 65.0, 8.0, 11.0],
	["heavy_fighter", "Heavy Fighter", "fighter", 32.0, 21.0, 146000.0, 3.2, 0.6, 0.45, 60.0, 55.0, 6.0, 8.0],
	["frigate", "Fregatte", "frigate", 65.0, 27.0, 820000.0, 2.8, 0.73, 0.27, 24.0, 28.0, 7.0, 10.0],
	[PLAYER_FRIGATE, "Patrouillenfregatte", PLAYER_FRIGATE, 38.0, 21.0, 180000.0, 18.0, 1.05, 0.70, 300.0, 158.0, 300.0, 375.0],
	[TRAMP_FREIGHTER, "Packesel", TRAMP_FREIGHTER, 34.0, 17.0, 230000.0, 9.0, 0.55, 0.4, 60.0, 70.0, 150.0, 200.0],
	["light_freighter", "Leichter Frachter", "freighter", 38.0, 20.0, 190000.0, 2.0, 0.5, 0.3, 28.0, 40.0, 7.0, 9.0],
	["medium_freighter", "Mittlerer Frachter", "freighter", 75.0, 31.0, 680000.0, 1.3, 0.45, 0.25, 11.0, 28.0, 9.0, 12.0],
	["heavy_freighter", "Schwerer Frachter", "freighter", 145.0, 57.0, 4200000.0, 0.9, 0.4, 0.22, 5.0, 18.0, 12.0, 15.0],
	["superheavy_freighter", "Überschwerer Frachter", "freighter", 300.0, 100.0, 24000000.0, 0.6, 0.38, 0.2, 2.2, 12.0, 15.0, 20.0],
]

# Hull the pilot starts in: tuning.cfg [ship] start_hull, read once per scene start.
static func start_hull() -> String:
	var file := ConfigFile.new()
	var id := TRAMP_FREIGHTER
	if file.load("res://tuning.cfg") == OK:
		id = String(file.get_value("ship", "start_hull", id))
	return id if id in [PLAYER_FRIGATE, TRAMP_FREIGHTER] else TRAMP_FREIGHTER

static func module(kind: Kind, mass: float, force: float, pos: Vector2) -> Dictionary:
	# pos: x = starboard, y = toward the bow (metres from the centre of mass).
	return {"kind": kind, "mass": mass, "force": force, "pos": pos}

static func platform(id: String) -> Array:
	for p in PLATFORMS:
		if p[0] == id:
			return p
	return PLATFORMS[1]

# Builds a hull with its stock modules, plus optional extra navigation
# thrusters and payload (cargo for freighters, armour for fighters).
static func build(id: String, nav_thrusters := false, loaded := false) -> Dictionary:
	var p := platform(id)
	var length: float = p[3]
	var beam: float = p[4]
	var stock_mass: float = p[5]
	var freighter: bool = p[2] == "freighter" or id == TRAMP_FREIGHTER
	var main: float = p[6] * stock_mass
	var modules: Array[Dictionary] = []
	modules.append(module(Kind.MAIN, stock_mass * 0.08, main, Vector2(0, -length * 0.45)))
	modules.append(module(Kind.RETRO, stock_mass * 0.03, main * p[7], Vector2(0, length * 0.45)))
	modules.append(module(Kind.LATERAL, stock_mass * 0.03, main * p[8], Vector2(0, length * 0.1)))
	var rcs_positions := [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]
	var patrol := id == PLAYER_FRIGATE
	var rcs_arm := PATROL_RCS_ARM if patrol else 0.32
	for corner in rcs_positions:
		modules.append(module(Kind.RCS, stock_mass * 0.005, 0.0, corner * Vector2(beam * 0.45, length * rcs_arm)))
	var cargo_pairs := maxi(1, roundi(length / 10.0))
	if freighter:
		for i in range(cargo_pairs):
			var y := lerpf(length * 0.28, -length * 0.3, (i + 0.5) / cargo_pairs)
			for side in [-1, 1]:
				modules.append(module(Kind.CARGO, stock_mass * 0.12 / (2 * cargo_pairs), 0.0, Vector2(side * beam * 0.3, y)))
	var module_mass := 0.0
	for m in modules:
		module_mass += m.mass
	var hull_mass := stock_mass - module_mass
	# Size the stock turning thrusters so the stock ship reaches its turn accel.
	var stock_inertia: float = mass_properties(hull_mass, length, beam, p[2], modules).inertia
	# Side jets form a couple: one bow thruster and the opposite stern thruster.
	var stock_lever := 2.0 * length * rcs_arm if patrol else 4.0 * beam * 0.45
	var rcs_force := deg_to_rad(p[9]) * stock_inertia / stock_lever
	for m in modules:
		if m.kind == Kind.RCS:
			m.force = rcs_force
	if nav_thrusters:
		for corner in rcs_positions:
			modules.append(module(Kind.RCS, stock_mass * 0.01, rcs_force, corner * Vector2(beam * 0.5, length * 0.16)))
	if loaded:
		if freighter:
			for m in modules:
				if m.kind == Kind.CARGO:
					m.mass += stock_mass * 0.6 / (2 * cargo_pairs)
					m.loaded = true
		else:
			for side in [-1, 1]:
				modules.append(module(Kind.ARMOR, stock_mass * 0.175, 0.0, Vector2(side * beam * 0.33, -length * 0.15)))
	var hull := {"id": id, "name": p[1], "role": p[2], "length": length, "beam": beam,
		"hull_mass": hull_mass, "stock_mass": stock_mass, "modules": modules,
		"thrust": 0.0, "reverse": 0.0, "lateral": 0.0, "torque": 0.0}
	var mass := hull_mass
	for m in modules:
		mass += m.mass
		match m.kind:
			Kind.MAIN: hull.thrust += m.force
			Kind.RETRO: hull.reverse += m.force
			Kind.LATERAL: hull.lateral += m.force
			Kind.RCS: hull.torque += m.force * (absf(m.pos.y) * 0.5 if patrol else absf(m.pos.x))
	hull.mass = mass
	var properties := mass_properties(hull_mass, length, beam, p[2], modules)
	hull.inertia = properties.inertia
	hull.center_of_mass = properties.center
	# Extra mass also costs top speed and turn rate, not only acceleration.
	var burden := sqrt(stock_mass / mass)
	var agility := minf(1.4, sqrt(hull.torque / (rcs_force * stock_lever)))
	hull.max_turn_deg = p[10] * burden * agility
	hull.cruise = p[11] * burden
	hull.max_speed = p[12] * burden
	return hull

# Mount position is a fraction of beam and length, followed by facing and traverse in degrees.
static func weapon_mounts(id: String) -> Array:
	match id:
		TRAMP_FREIGHTER:
			return [Vector4(0, TRAMP_GUN_Y, 0, 0)]
		PLAYER_FRIGATE:
			return [Vector4(-0.26, -0.19, 40, 100), Vector4(0.26, -0.19, -40, 100),
				Vector4(-0.27, 0.23, 140, 105), Vector4(0.27, 0.23, -140, 105)]
		"light_fighter":
			return [Vector4(0, -0.4, 0, 0)]
		"medium_fighter":
			return [Vector4(-0.2, -0.29, 0, 0), Vector4(0.2, -0.29, 0, 0), Vector4(0, 0.12, 0, 70)]
		"frigate":
			return [Vector4(-0.29, -0.17, 75, 85), Vector4(0.29, -0.17, -75, 85), Vector4(0, 0.24, 180, 90)]
	return [Vector4(-0.36, -0.25, 90, 160), Vector4(0.36, -0.25, -90, 160),
		Vector4(-0.36, 0.25, 90, 160), Vector4(0.36, 0.25, -90, 160)]

static func outline(role: String) -> Array:
	match role:
		PLAYER_FRIGATE: return PATROL_OUTLINE
		TRAMP_FREIGHTER: return TRAMP_OUTLINE
	return BOW_OUTLINE

static func hull_footprint(role: String, length: float, beam: float) -> Vector2:
	if role == PLAYER_FRIGATE or role == TRAMP_FREIGHTER:
		return Vector2(beam, length)
	return Vector2(beam * 0.52, length) if role == "fighter" else Vector2(beam * 0.63, length * 0.98)

# Uniform chassis footprint and catalog module masses. Inventory locations use
# +Y toward the bow, while the physics body's local +Z points toward the stern.
static func mass_properties(hull_mass: float, length: float, beam: float, role: String,
		modules: Array[Dictionary]) -> Dictionary:
	var dimensions := hull_footprint(role, length, beam)
	var shape := outline(role)
	var doubled_area := 0.0
	var centroid_sum := Vector2.ZERO
	var moment_sum := 0.0
	for index in range(shape.size()):
		var first: Vector2 = shape[index] * dimensions
		var second: Vector2 = shape[(index + 1) % shape.size()] * dimensions
		var cross := first.cross(second)
		doubled_area += cross
		centroid_sum += (first + second) * cross
		moment_sum += (first.length_squared() + first.dot(second) + second.length_squared()) * cross
	var hull_center := centroid_sum / (3.0 * doubled_area)
	var mass := hull_mass
	var first_moment := hull_center * hull_mass
	var inertia_at_origin := hull_mass * moment_sum / (6.0 * doubled_area)
	for m in modules:
		var at := Vector2(m.pos.x, -m.pos.y)
		mass += m.mass
		first_moment += at * m.mass
		inertia_at_origin += m.mass * at.length_squared()
		if m.kind == Kind.CARGO:
			var size := cargo_size(beam, length)
			inertia_at_origin += m.mass * size.length_squared() / 12.0
	var center := first_moment / mass
	return {"center": Vector3(center.x, 0, center.y),
		"inertia": inertia_at_origin - mass * center.length_squared()}

static func patrol_nozzles(length: float, beam: float) -> Array[Dictionary]:
	return [
		{"at": Vector3(0, 0.2, length * 0.50), "direction": Vector3.BACK, "radius": 2.4, "plume": 5.5},
		{"at": Vector3(-beam * 0.14, 0.1, -length * 0.49), "direction": Vector3.FORWARD, "radius": 0.85, "plume": 1.9},
		{"at": Vector3(beam * 0.14, 0.1, -length * 0.49), "direction": Vector3.FORWARD, "radius": 0.85, "plume": 1.9},
		{"at": Vector3(-beam * 0.365, 0.05, -length * PATROL_RCS_ARM), "direction": Vector3.LEFT, "radius": 0.62, "plume": 1.55},
		{"at": Vector3(beam * 0.365, 0.05, -length * PATROL_RCS_ARM), "direction": Vector3.RIGHT, "radius": 0.62, "plume": 1.55},
		{"at": Vector3(-beam * 0.475, 0.05, length * PATROL_RCS_ARM), "direction": Vector3.LEFT, "radius": 0.62, "plume": 1.55},
		{"at": Vector3(beam * 0.475, 0.05, length * PATROL_RCS_ARM), "direction": Vector3.RIGHT, "radius": 0.62, "plume": 1.55},
	]

# Same order as the generic nozzles: main drive, retro, port jet, starboard jet.
static func tramp_nozzles(length: float, beam: float) -> Array[Dictionary]:
	return [
		{"at": Vector3(0, 0.6, length * 0.5), "direction": Vector3.BACK, "radius": 2.0, "plume": 4.5},
		{"at": Vector3(0, 0.2, -length * 0.5), "direction": Vector3.FORWARD, "radius": 0.8, "plume": 1.6},
		{"at": Vector3(-beam * 0.5, 0.4, length * 0.05), "direction": Vector3.LEFT, "radius": 0.7, "plume": 1.5},
		{"at": Vector3(beam * 0.5, 0.4, length * 0.05), "direction": Vector3.RIGHT, "radius": 0.7, "plume": 1.5},
	]

static func cargo_size(beam: float, length: float) -> Vector2:
	var pairs := maxi(1, roundi(length / 10.0))
	return Vector2(beam * 0.3, length * 0.55 / pairs)

static func summary(hull: Dictionary) -> String:
	var turn_accel := rad_to_deg(hull.torque / hull.inertia)
	return "%s  ·  %.0f × %.0f m  ·  %s\nSchub %.2f m/s²  ·  Rückwärts %.2f  ·  Seitlich %.2f\nDrehung %.0f°/s² (max %.0f°/s)  ·  Reise %.1f m/s  ·  max %.1f m/s" % [
		hull.name, hull.length, hull.beam, mass_text(hull.mass),
		hull.thrust / hull.mass, hull.reverse / hull.mass, hull.lateral / hull.mass,
		turn_accel, hull.max_turn_deg, hull.cruise, hull.max_speed]

static func mass_text(kg: float) -> String:
	return "%.0f kg" % kg if kg < 10000 else "%.0f t" % (kg / 1000.0)
