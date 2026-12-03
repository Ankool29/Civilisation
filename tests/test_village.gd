extends SceneTree
## Génère le plan du village du Voyageur et l'affiche en texte avec ses habitants.

func _init() -> void:
	var World = load("res://scripts/sim/world.gd")
	var Hist = load("res://scripts/sim/history_gen.gd")
	var V = load("res://scripts/monde/village_carte.gd")
	var w = World.new()
	Hist.generer(w, 42)
	for d in 30:
		w.pas()
	w.minute = 600
	var t0 := Time.get_ticks_msec()
	var v = V.creer(w, w.j_comm)
	v.maj_foyers(w)
	print("Village %s : %d ms, %d maisons, %d habitants, %d champs" % [w.communautes[w.j_comm]["nom"], Time.get_ticks_msec() - t0, v.maisons.size(), w.membres(w.j_comm).size(), v.champs.size()])
	var occ := {}
	for pid in w.membres(w.j_comm):
		occ[v.cible(w, pid)] = pid
	for y in v.H:
		var l := ""
		for x in v.L:
			var p := Vector2i(x, y)
			l += "☺" if occ.has(p) else v.glyphe(p, 1)[0]
		print(l)
	quit()
