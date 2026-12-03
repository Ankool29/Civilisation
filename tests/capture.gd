extends SceneTree
## Captures d'écran de contrôle (nécessite un affichage, ex. xvfb-run).
## godot --path . --resolution 720x1280 -s tests/capture.gd

var main
var f := 0


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main._nouveau_monde(42)
		main._choisir_vitesse(3)
	if f == 240:
		_capture("/tmp/cap_chronique.png")
		main._afficher_comm(1)
		main.onglets.current_tab = 1
	if f == 260:
		_capture("/tmp/cap_communaute.png")
		var m: Array = main.w.membres(1)
		main._afficher_pnj(m[3])
		main.onglets.current_tab = 2
		main._parler()
	if f == 280:
		_capture("/tmp/cap_habitant.png")
		return true
	return false


func _capture(chemin: String) -> void:
	root.get_texture().get_image().save_png(chemin)
	print("capture ", chemin, " jour ", main.w.jour)
