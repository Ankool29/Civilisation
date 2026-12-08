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
		main._choisir_vitesse(0)
		main.w.minute = 600
		main.vue.avancer_minutes(5)
	if f == 25:
		main.vue.avancer_minutes(240)
	if f == 30:
		_capture("/tmp/cap_village.png")
		var sc: Image = main.vue._scene.duplicate()
		sc.resize(sc.get_width() * 4, sc.get_height() * 4, Image.INTERPOLATE_NEAREST)
		sc.save_png("/tmp/scene.png")

		# Aller parler à un adulte de la place
		for q in main.vue.pnj_pos:
			if main.w.age(q) > 20 and main.vue.pnj_pos[q] in main.vue.vcarte.place:
				pid = q
				break
		main.vue._viser_pnj(pid)
	if f == 32:
		main.vue.decalage = Vector2(-6, 9)
		main.vue.taille = 22
		main.vue.queue_redraw()
	if f == 36:
		_capture("/tmp/cap_maisons.png")
		main.vue.decalage = Vector2.ZERO
		main.vue.taille = 28
	if f == 200:
		if main.onglets.current_tab == 2:
			main._intention(pid, "bavarder")
		_capture("/tmp/cap_parler.png")
		main.w.minute = 1380
		main.vue.avancer_minutes(5)
	if f == 215:
		_capture("/tmp/cap_nuit.png")
		main.w.minute = 700
		var autre: int = (main.w.j_comm + 3) % main.w.communautes.size()
		main.vue.aller_vers_village(autre)
	if f == 300:
		_capture("/tmp/cap_monde.png")
		main.onglets.current_tab = 4
	if f == 315:
		_capture("/tmp/cap_carte.png")
		main.onglets.current_tab = 1
		main.vue.aller_vers_village(main.w.j_comm)
	if f == 330:
		main.vue.taille = 20
		main.vue.queue_redraw()
	if f == 340:
		_capture("/tmp/cap_dezoom.png")
		return true
	return false


func _capture(chemin: String) -> void:
	root.get_texture().get_image().save_png(chemin)
	print("capture ", chemin, " jour ", main.w.jour, " ", main.vue.heure_texte(), " village=", main.vue.au_village)
