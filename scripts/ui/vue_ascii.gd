extends Control
## Vue roguelike en ASCII : la carte du monde (routes, forêts, villages)
## et la carte du village où l'on se trouve, avec ses habitants en mouvement.
##
## Toucher une case : le Voyageur (@) y va. Toucher un habitant : il va le voir
## et la conversation s'ouvre. Marcher fait passer le temps (5 min par pas au village,
## plusieurs heures par case sur la carte du monde).

signal parler(pid: int)
signal entree_village(comm: int)
signal sortie_village(comm: int)

const Terrain := preload("res://scripts/monde/terrain.gd")
const VillageCarte := preload("res://scripts/monde/village_carte.gd")
const Agregat := preload("res://scripts/sim/agregat.gd")
const POLICE := preload("res://polices/DejaVuSansMono.ttf")

const MIN_PAS_VILLAGE := 5

var w
var terrain
var vcarte
var au_village := true
var joueur := Vector2i.ZERO
var chemin: Array = []
var but_pnj := -1              # habitant à rejoindre pour lui parler
var but_village := -1          # village à rejoindre sur la carte du monde
var selection := -1
var taille := 22
var decalage := Vector2.ZERO   # déplacement de la caméra (glisser)
var actif := true              # faux quand une fenêtre recouvre la vue

var pnj_pos := {}
var pnj_chemin := {}
var pnj_cible := {}
var _reste_pas := 0.0
var _anim := 0.0
var _messages: Array = []      # [texte, temps restant]
var _touches := {}
var _glisse := 0.0
var _dist_pince := 0.0
var _tactile := false
var _dernier_jour := -1


func _ready() -> void:
	clip_contents = true
	_tactile = DisplayServer.is_touchscreen_available()
	var boite := VBoxContainer.new()
	boite.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	boite.offset_left = -62
	boite.offset_top = 40
	boite.offset_right = -6
	add_child(boite)
	for t in [["+", 3], ["−", -3], ["◎", 0], ["⏳", 99]]:
		var b := Button.new()
		b.text = t[0]
		b.custom_minimum_size = Vector2(52, 52)
		var v: int = t[1]
		b.pressed.connect(func():
			match v:
				0:
					decalage = Vector2.ZERO
				99:
					avancer_minutes(60)
					message("Tu patientes une heure.")
				_:
					taille = clampi(taille + v, 12, 40)
			queue_redraw())
		boite.add_child(b)


# ======================================================================
# Installation et changements de lieu
# ======================================================================

func installer(monde) -> void:
	w = monde
	terrain = Terrain.creer(w)
	pnj_pos.clear()
	pnj_chemin.clear()
	pnj_cible.clear()
	chemin = []
	_messages.clear()
	if w.j_destination >= 0:  # ancien voyage rapide en cours : on l'achève
		w.j_comm = w.j_destination
		w.j_destination = -1
	_dernier_jour = w.jour
	if w.j_dehors and w.j_pos.x >= 0:
		au_village = false
		joueur = terrain.vers_case(w.j_pos)
		vcarte = null
	else:
		_entrer(w.j_comm, Vector2i.ZERO)
	queue_redraw()


func _entrer(comm: int, direction: Vector2i) -> void:
	w.j_dehors = false
	w.j_comm = comm
	Agregat.maj_niveaux(w)
	vcarte = VillageCarte.creer(w, comm)
	vcarte.maj_foyers(w)
	au_village = true
	chemin = []
	decalage = Vector2.ZERO
	if direction == Vector2i.ZERO:
		joueur = vcarte.place[vcarte.place.size() / 2]
	else:
		var s: Vector2i = vcarte.sorties.get(-direction, vcarte.sorties.values()[0])
		joueur = s - (-direction)  # une case à l'intérieur
		if not vcarte.praticable(joueur):
			joueur = s
	pnj_pos.clear()
	pnj_chemin.clear()
	_placer_pnj(true)
	entree_village.emit(comm)
	message("Tu entres à %s." % w.communautes[comm]["nom"])


