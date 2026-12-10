extends RefCounted
# Asteroid fields from FieldDefs. The scatter stream is shared: the first
# field's seed starts it, every field draws from it in data order, and the
# remaining sandbox dressing continues afterwards — that keeps a handcrafted
# sector's exact rock layout reproducible.

static func scatter_rng(level) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = level.fields[0].seed if not level.fields.is_empty() else 0
	return rng

static func build(flight, def, rng: RandomNumberGenerator) -> void:
	match def.layout:
		"grid":
			build_grid(flight, def, rng)
		_:
			push_warning("field_builder: unknown layout ", def.layout)

static func build_grid(flight, def, rng: RandomNumberGenerator) -> void:
	var base: Vector3 = flight.field_anchor(def) + def.offset
	var columns: int = def.grid_size.x
	var rows: int = def.grid_size.y
	for row in range(rows):
		for column in range(columns):
			var scatter := Vector3(def.grid_origin.x + column * def.grid.x, 0,
				def.grid_origin.y + row * def.grid.y)
			scatter += Vector3(rng.randf_range(-def.jitter, def.jitter), 0,
				rng.randf_range(-def.jitter, def.jitter))
			var moving: bool = float(row * columns + column) / float(def.count) < def.moving_pct
			flight.build_asteroid(base + scatter, rng.randf_range(def.radius_min, def.radius_max),
				moving, rng.randf_range(0, TAU))