extends SceneTree
## Captures d'écran de contrôle (nécessite un affichage, ex. xvfb-run).
## godot --path . --resolution 720x1280 -s tests/capture.gd

var main
var f := 0
var pid := -1


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main._nouveau_monde(42)
		main._choisir_vitesse(3)
	if f == 200:
		main._choisir_vitesse(0)
		_capture("/tmp/cap_communaute.png")
		var m: Array = main.w.membres(main.w.j_comm)
		for q in m:
			if main.w.age(q) > 25 and main.w.p_croyances[q].size() > 0:
				pid = q
				break
		main._afficher_pnj(pid)
		main.onglets.current_tab = 2
		main._intention(pid, "rumeurs")
		main._intention(pid, "chef")
		main._intention(pid, "cadeau")
	if f == 215:
		_capture("/tmp/cap_habitant.png")
		main._choisir_cible(pid, "rumeur")
	if f == 225:
		_capture("/tmp/cap_choix.png")
		main.choix_fond.visible = false
		main.onglets.current_tab = 3
	if f == 240:
		_capture("/tmp/cap_carnet.png")
		for c in main.w.communautes:
			if not c["detail"]:
				main._afficher_comm(c["id"])
				break
		main.onglets.current_tab = 1
		main.carte.zoom = 1.0
		main.carte.queue_redraw()
	if f == 255:
		_capture("/tmp/cap_lointain.png")
		return true
	return false


func _capture(chemin: String) -> void:
	root.get_texture().get_image().save_png(chemin)
	print("capture ", chemin, " jour ", main.w.jour)