func _sortir(direction: Vector2i) -> void:
	var comm: int = vcarte.cid
	au_village = false
	vcarte = null
	pnj_pos.clear()
	pnj_chemin.clear()
	var centre: Vector2i = terrain.comm_case[comm]
	joueur = centre + direction * 2
	if terrain.astar.is_point_solid(joueur):
		joueur = centre + Vector2i(0, 2)
	w.j_dehors = true
	w.j_pos = terrain.vers_monde(joueur)
	chemin = []
	decalage = Vector2.ZERO
	sortie_village.emit(comm)
	message("Tu quittes %s." % w.communautes[comm]["nom"])
	queue_redraw()


func aller_vers_village(comm: int) -> void:
	## Depuis n'importe où : sortir (si besoin) et marcher jusqu'à ce village.
	if au_village and vcarte.cid == comm:
		return
	if au_village:
		var vers: Vector2 = Vector2(terrain.comm_case[comm] - terrain.comm_case[vcarte.cid])
		var dir := Vector2i(signi(roundi(vers.x)), 0) if absf(vers.x) > absf(vers.y) else Vector2i(0, signi(roundi(vers.y)))
		_sortir(dir)
	but_village = comm
	but_pnj = -1
	chemin = terrain.astar.get_id_path(joueur, terrain.comm_case[comm])
	if not chemin.is_empty():
		chemin.remove_at(0)
	message("En route vers %s." % w.communautes[comm]["nom"])


# ======================================================================
# Le temps
# ======================================================================

func avancer_minutes(m: float) -> void:
	## Fait passer le temps : la simulation avance d'un jour toutes les 1440 minutes.
	var avant: int = w.minute
	var total: float = w.minute + m
	while total >= 1440.0:
		total -= 1440.0
		w.pas()
		if w.j_dehors and w.jour % 2 == 0:
			Agregat.maj_niveaux(w)
	w.minute = int(total)
	if au_village:
		if w.jour != _dernier_jour:
			_dernier_jour = w.jour
			vcarte.maj_foyers(w)
			if not w.communautes[vcarte.cid]["detail"]:
				Agregat.maj_niveaux(w)
		var pas := m / MIN_PAS_VILLAGE + _reste_pas
		_reste_pas = fmod(pas, 1.0)
		_bouger_pnj(int(pas))
	_dernier_jour = w.jour
	queue_redraw()


func lumiere() -> float:
	var mn: int = w.minute
	if mn >= 420 and mn < 1140:
		return 1.0
	if mn >= 1260 or mn < 300:
		return 0.38
	if mn < 420:
		return lerpf(0.38, 1.0, (mn - 300) / 120.0)
	return lerpf(1.0, 0.38, (mn - 1140) / 120.0)


func heure_texte() -> String:
	return "%02dh%02d" % [w.minute / 60, w.minute % 60]


# ======================================================================
# Les habitants
# ======================================================================

func _placer_pnj(tous: bool) -> void:
	var m: Array = w.membres(vcarte.cid)
	var presents := {}
	for pid in m:
		presents[pid] = true
		if tous or not pnj_pos.has(pid):
			var c: Vector2i = vcarte.cible(w, pid)
			pnj_pos[pid] = c
			pnj_cible[pid] = c
			pnj_chemin[pid] = []
	for pid in pnj_pos.keys():
		if not presents.has(pid):
			pnj_pos.erase(pid)
			pnj_chemin.erase(pid)
			pnj_cible.erase(pid)


func _bouger_pnj(n: int) -> void:
	if n <= 0:
		return
	_placer_pnj(false)
	if n > 40:
		_placer_pnj(true)
		return
	for pid in pnj_pos.keys():
		var cible: Vector2i = vcarte.cible(w, pid)
		if cible != pnj_cible.get(pid, Vector2i(-1, -1)):
			pnj_cible[pid] = cible
			var ch: Array = vcarte.astar.get_id_path(pnj_pos[pid], cible, true)
			if not ch.is_empty():
				ch.remove_at(0)
			pnj_chemin[pid] = ch
		var ch: Array = pnj_chemin[pid]
		for k in mini(n, ch.size()):
			var q: Vector2i = ch[0]
			if q == joueur:
				break
			pnj_pos[pid] = q
			ch.remove_at(0)


