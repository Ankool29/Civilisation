extends Control
## Carte schématique, déplaçable (un doigt) et zoomable (deux doigts, ou boutons + / −).
## Villages : cercles colorés par cultes. Ceux autour de toi, simulés en détail,
## ont un contour clair ; les lointains (résumés) sont plus pâles.
## Liens : rouge pointillé = guerre, vert = alliance.

signal communaute_choisie(id: int)

var w
var selection := -1
var zoom := 1.8
var centre := Vector2(500, 500)   # point du monde au centre de la carte
var _bandeau := ""
var _bandeau_t := 0.0
var _touches := {}                # doigt -> position
var _dist_pince := 0.0
var _glisse := 0.0                # distance parcourue depuis l'appui (pour distinguer tap et glisser)
var _tactile := false


func _ready() -> void:
	clip_contents = true
	_tactile = DisplayServer.is_touchscreen_available()
	var boite := VBoxContainer.new()
	boite.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	boite.offset_left = -64
	boite.offset_top = 8
	boite.offset_right = -8
	add_child(boite)
	for t in [["+", 1.4], ["−", 1.0 / 1.4], ["◎", 0.0]]:
		var b := Button.new()
		b.text = t[0]
		b.custom_minimum_size = Vector2(54, 54)
		var f: float = t[1]
		b.pressed.connect(func():
			if f == 0.0:
				recentrer()
			else:
				zoom = clampf(zoom * f, 0.8, 6.0)
				queue_redraw())
		boite.add_child(b)


func recentrer() -> void:
	if w == null:
		return
	centre = w.communautes[w.j_comm]["pos"]
	queue_redraw()


func bandeau(texte: String) -> void:
	## Affiche un événement majeur en haut de la carte pendant quelques secondes.
	_bandeau = texte
	_bandeau_t = 6.0
	queue_redraw()


func _process(delta: float) -> void:
	if _bandeau_t > 0.0:
		_bandeau_t -= delta
		if _bandeau_t <= 0.0:
			queue_redraw()


func _echelle() -> float:
	return minf(size.x, size.y) / 1000.0 * zoom


func _vers_ecran(p: Vector2) -> Vector2:
	return size * 0.5 + (p - centre) * _echelle()


func _vers_monde(e: Vector2) -> Vector2:
	return centre + (e - size * 0.5) / _echelle()


func position_voyageur() -> Vector2:
	if w.j_destination >= 0:
		var a: Vector2 = w.communautes[w.j_comm]["pos"]
		var b: Vector2 = w.communautes[w.j_destination]["pos"]
		var t := clampf(float(w.jour - w.j_depart) / maxf(1.0, w.j_arrivee - w.j_depart), 0.0, 1.0)
		return _vers_ecran(a.lerp(b, t))
	var c: Dictionary = w.communautes[w.j_comm]
	return _vers_ecran(c["pos"]) + Vector2(_rayon(c) * 0.75, -_rayon(c) * 0.75)


