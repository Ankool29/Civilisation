extends SceneTree
## Vérifie les passages résumé <-> détail : voyage au loin, retour, cohérence des chiffres.

func _init() -> void:
	var World = load("res://scripts/sim/world.gd")
	var Hist = load("res://scripts/sim/history_gen.gd")
	var J = load("res://scripts/sim/joueur.gd")
	var w = World.new()
	Hist.generer(w, 77)
	var depart: int = w.j_comm
	_etat(w, "Départ")
	for d in 120:
		w.pas()
	# Le village le plus lointain
	var loin := depart
	for c in w.communautes:
		if (c["pos"] as Vector2).distance_to(w.communautes[depart]["pos"]) > (w.communautes[loin]["pos"] as Vector2).distance_to(w.communautes[depart]["pos"]):
			loin = c["id"]
	J.voyager(w, loin)
	var t0 := Time.get_ticks_msec()
	while w.j_destination >= 0:
		w.pas()
	print("Voyage de %s à %s : %d ms" % [w.communautes[depart]["nom"], w.communautes[loin]["nom"], Time.get_ticks_msec() - t0])
	_etat(w, "Arrivée au loin")
	for d in 400:
		w.pas()
	J.voyager(w, depart)
	while w.j_destination >= 0:
		w.pas()
	_etat(w, "Retour au départ")
	quit()


func _etat(w, titre: String) -> void:
	var det: Array = []
	var total := 0
	for c in w.communautes:
		total += w.population(c["id"])
		if c["detail"]:
			var rels := 0
			for r in c["religions"]:
				rels += int(c["religions"][r])
			det.append("%s (%d hab., cultes %d, chef %s)" % [c["nom"], w.population(c["id"]), rels, w.nom(c["chef"])])
	var dormeurs := 0
	for pid in w.nb:
		if w.p_vivant[pid] == 1 and not w.communautes[w.p_comm[pid]]["detail"]:
			dormeurs += 1
	print("%s — total %d, simulés %d, endormis %d, tableaux %d" % [titre, total, w.vivants().size(), dormeurs, w.nb])
	for d in det:
		print("   * ", d)