func pnj_en(p: Vector2i) -> int:
	for pid in pnj_pos:
		if pnj_pos[pid] == p:
			return pid
	return -1


# ======================================================================
# Marche du Voyageur
# ======================================================================

func _process(delta: float) -> void:
	for msg in _messages:
		msg[1] -= delta
	if not _messages.is_empty() and _messages[0][1] <= 0.0:
		_messages.pop_front()
		queue_redraw()
	if w == null or not actif or chemin.is_empty():
		return
	_anim += delta * (9.0 if au_village else 14.0)
	while _anim >= 1.0 and not chemin.is_empty():
		_anim -= 1.0
		_un_pas()
	queue_redraw()


func _un_pas() -> void:
	var q: Vector2i = chemin[0]
	if au_village:
		var occ := pnj_en(q)
		if occ >= 0 and occ != but_pnj:
			# Quelqu'un bloque : on recalcule en le contournant
			chemin = _chemin_village(chemin[chemin.size() - 1])
			if chemin.is_empty() or chemin[0] == q:
				chemin = []
				return
			q = chemin[0]
		chemin.remove_at(0)
		if but_pnj >= 0 and pnj_pos.get(but_pnj, Vector2i(-99, -99)).distance_to(joueur) <= 1.5:
			chemin = []
			_arrive_pnj()
			return
		joueur = q
		avancer_minutes(MIN_PAS_VILLAGE)
		if but_pnj >= 0 and pnj_pos.get(but_pnj, Vector2i(-99, -99)).distance_to(joueur) <= 1.5:
			chemin = []
			_arrive_pnj()
			return
		if joueur.x <= 0 or joueur.y <= 0 or joueur.x >= vcarte.L - 1 or joueur.y >= vcarte.H - 1:
			var dir := Vector2i(-1 if joueur.x <= 0 else (1 if joueur.x >= vcarte.L - 1 else 0),
				-1 if joueur.y <= 0 else (1 if joueur.y >= vcarte.H - 1 else 0))
			chemin = []
			_sortir(dir)
		elif but_pnj >= 0 and chemin.is_empty():
			_viser_pnj(but_pnj)  # il a bougé : on le suit
	else:
		chemin.remove_at(0)
		var dir := q - joueur
		joueur = q
		w.j_pos = terrain.vers_monde(joueur)
		avancer_minutes(terrain.MINUTES[terrain.type_en(joueur)])
		var v: int = terrain.village[terrain.i(joueur.x, joueur.y)]
		if v >= 0 and w.population(v) > 0:
			chemin = []
			but_village = -1
			_entrer(v, dir)


func _arrive_pnj() -> void:
	var pid := but_pnj
	but_pnj = -1
	selection = pid
	parler.emit(pid)


func _chemin_village(cible: Vector2i) -> Array:
	var ch: Array = vcarte.astar.get_id_path(joueur, cible, true)
	if not ch.is_empty():
		ch.remove_at(0)
	return ch


func _viser_pnj(pid: int) -> void:
	but_pnj = pid
	selection = pid
	var p: Vector2i = pnj_pos[pid]
	if p.distance_to(joueur) <= 1.5:
		chemin = []
		_arrive_pnj()
		return
	chemin = _chemin_village(p)
	if not chemin.is_empty() and chemin[chemin.size() - 1] == p:
		chemin.remove_at(chemin.size() - 1)  # on s'arrête à côté
	if chemin.is_empty():
		message("Tu ne peux pas rejoindre %s." % w.nom(pid))
		but_pnj = -1


