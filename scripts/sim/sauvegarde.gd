extends RefCounted
## Sauvegarde du monde dans un fichier binaire compressé (user://monde.sav).
## On enregistre toutes les variables du monde, sauf celles qui se recalculent.

const W := preload("res://scripts/sim/world.gd")
const CHEMIN := "user://monde.sav"
const VERSION := 2


static func _proprietes(w) -> Array:
	var l: Array = []
	for p in w.get_property_list():
		var n: String = p["name"]
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not n.begins_with("_") and n != "rng":
			l.append(n)
	return l


static func sauver(w, chemin := CHEMIN) -> bool:
	var data := {"version": VERSION, "rng_seed": w.rng.seed, "rng_state": w.rng.state}
	for n in _proprietes(w):
		data[n] = w.get(n)
	var f := FileAccess.open_compressed(chemin, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	f.store_var(data)
	f.close()
	return true


static func existe(chemin := CHEMIN) -> bool:
	return FileAccess.file_exists(chemin)


static func charger(chemin := CHEMIN):
	## Retourne un monde, ou null si le fichier est absent ou incompatible.
	if not FileAccess.file_exists(chemin):
		return null
	var f := FileAccess.open_compressed(chemin, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return null
	var data = f.get_var()
	f.close()
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", 0)) != VERSION:
		return null
	var w = W.new()
	for n in _proprietes(w):
		if data.has(n):
			w.set(n, data[n])
	w.rng.seed = data["rng_seed"]
	w.rng.state = data["rng_state"]
	w._sale = true
	w.migrer()
	return w
