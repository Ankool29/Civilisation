extends SceneTree
## Test sans écran : génère un monde, simule quelques années et affiche
## la chronique importante, des statistiques et quelques dialogues.
## godot --headless --path . -s tests/run_sim.gd -- [graine] [annees]

func _init() -> void:
	var World = load("res://scripts/sim/world.gd")
	var Hist = load("res://scripts/sim/history_gen.gd")
	var Dlg = load("res://scripts/sim/dialogue.gd")
	var args := OS.get_cmdline_user_args()
	var graine := int(args[0]) if args.size() > 0 else 42
	var annees := int(args[1]) if args.size() > 1 else 5
	var w = World.new()
	var t0 := Time.get_ticks_msec()
	Hist.generer(w, graine)
	print("Génération : %d ms, %d habitants" % [Time.get_ticks_msec() - t0, w.vivants().size()])
	print("--- HISTOIRE ---")
	print("Événements d'histoire : ", w.histoire.size())
	print("--- RELIGIONS ---")
	for r in w.religions:
		print(r["nom"], " : ", w.description_preceptes(r["id"]))
	t0 = Time.get_ticks_msec()
	var pire := 0
	for d in annees * 360:
		var t1 := Time.get_ticks_usec()
		w.pas()
		pire = maxi(pire, Time.get_ticks_usec() - t1)
	var ms := Time.get_ticks_msec() - t0
	print("--- SIMULATION : %d jours en %d ms (%.2f ms/jour, pire %.1f ms) ---" % [annees * 360, ms, float(ms) / (annees * 360), pire / 1000.0])
	var compte := {}
	for ev in w.evenements:
		if ev["imp"] >= 1 or ev["texte"].begins_with("Rixe"):
			print(w.date_texte(ev["jour"]), " | ", ev["texte"])
		compte[ev["imp"]] = int(compte.get(ev["imp"], 0)) + 1
	print("Événements par importance : ", compte)
	for c in w.communautes:
		print("%s%s : %d hab., %s, chef %s, légitimité %.2f, nourriture %.0f, cultes %s" % [
			"* " if c["detail"] else "  ", c["nom"], w.population(c["id"]), w.REGIMES[c["regime"]],
			w.nom(c["chef"]) if c["detail"] else c["chef_nom"], c["legitimite"], c["nourriture"], c["religions"]])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	print("--- DIALOGUES ---")
	var v: Array = w.vivants()
	for k in 8:
		var pid: int = v[rng.randi() % v.size()]
		print(w.nom(pid), " (", w.age(pid), " ans) : ", Dlg.parler(w, pid, rng))
	quit()