func _rayon(c: Dictionary) -> float:
	return (5.0 + sqrt(float(w.population(c["id"]))) * 1.1) * sqrt(zoom)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.11, 0.13, 0.12))
	if w == null:
		return
	var police := get_theme_default_font()
	var n: int = w.communautes.size()
	var taille_nom := clampi(roundi(13 + zoom * 2.5), 14, 24)
	# Zone simulée en détail autour de toi
	var pj: Vector2 = _vers_ecran(w.communautes[w.j_comm]["pos"])
	draw_circle(pj, 240.0 * _echelle(), Color(1.0, 0.9, 0.4, 0.05))
	# Liens diplomatiques
	for i in n:
		for j in range(i + 1, n):
			var a: Dictionary = w.communautes[i]
			var b: Dictionary = w.communautes[j]
			var pa := _vers_ecran(a["pos"])
			var pb := _vers_ecran(b["pos"])
			if a["guerres"].has(j):
				draw_dashed_line(pa, pb, Color(0.95, 0.25, 0.2), 4.0, 12.0)
			elif a["allies"].has(j):
				draw_line(pa, pb, Color(0.35, 0.85, 0.4), 3.0)
			elif zoom >= 2.0 and pa.distance_to(pb) < size.x * 0.6:
				var r: float = w.relation(i, j)
				if r > 30:
					draw_line(pa, pb, Color(0.35, 0.7, 0.4, 0.25), 1.5)
				elif r < -30:
					draw_line(pa, pb, Color(0.85, 0.35, 0.3, 0.25), 1.5)
	# Villages
	for c in w.communautes:
		var p := _vers_ecran(c["pos"])
		if p.x < -60 or p.y < -60 or p.x > size.x + 60 or p.y > size.y + 60:
			continue
		var pop: int = w.population(c["id"])
		var rad := _rayon(c)
		if pop == 0:
			draw_circle(p, 6, Color(0.3, 0.3, 0.3))
			draw_string(police, p + Vector2(-100, 22), c["nom"] + " (abandonnée)", HORIZONTAL_ALIGNMENT_CENTER, 200, taille_nom - 2, Color(0.5, 0.5, 0.5))
			continue
		var detail: bool = c["detail"]
		var alpha := 1.0 if detail else 0.75
		var maj: Dictionary = w.religions[c["religion_maj"]]
		draw_circle(p, rad, Color((maj["couleur"] as Color).darkened(0.5), alpha))
		var depart := -PI / 2
		var religions_c: Dictionary = c["religions"]
		var total := 0
		for r in religions_c:
			total += int(religions_c[r])
		for r in religions_c:
			var part := float(religions_c[r]) / maxi(1, total)
			var fin := depart + part * TAU
			draw_arc(p, rad - 3, depart, fin, 24, Color(w.religions[r]["couleur"], alpha), 5.0 * sqrt(zoom) * 0.8)
			depart = fin
		if detail:
			draw_arc(p, rad + 3, 0, TAU, 40, Color(1.0, 0.95, 0.7, 0.8), 2.0)
		if c["id"] == selection:
			draw_arc(p, rad + 7, 0, TAU, 48, Color.WHITE, 3.0)
		if zoom >= 1.4:
			draw_string(police, p + Vector2(-60, 6), str(pop), HORIZONTAL_ALIGNMENT_CENTER, 120, taille_nom - 3, Color.WHITE)
		draw_string(police, p + Vector2(-110, rad + taille_nom + 2), c["nom"], HORIZONTAL_ALIGNMENT_CENTER, 220, taille_nom, Color(1, 1, 1, alpha))
		var etat := ""
		if c["en_famine"]:
			etat = "famine"
		elif c["legitimite"] < 0.3:
			etat = "agitation"
		if etat != "" and zoom >= 1.4:
			draw_string(police, p + Vector2(-110, rad + taille_nom * 2 + 2), etat, HORIZONTAL_ALIGNMENT_CENTER, 220, taille_nom - 3, Color(1.0, 0.6, 0.2))
	# Le Voyageur
	if w.j_destination >= 0:
		draw_dashed_line(_vers_ecran(w.communautes[w.j_comm]["pos"]), _vers_ecran(w.communautes[w.j_destination]["pos"]), Color(1, 1, 1, 0.6), 2.0, 8.0)
	var pv := position_voyageur()
	draw_circle(pv, 11, Color(0.1, 0.1, 0.1))
	draw_circle(pv, 8, Color(1.0, 0.9, 0.4))
	draw_string(police, pv + Vector2(-40, -14), "toi", HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Color(1.0, 0.9, 0.4))
	# Légende : les cultes les plus répandus
	var totaux := {}
	for c in w.communautes:
		for r in c["religions"]:
			totaux[r] = int(totaux.get(r, 0)) + int(c["religions"][r])
	var cles: Array = totaux.keys()
	cles.sort_custom(func(a, b): return totaux[a] > totaux[b])
	var lignes := 1
	var x := 12.0
	for r in cles.slice(0, 8):
		var larg := police.get_string_size(w.religions[r]["nom"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 32
		if x + larg > size.x - 8:
			x = 12.0
			lignes += 1
		x += larg
	var y := size.y - 10.0 - (lignes - 1) * 24.0
	draw_rect(Rect2(0, y - 22, size.x, size.y - y + 22), Color(0.05, 0.06, 0.05, 0.75))
	x = 12.0
	for r in cles.slice(0, 8):
		var rel: Dictionary = w.religions[r]
		var txt: String = rel["nom"]
		var larg := police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 32
		if x + larg > size.x - 8:
			x = 12.0
			y += 24.0
		draw_rect(Rect2(x, y - 12, 14, 14), rel["couleur"])
		draw_string(police, Vector2(x + 20, y + 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.85, 0.85))
		x += larg
	# Bandeau d'événement majeur
	if _bandeau_t > 0.0:
		var h := police.get_multiline_string_size(_bandeau, HORIZONTAL_ALIGNMENT_LEFT, size.x - 90, 19).y + 16
		draw_rect(Rect2(0, 0, size.x, h), Color(0.05, 0.05, 0.05, 0.85))
		draw_multiline_string(police, Vector2(12, 24), _bandeau, HORIZONTAL_ALIGNMENT_LEFT, size.x - 90, 19, -1, Color(1.0, 0.85, 0.5))


# ======================================================================
# Gestes : glisser pour déplacer, pincer pour zoomer, toucher pour choisir
# ======================================================================

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touches[ev.index] = ev.position
			if _touches.size() == 1:
				_glisse = 0.0
			elif _touches.size() == 2:
				_dist_pince = _ecart()
				_glisse = 999.0  # un pincement n'est jamais un tap
		else:
			_touches.erase(ev.index)
			if _touches.is_empty() and _glisse < 14.0:
				_toucher(ev.position)
		accept_event()
	elif ev is InputEventScreenDrag:
		_touches[ev.index] = ev.position
		if _touches.size() >= 2:
			var d := _ecart()
			if _dist_pince > 0.0:
				zoom = clampf(zoom * d / _dist_pince, 0.8, 6.0)
			_dist_pince = d
		else:
			centre -= ev.relative / _echelle()
			_glisse += ev.relative.length()
		queue_redraw()
		accept_event()
	elif not _tactile:
		# Souris (test sur ordinateur)
		if ev is InputEventMouseButton:
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
				zoom = clampf(zoom * 1.15, 0.8, 6.0)
				queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
				zoom = clampf(zoom / 1.15, 0.8, 6.0)
				queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_LEFT:
				if ev.pressed:
					_glisse = 0.0
				elif _glisse < 14.0:
					_toucher(ev.position)
		elif ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			centre -= ev.relative / _echelle()
			_glisse += ev.relative.length()
			queue_redraw()


func _ecart() -> float:
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1])


func _toucher(pos: Vector2) -> void:
	var meilleur := -1
	var bd := 48.0
	for c in w.communautes:
		var d := _vers_ecran(c["pos"]).distance_to(pos)
		if d < bd:
			bd = d
			meilleur = c["id"]
	if meilleur >= 0:
		selection = meilleur
		communaute_choisie.emit(meilleur)
		queue_redraw()
