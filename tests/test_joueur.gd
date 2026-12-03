extends SceneTree
## Test sans écran des intentions du Voyageur, du voyage et de la sauvegarde.

func _init() -> void:
	var World = load("res://scripts/sim/world.gd")
	var Hist = load("res://scripts/sim/history_gen.gd")
	var J = load("res://scripts/sim/joueur.gd")
	var S = load("res://scripts/sim/sauvegarde.gd")
	var w = World.new()
	Hist.generer(w, 42)
	for d in 200:
		w.pas()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var m: Array = w.membres(w.j_comm)
	print("Situation : ", J.situation(w), " · bourse ", w.j_bourse)
	for k in 6:
		var pid: int = m[rng.randi() % m.size()]
		if w.age(pid) < 12:
			continue
		print("== ", w.nom(pid), " (avis %d, accueil %d)" % [J.avis(w, pid), J.accueil(w, pid)])
		for it in J.intentions(w, pid):
			var cible: int = m[rng.randi() % m.size()]
			var r: Dictionary = J.agir(w, pid, it["id"], rng, cible, "complot")
			if r["joueur"] != "" or r["effet"] != "":
				print("  [", it["texte"], "] TOI: ", r["joueur"], " | PNJ: ", r["pnj"], " | ", r["effet"])
	var chef: int = w.communautes[w.j_comm]["chef"]
	if w.vivant(chef):
		var r: Dictionary = J.agir(w, chef, "denoncer", rng, m[0], "complot")
		print("Dénonciation au chef : ", r)
	print("--- CARNET ---")
	for n in w.carnet:
		print(w.date_texte(n["jour"]), " ", n["texte"])
	# Voyage
	var dest: int = (w.j_comm + 1) % w.communautes.size()
	if J.situation(w).begins_with("Tu es"):
		J.voyager(w, dest)
	print(J.situation(w))
	for d in 60:
		w.pas()
	print(J.situation(w), " · bourse ", w.j_bourse)
	print(J.travailler(w), J.situation(w), " · bourse ", w.j_bourse)
	# Sauvegarde
	var t0 := Time.get_ticks_msec()
	var ok: bool = S.sauver(w, "user://test.sav")
	var w2 = S.charger("user://test.sav")
	print("Sauvegarde ", ok, " en ", Time.get_ticks_msec() - t0, " ms ; taille ", FileAccess.get_file_as_bytes("user://test.sav").size(), " octets")
	for d in 100:
		w.pas()
		w2.pas()
	print("Identiques après 100 jours : ", w.vivants() == w2.vivants(), " ", w.evenements.size() == w2.evenements.size(), " ", w.p_humeur == w2.p_humeur)
	quit()
