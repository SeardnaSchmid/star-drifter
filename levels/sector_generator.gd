extends RefCounted
# Template coordinates are node centres in kilometres. One seeded transform
# applies to highways and off-lane sites together, preserving their geometry.
const LevelData := preload("res://levels/level_data.gd")
const StopDef := preload("res://levels/stop_def.gd")
const LinkDef := preload("res://levels/link_def.gd")
const FieldDef := preload("res://levels/field_def.gd")
const LandmarkDef := preload("res://levels/landmark_def.gd")
const K := StopDef.Kind

# Start at the arrival port. The first highway always leads out of its dock.
# Separate the service bay and its local buoys from the through routes.
const BLUEPRINTS := [
	{"name": "Hafenring", "stops": [
		["Torhafen", K.PORT, 0, 0], ["Heimathafen", K.RELAY, 0, -12],
		["Werft", K.ASTEROID_STATION, -4, -15], ["Fernrelais", K.RELAY, 2.64575, -15],
		["Außentor", K.GATE, 0, -18]],
	 "links": [[0,1],[1,2],[1,3],[2,4],[3,4]], "survey_start": "Werft", "wreck": [-6.5,-15]},
	{"name": "Bergbaustich", "stops": [
		["Westtor-Hafen", K.PORT, 0, 0], ["Umschlagstation", K.RELAY, 0, -12],
		["Osttor", K.GATE, 5, -12], ["Erzmine", K.ASTEROID_STATION, -4, -12]],
	 "links": [[0,1],[1,2],[1,3]], "survey_start": "Erzmine", "depot": [-7,-12], "hole": [-9,-12]},
	{"name": "Versorgungskorridor", "stops": [
		["Einreisehafen", K.PORT, 0, 0], ["Planetenhafen", K.RELAY, 0, -4],
		["Grenztor", K.GATE, 5, -4], ["Forschungsstation", K.RELAY, -12, -4],
		["Versorgungskai", K.ASTEROID_STATION, -15, -4]],
	 "links": [[0,1],[1,2],[1,3],[3,4]], "survey_start": "Forschungsstation", "wreck": [-12,-6.5]},
	{"name": "Nebeltransit", "stops": [
		["Westtor-Hafen", K.PORT, 0, 0], ["Freihafen", K.RELAY, 0, -12],
		["Osttor", K.GATE, 4, -9]],
	 "links": [[0,1],[1,2]], "survey_start": "Westtor-Hafen", "depot": [5.58890,-2.18271], "hole": [8.58890,-2.18271]},
	{"name": "Industrieknoten", "stops": [
		["Einreisehafen", K.PORT, 0, 0], ["Industriehafen", K.RELAY, 0, -5],
		["Handelstor", K.GATE, 4, -5], ["Raffinerie", K.RELAY, -12, -5],
		["Erzterminal", K.ASTEROID_STATION, -16, -5]],
	 "links": [[0,1],[1,2],[1,3],[3,4]], "survey_start": "Raffinerie", "depot": [-12,-8], "hole": [-12,-10]},
]

