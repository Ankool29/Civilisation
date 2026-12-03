extends SceneTree
## Génère la carte du monde et l'affiche en texte (une case sur deux).

func _init() -> void:
	var World = load("res://scripts/sim/world.gd")
	var Hist = load("res://scripts/sim/history_gen.gd")
	var Terrain = load("res://scripts/monde/terrain.gd")
	var w = World.new()
	Hist.generer(w, 42)
	var t0 := Time.get_ticks_msec()
	var t = Terrain.creer(w)
	print("Terrain : %d ms" % (Time.get_ticks_msec() - t0))
	for y in range(0, t.H, 2):
		var l := ""
		for x in range(0, t.L, 2):
			var g: Array = t.glyphe(x, y)
			l += g[0]
		print(l)
	var a: Vector2i = t.comm_case[0]
	var b: Vector2i = t.comm_case[5]
	t0 = Time.get_ticks_msec()
	var p: Array = t.astar.get_id_path(a, b)
	print("Chemin %d cases en %d ms" % [p.size(), Time.get_ticks_msec() - t0])
	quit()
