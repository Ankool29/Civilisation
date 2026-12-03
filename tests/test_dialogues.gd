extends SceneTree
## Affiche une série de répliques pour juger de la variété des dialogues.
## godot --headless --path . -s tests/test_dialogues.gd -- [graine] [jours] [nombre]

func _init() -> void:
	var World = load("res://scripts/sim/world.gd")
	var Hist = load("res://scripts/sim/history_gen.gd")
	var Dlg = load("res://scripts/sim/dialogue.gd")
	var args := OS.get_cmdline_user_args()
	var graine := int(args[0]) if args.size() > 0 else 42
	var jours := int(args[1]) if args.size() > 1 else 400
	var nombre := int(args[2]) if args.size() > 2 else 25
	var w = World.new()
	Hist.generer(w, graine)
	for d in jours:
		w.pas()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var v: Array = w.vivants()
	var vues := {}
	for k in nombre:
		var pid: int = v[rng.randi() % v.size()]
		var t: String = Dlg.parler(w, pid, rng)
		print("%s (%d ans, %s) : %s" % [w.nom(pid), w.age(pid), Dlg.voix(w, pid), t])
	quit()
