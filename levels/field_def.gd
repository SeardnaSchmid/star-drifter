extends Resource
# A scatter of asteroids or debris around a stop (or at an absolute anchor
# position when the anchor id is empty). Offsets and spread are in metres.
#
# The scatter seed of the level's first field seeds the shared scatter stream
# every field and the remaining sandbox dressing draw from, in data order —
# that keeps a handcrafted sector's exact geometry reproducible.

@export var anchor: String = ""
@export var anchor_pos: Vector3 = Vector3.ZERO
# Metres from the anchor to the scatter's centre.
@export var offset: Vector3 = Vector3.ZERO
# "grid": rocks on a rows x columns lattice centred in x, row 0 at the
# offset. More layouts arrive with the procedural generator.
@export var layout: String = "grid"
@export var grid_size: Vector2i = Vector2i.ZERO
# Cell size of a grid layout in metres (x, z).
@export var grid: Vector2 = Vector2.ZERO
# Position of the lattice's cell (0, 0) in metres, relative to the offset.
@export var grid_origin: Vector2 = Vector2.ZERO
# Random jitter added to every rock, +- metres.
@export var jitter: float = 0.0
@export var count: int = 0
@export var radius_min: float = 0.0
@export var radius_max: float = 0.0
@export var spread: float = 0.0
# Fraction of the field's rocks that move, 0..1.
@export var moving_pct: float = 0.0
# Seed of the scatter; the same seed rebuilds the same field.
@export var seed: int = 0