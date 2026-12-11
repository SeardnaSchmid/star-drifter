extends Control
# Sector survey: the sector map keeps what the ship has scanned. Flying
# uncovers everything within SENSOR_RANGE; uncovered ground stays open on the
# map after the pass (rock fields, stations). Unscanned ground lies under a
# dark veil, so the map shows where the pilot has been.
#
# The survey is a coarse grid (CELL metres) kept in an image; the map draws it
# stretched over the sector with soft edges. Live contacts (ships) are not
# stored here – the 3D scene only shows them where they actually are.

const CELL := 200.0
const SENSOR_RANGE := 1500.0  # same reach as the near radar
const MARGIN := 4000.0
const VEIL := Color(0.015, 0.025, 0.05, 0.86)

var flight: Node
var origin := Vector2.ZERO  # world x/z of the grid's first cell corner
var cells := Vector2i.ZERO
var survey: Image
var texture: ImageTexture
var dirty := false

func setup(owner_flight: Node) -> void:
	flight = owner_flight
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var low := Vector2(INF, INF)
	var high := -low
	for stop in range(flight.STOPS.size()):
		var at: Vector3 = flight.stop_position(stop)
		low = low.min(Vector2(at.x, at.z))
		high = high.max(Vector2(at.x, at.z))
	for at: Vector3 in flight.hidden_sites.values():
		low = low.min(Vector2(at.x, at.z))
		high = high.max(Vector2(at.x, at.z))
	origin = low - Vector2.ONE * MARGIN
	cells = Vector2i(((high - low + Vector2.ONE * MARGIN * 2.0) / CELL).ceil())
	# White veil, opaque where unscanned; scanning clears the alpha.
	survey = Image.create(cells.x, cells.y, false, Image.FORMAT_LA8)
	survey.fill(Color.WHITE)
	texture = ImageTexture.create_from_image(survey)

func _process(_dt: float) -> void:
	if flight == null or flight.ship == null or survey == null:
		return
	reveal(flight.ship.position)
	visible = flight.overview_selected
	if visible:
		if dirty:
			texture.update(survey)
			dirty = false
		queue_redraw()

# Marks every cell whose centre lies within SENSOR_RANGE of `at`.
func reveal(at: Vector3) -> void:
	var here := (Vector2(at.x, at.z) - origin) / CELL
	var reach := int(ceil(SENSOR_RANGE / CELL))
	var limit := (SENSOR_RANGE / CELL) ** 2
	var middle := Vector2i(here.floor())
	for y in range(middle.y - reach, middle.y + reach + 1):
		if y < 0 or y >= cells.y:
			continue
		for x in range(middle.x - reach, middle.x + reach + 1):
			if x < 0 or x >= cells.x:
				continue
			if (Vector2(x + 0.5, y + 0.5) - here).length_squared() > limit:
				continue
			if survey.get_pixel(x, y).a > 0.5:
				survey.set_pixel(x, y, Color(1, 1, 1, 0))
				dirty = true

func explored(at: Vector3) -> bool:
	var cell := Vector2i(((Vector2(at.x, at.z) - origin) / CELL).floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= cells.x or cell.y >= cells.y:
		return false
	return survey.get_pixel(cell.x, cell.y).a < 0.5

func _draw() -> void:
	# Top-down orthographic map: world x maps to screen x, world z to screen y.
	var camera: Camera3D = flight.camera
	var y: float = flight.ship.position.y
	var top_left := camera.unproject_position(Vector3(origin.x, y, origin.y))
	var bottom_right := camera.unproject_position(Vector3(origin.x + cells.x * CELL, y, origin.y + cells.y * CELL))
	var scale_x := get_global_transform_with_canvas().get_scale().x
	var area := Rect2(top_left / scale_x, (bottom_right - top_left) / scale_x)
	area = area.abs()
	draw_texture_rect(texture, area, false, VEIL)
	# Everything beyond the grid is unscanned too.
	var screen := Rect2(Vector2.ZERO, size)
	draw_rect(Rect2(screen.position, Vector2(screen.size.x, area.position.y)), VEIL)
	draw_rect(Rect2(Vector2(0, area.end.y), Vector2(screen.size.x, screen.size.y - area.end.y)), VEIL)
	draw_rect(Rect2(Vector2(0, area.position.y), Vector2(area.position.x, area.size.y)), VEIL)
	draw_rect(Rect2(Vector2(area.end.x, area.position.y), Vector2(screen.size.x - area.end.x, area.size.y)), VEIL)