static func generate(seed_value: int) -> LevelData:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var plan: Dictionary = BLUEPRINTS[rng.randi_range(0, BLUEPRINTS.size() - 1)]
	var level := LevelData.new()
	level.display_name = "%s · Seed %d" % [plan.name, seed_value]
	var orientation := Basis(Vector3.UP, rng.randf_range(-0.25, 0.25))
	var depth_scale := rng.randf_range(0.94, 1.06)
	var width_scale := rng.randf_range(0.94, 1.06)
	var mirror := -1.0 if rng.randi_range(0, 1) == 0 else 1.0
	var frame := orientation * Basis.from_scale(Vector3(mirror * width_scale, 1, depth_scale))
	# Swing the production branch around its junction before placing its
	# landmarks. Attached segments keep their lengths and rotate together.
	var branch_frame := Transform3D.IDENTITY
	if plan.name in ["Bergbaustich", "Versorgungskorridor", "Industrieknoten"]:
		var joint := Vector3(0, 0, plan.stops[1][3])
		var bend := Basis(Vector3.UP, rng.randf_range(-0.4, 0.4))
		branch_frame = Transform3D(bend, joint - bend * joint)
	for spec in plan.stops:
		var pos := point_in_frame([spec[2], spec[3]], frame, branch_frame)
		var offset := 192.0 if spec[1] == K.PORT else 0.0
		level.stops.append(make_stop(spec[0], pos, spec[1], offset))
	for pair in plan.links:
		level.links.append(make_link(level.stops[pair[0]].id, level.stops[pair[1]].id))
	if plan.has("hole"):
		var hole := make_stop("Verborgenes Sprungloch", point_in_frame(plan.hole, frame, branch_frame), K.JUMP_HOLE)
		level.stops.append(hole)
	level.stops.append(make_stop("Testbucht", frame * Vector3(-3, 0, 1), K.TEST_HUB, 670))
	var mine: StopDef
	for station in level.stops:
		if station.kind == K.ASTEROID_STATION:
			mine = station
	if mine == null:
		mine = make_stop("Prospektorenlager", frame * Vector3(-3, 0, -10), K.ASTEROID_STATION)
		level.stops.append(mine)

	var traffic := LevelData.TrafficDef.new()
	traffic.anchor = level.stops[0].id
	traffic.hull = "medium_freighter"
	traffic.from_pos = Vector3(500, 0, -440)
	traffic.crossing = Vector3(-30, 0, -110)
	traffic.end_x = -760
	traffic.speed = 25
	traffic.lead_seconds = 13
	level.traffic.append(traffic)

	var field := FieldDef.new()
	field.anchor = mine.id
	field.offset = frame * Vector3(450, 0, 700)
	field.grid_size = Vector2i(6, 4)
	field.grid = Vector2(53, 55)
	field.grid_origin = Vector2(-132.5, 160)
	field.jitter = 4.0
	field.count = rng.randi_range(18, 30)
	field.radius_min = 3.0
	field.radius_max = 8.0
	field.moving_pct = 1.0
	field.seed = rng.randi()
	level.fields.append(field)

	var wreck := LandmarkDef.new()
	wreck.id = "Kreuzerwrack"
	wreck.anchor_pos = point_in_frame(plan.get("wreck", [-2,-2]), frame, branch_frame) * level.metres_per_map_unit
	wreck.sensor_range = 1500
	wreck.visit_range = 220
	wreck.rot = rng.randf_range(0, TAU)
	wreck.seed = rng.randi()
	wreck.hidden = plan.has("wreck")
	level.landmarks.append(wreck)

	var station := LandmarkDef.new()
	station.kind = LandmarkDef.Kind.WAYSTATION
	station.id = "Wegstation"
	station.sensor_range = 3500
	station.visit_range = 350
	if plan.has("depot"):
		station.id = "Verdeckter Ankerplatz" if plan.name == "Nebeltransit" else "Verborgenes Depot"
		station.anchor_pos = point_in_frame(plan.depot, frame, branch_frame) * level.metres_per_map_unit
		station.hidden = true
	else:
		var first := level.links[0]
		station.anchor_link = "%s>%s" % [first.a, first.b]
		station.along = level.stops[0].pos.distance_to(level.stops[1].pos) * level.metres_per_map_unit * 0.5
		station.side = 850
	level.landmarks.append(station)
	var discovery := station if station.hidden else wreck
	level.survey_routes.append(PackedStringArray([plan.survey_start, discovery.id]))
	if plan.has("hole"):
		level.survey_routes.append(PackedStringArray([station.id, "Verborgenes Sprungloch"]))
	if plan.name == "Nebeltransit":
		level.survey_routes.append(PackedStringArray([station.id, "Osttor"]))

	# A broken scatter trail leads away from the public stop towards the
	# discovery. The contact itself stays outside the mapped highway corridor.
	var start := level.stops[level.stop_index(plan.survey_start)].pos * level.metres_per_map_unit
	for fraction in [0.32, 0.65]:
		var trail := FieldDef.new()
		trail.anchor_pos = start.lerp(discovery.anchor_pos, fraction)
		trail.grid_size = Vector2i(3, 2)
		trail.grid = Vector2(70, 50)
		trail.jitter = 24
		trail.count = 6
		trail.radius_min = 4
		trail.radius_max = 12
		level.fields.append(trail)

	var beacon := LandmarkDef.new()
	beacon.kind = LandmarkDef.Kind.BEACON
	beacon.anchor = level.stops[1].id
	beacon.offset = (level.stops[0].pos - level.stops[1].pos).normalized() * 150
	level.landmarks.append(beacon)
	return level

static func point_in_frame(pair: Array, frame: Basis, branch_frame: Transform3D) -> Vector3:
	var point := Vector3(pair[0], 0, pair[1])
	if point.x < 0:
		point = branch_frame * point
	return frame * point

static func make_stop(id: String, pos: Vector3, kind: int, gate_offset := 0.0) -> StopDef:
	var stop := StopDef.new()
	stop.id = id
	stop.pos = pos
	stop.kind = kind
	stop.gate_offset = gate_offset
	stop.sensor_range = 1000.0
	return stop

static func make_link(a: String, b: String, closed := false) -> LinkDef:
	var link := LinkDef.new()
	link.a = a
	link.b = b
	link.closed = closed
	return link