func toucher_case(c: Vector2i) -> void:
	if au_village:
		for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var pid := pnj_en(c + d)
			if pid >= 0:
				_viser_pnj(pid)
				return
		but_pnj = -1
		if vcarte.dans(c):
			chemin = _chemin_village(c)
	else:
		but_pnj = -1
		if terrain.dans(c.x, c.y):
			var v: int = terrain.village[terrain.i(c.x, c.y)]
			if v >= 0:
				c = terrain.comm_case[v]
			chemin = terrain.astar.get_id_path(joueur, c, true)
			if not chemin.is_empty():
				chemin.remove_at(0)
	decalage = Vector2.ZERO


func message(t: String) -> void:
	_messages.append([t, 5.0])
	if _messages.size() > 3:
		_messages.pop_front()
	queue_redraw()


# ======================================================================
# Dessin
# ======================================================================

func _cellule() -> Vector2:
	return Vector2(POLICE.get_char_size(ord("M"), taille).x, roundf(taille * 1.12))


func _origine() -> Vector2:
	## Case (fractionnaire) affichée en haut à gauche.
	var cel := _cellule()
	return Vector2(joueur) + decalage - Vector2(size.x / cel.x, size.y / cel.y) * 0.5


func ecran_vers_case(pos: Vector2) -> Vector2i:
	var cel := _cellule()
	var o := _origine()
	return Vector2i(floori(o.x + pos.x / cel.x), floori(o.y + pos.y / cel.y))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.045, 0.05))
	if w == null:
		return
	var cel := _cellule()
	var o := _origine()
	var x0 := floori(o.x)
	var y0 := floori(o.y)
	var dx := (o.x - x0) * cel.x
	var dy := (o.y - y0) * cel.y
	var nx := ceili(size.x / cel.x) + 2
	var ny := ceili(size.y / cel.y) + 2
	var asc := POLICE.get_ascent(taille)
	var lum := lumiere()
	var saison: int = mini(3, posmod(w.jour, 360) / 90)
	var occupes := {}
	if au_village:
		for pid in pnj_pos:
			occupes[pnj_pos[pid]] = pid
	for j in ny:
		for k in nx:
			var c := Vector2i(x0 + k, y0 + j)
			var pos := Vector2(k * cel.x - dx, j * cel.y - dy)
			var g: Array
			if au_village:
				if not vcarte.dans(c):
					continue
				g = vcarte.glyphe(c, saison)
			else:
				if not terrain.dans(c.x, c.y):
					continue
				g = terrain.glyphe(c.x, c.y)
				var v: int = terrain.village[terrain.i(c.x, c.y)]
				if v >= 0:
					g = ["⌂", w.religions[w.communautes[v]["religion_maj"]]["couleur"] if w.population(v) > 0 else Color(0.4, 0.4, 0.4)]
			var col: Color = g[1]
			var l := lum
			if lum < 1.0:
				var dist := Vector2(c).distance_to(Vector2(joueur))
				l = maxf(lum, clampf(1.2 - dist / 7.0, lum, 1.0))  # la lanterne du Voyageur
			if occupes.has(c):
				var pid: int = occupes[c]
				var gp := _glyphe_pnj(pid)
				if pid == selection:
					draw_rect(Rect2(pos, cel), Color(1, 1, 1, 0.25))
				draw_string(POLICE, pos + Vector2(0, asc), gp[0], HORIZONTAL_ALIGNMENT_LEFT, -1, taille, (gp[1] as Color) * Color(l, l, l))
				continue
			if c == joueur:
				continue
			draw_string(POLICE, pos + Vector2(0, asc), g[0], HORIZONTAL_ALIGNMENT_LEFT, -1, taille, col * Color(l, l, l))
	# Le Voyageur
	var pj := Vector2((joueur.x - o.x) * cel.x, (joueur.y - o.y) * cel.y)
	draw_rect(Rect2(pj, cel), Color(0.15, 0.12, 0.0))
	draw_string(POLICE, pj + Vector2(0, asc), "@", HORIZONTAL_ALIGNMENT_LEFT, -1, taille, Color(1.0, 0.9, 0.3))
	# Chemin prévu
	for k in mini(chemin.size(), 60):
		var q: Vector2i = chemin[k]
		var pq := Vector2((q.x - o.x + 0.5) * cel.x, (q.y - o.y + 0.5) * cel.y)
		draw_circle(pq, 2.0, Color(1.0, 0.9, 0.3, 0.6))
	# Noms des villages sur la carte du monde
	if not au_village:
		for v in w.communautes.size():
			var cc: Vector2i = terrain.comm_case[v]
			var pv := Vector2((cc.x - o.x + 0.5) * cel.x, (cc.y - o.y - 1.6) * cel.y)
			if pv.x > -100 and pv.x < size.x + 100 and pv.y > -20 and pv.y < size.y + 20:
				draw_string(POLICE, pv + Vector2(-100, 0), w.communautes[v]["nom"], HORIZONTAL_ALIGNMENT_CENTER, 200, maxi(12, taille - 6), Color(1, 1, 1, 0.9))
	# En-tête : lieu et heure
	var lieu: String = w.communautes[vcarte.cid]["nom"] if au_village else "Sur les routes"
	draw_rect(Rect2(0, 0, size.x, 32), Color(0, 0, 0, 0.6))
	draw_string(POLICE, Vector2(8, 23), "%s · %s%s" % [lieu, heure_texte(), " · nuit" if lum < 0.5 else ""], HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 18, Color(0.9, 0.9, 0.8))
	# Messages
	var y := size.y - 8.0 - _messages.size() * 24.0
	if not _messages.is_empty():
		draw_rect(Rect2(0, y - 6, size.x, size.y - y + 6), Color(0, 0, 0, 0.6))
	for msg in _messages:
		draw_string(POLICE, Vector2(8, y + 17), msg[0], HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 17, Color(1.0, 0.85, 0.5))
		y += 24.0


