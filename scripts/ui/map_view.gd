extends Control
## Carte schématique : communautés (cercles colorés par cultes),
## liens diplomatiques (rouge = guerre, vert = alliance) et légende.

signal communaute_choisie(id: int)

var w
var selection := -1


func _vers_ecran(p: Vector2) -> Vector2:
	var zone := Rect2(Vector2(60, 50), size - Vector2(120, 140))
	var ech := minf(zone.size.x, zone.size.y) / 1000.0
	var centre := zone.position + zone.size * 0.5
	return centre + (p - Vector2(500, 500)) * ech


func _rayon(c: Dictionary) -> float:
	return 14.0 + sqrt(float(w.membres(c["id"]).size())) * 2.6


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.11, 0.13, 0.12))
	if w == null:
		return
	var police := get_theme_default_font()
	var n: int = w.communautes.size()
	# Liens diplomatiques
	for i in n:
		for j in range(i + 1, n):
			var a: Dictionary = w.communautes[i]
			var b: Dictionary = w.communautes[j]
			var pa := _vers_ecran(a["pos"])
			var pb := _vers_ecran(b["pos"])
			var r: float = w.relation(i, j)
			if a["guerres"].has(j):
				draw_dashed_line(pa, pb, Color(0.95, 0.25, 0.2), 5.0, 14.0)
			elif a["allies"].has(j):
				draw_line(pa, pb, Color(0.35, 0.85, 0.4), 4.0)
			elif r > 25:
				draw_line(pa, pb, Color(0.35, 0.7, 0.4, 0.35), 2.0)
			elif r < -25:
				draw_line(pa, pb, Color(0.85, 0.35, 0.3, 0.35), 2.0)
	# Communautés
	for c in w.communautes:
		var p := _vers_ecran(c["pos"])
		var m: Array = w.membres(c["id"])
		var rad := _rayon(c)
		if m.is_empty():
			draw_circle(p, 10, Color(0.3, 0.3, 0.3))
			draw_string(police, p + Vector2(-100, 30), c["nom"] + " (abandonnée)", HORIZONTAL_ALIGNMENT_CENTER, 200, 18, Color(0.6, 0.6, 0.6))
			continue
		var maj: Dictionary = w.religions[c["religion_maj"]]
		draw_circle(p, rad, (maj["couleur"] as Color).darkened(0.45))
		# Anneau : part de chaque culte
		var depart := -PI / 2
		var religions_c: Dictionary = c["religions"]
		for r in religions_c:
			var part := float(religions_c[r]) / m.size()
			var fin := depart + part * TAU
			draw_arc(p, rad - 4, depart, fin, 24, w.religions[r]["couleur"], 8.0)
			depart = fin
		if c["id"] == selection:
			draw_arc(p, rad + 6, 0, TAU, 48, Color.WHITE, 3.0)
		draw_string(police, p + Vector2(-110, 7), str(m.size()), HORIZONTAL_ALIGNMENT_CENTER, 220, 20, Color.WHITE)
		draw_string(police, p + Vector2(-110, rad + 26), c["nom"], HORIZONTAL_ALIGNMENT_CENTER, 220, 22, Color.WHITE)
		var etat := ""
		if c["en_famine"]:
			etat = "famine"
		elif c["legitimite"] < 0.3:
			etat = "agitation"
		if etat != "":
			draw_string(police, p + Vector2(-110, rad + 48), etat, HORIZONTAL_ALIGNMENT_CENTER, 220, 18, Color(1.0, 0.6, 0.2))
	# Légende des cultes présents
	var presents := {}
	for c in w.communautes:
		for r in c["religions"]:
			presents[r] = true
	var x := 12.0
	var y := size.y - 58.0
	for r in presents:
		var rel: Dictionary = w.religions[r]
		var txt: String = rel["nom"]
		var larg := police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 34
		if x + larg > size.x - 8:
			x = 12.0
			y += 26.0
		draw_rect(Rect2(x, y - 13, 16, 16), rel["couleur"])
		draw_string(police, Vector2(x + 22, y + 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.85, 0.85, 0.85))
		x += larg


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var meilleur := -1
		var bd := 70.0
		for c in w.communautes:
			var d := _vers_ecran(c["pos"]).distance_to(ev.position)
			if d < bd:
				bd = d
				meilleur = c["id"]
		if meilleur >= 0:
			selection = meilleur
			communaute_choisie.emit(meilleur)
			queue_redraw()
