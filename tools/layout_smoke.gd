extends SceneTree
# Smoke test: exercise the STOPS/legs consumer paths headless.

func _init() -> void:
	var scene = load("res://konvoi.tscn").instantiate()
	scene.ready.connect(func():
		smoke(scene)
		quit())
	root.add_child(scene)

func smoke(f) -> void:
	print("sites: ", f.sector_map_sites().size())
	print("caption0: ", f.ring_caption(0, 0, 3))
	print("caption1: ", f.ring_caption(1, 3, 3))
	f.toggle_overview()
	print("overview on, stops: ", f.STOPS, " legs: ", f.legs.size())
	f.cycle_route()
	f.cycle_route()
	f.update_navigation(0.0)
	f.toggle_overview()
	print("smoke ok")