func _glyphe_pnj(pid: int) -> Array:
	var col: Color = w.religion_de(pid)["couleur"]
	var nuit: bool = w.minute < 360 or w.minute >= 1320
	if w.communautes[w.p_comm[pid]]["chef"] == pid:
		return ["♚", Color("ffd860")]
	if w.p_role[pid] == 2:
		return ["☥", col.lightened(0.3)]
	if nuit:
		return ["z", col.darkened(0.3)]
	if w.age(pid) < 14:
		return ["☻", col.lightened(0.2)]
	return ["☺", col]


# ======================================================================
# Gestes : toucher pour aller, glisser pour regarder, pincer pour zoomer
# ======================================================================

func _gui_input(ev: InputEvent) -> void:
	if w == null:
		return
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touches[ev.index] = ev.position
			if _touches.size() == 1:
				_glisse = 0.0
			elif _touches.size() == 2:
				_dist_pince = _ecart()
				_glisse = 999.0
		else:
			_touches.erase(ev.index)
			if _touches.is_empty() and _glisse < 14.0:
				toucher_case(ecran_vers_case(ev.position))
		accept_event()
	elif ev is InputEventScreenDrag:
		_touches[ev.index] = ev.position
		if _touches.size() >= 2:
			var d := _ecart()
			if _dist_pince > 0.0:
				taille = clampi(roundi(taille * d / _dist_pince), 12, 40)
			_dist_pince = d
		else:
			decalage -= ev.relative / _cellule()
			_glisse += ev.relative.length()
		queue_redraw()
		accept_event()
	elif not _tactile:
		if ev is InputEventMouseButton:
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
				taille = clampi(taille + 2, 12, 40)
				queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
				taille = clampi(taille - 2, 12, 40)
				queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_LEFT:
				if ev.pressed:
					_glisse = 0.0
				elif _glisse < 14.0:
					toucher_case(ecran_vers_case(ev.position))
		elif ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			decalage -= ev.relative / _cellule()
			_glisse += ev.relative.length()
			queue_redraw()


func _ecart() -> float:
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1])
