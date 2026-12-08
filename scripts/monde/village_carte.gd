extends RefCounted
## Plan d'un village en cases : place et puits au centre, temple au nord,
## grande maison du chef, maisons des foyers, champs autour, forêt en lisière,
## et quatre chemins qui sortent vers le reste du monde.
## Le plan est régénéré à l'identique (même graine) à chaque visite.
##
## Calcule aussi où se trouve chaque habitant selon l'heure et son action du jour.

const L := 84
const H := 66

enum T { HERBE, ARBRE, CHEMIN, PAVE, MUR, PORTE, PLANCHER, CHAMP, PUITS, AUTEL, MEUBLE }

var cid := -1
var type := PackedByteArray()
var car := PackedStringArray()
var coul := PackedColorArray()
var astar := AStarGrid2D.new()
var maisons: Array = []        # {rect: Rect2i, porte: Vector2i, interieur: Array}
var temple_int: Array = []
var salle_int: Array = []      # grande maison du chef
var porte_salle := Vector2i.ZERO
var rect_temple := Rect2i()
var rect_salle := Rect2i()
var place: Array = []
var champs: Array = []
var recoins: Array = []        # derrière les maisons : on y complote
var sorties := {}              # Vector2i direction -> case de sortie
var foyer_de := {}             # pid -> index de maison (-1 = salle du chef)
var _jour_foyers := -1

const SYMBOLES_DEITE := {"le Soleil": "☼", "la Lune": "☾", "le Feu sacré": "♨", "les Ancêtres": "Ω",
	"la Mère-Rivière": "≈", "l'Un": "●", "les Esprits de la forêt": "♣", "la Montagne": "▲",
	"les Étoiles": "*", "la Terre": "◊"}


static func creer(w, comm: int):
	var v = load("res://scripts/monde/village_carte.gd").new()
	v._generer(w, comm)
	return v


func i(p: Vector2i) -> int:
	return p.y * L + p.x


func dans(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < L and p.y < H


func praticable(p: Vector2i) -> bool:
	return dans(p) and not astar.is_point_solid(p)


func _poser(p: Vector2i, t: int, c: String, col: Color) -> void:
	if not dans(p):
		return
	type[i(p)] = t
	car[i(p)] = c
	coul[i(p)] = col


func _libre(r: Rect2i) -> bool:
	## Libre autour, avec 3 cases devant la façade nord (place pour le toit de la maison au sud).
	for y in range(r.position.y - 3, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(x, y)
			if not dans(p) or x < 3 or y < 3 or x >= L - 3 or y >= H - 3:
				return false
			if type[i(p)] != T.HERBE:
				return false
	return true


func _batiment(r: Rect2i, double: bool, porte: Vector2i, sol: Color) -> Array:
	## Dessine murs + plancher, renvoie les cases intérieures.
	var mur := Color("b0a090") if not double else Color("e0d8c0")
	var interieur: Array = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			var haut := y == r.position.y
			var bas := y == r.end.y - 1
			var gauche := x == r.position.x
			var droite := x == r.end.x - 1
			if haut or bas or gauche or droite:
				var c := "─"
				if gauche or droite:
					c = "│"
				if haut and gauche:
					c = "┌"
				elif haut and droite:
					c = "┐"
				elif bas and gauche:
					c = "└"
				elif bas and droite:
					c = "┘"
				if double:
					c = {"─": "═", "│": "║", "┌": "╔", "┐": "╗", "└": "╚", "┘": "╝"}[c]
				_poser(p, T.MUR, c, mur)
			else:
				_poser(p, T.PLANCHER, ".", sol)
				interieur.append(p)
	_poser(porte, T.PORTE, "+", Color("c08040"))
	return interieur


# ======================================================================
# Génération
# ======================================================================

func _generer(w, comm: int) -> void:
	cid = comm
	var c: Dictionary = w.communautes[comm]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(w.graine) * 1009 + comm * 7907
	type.resize(L * H)
	car.resize(L * H)
	coul.resize(L * H)
	for y in H:
		for x in L:
			_poser(Vector2i(x, y), T.HERBE, [".", ",", "'", "."][rng.randi() % 4], Color("5d8a3c"))
	var cx := L / 2
	var cy := H / 2 + 2
	# Chemins principaux vers les quatre sorties
	for x in L:
		_poser(Vector2i(x, cy), T.CHEMIN, "·", Color("c8a878"))
	for y in H:
		_poser(Vector2i(cx, y), T.CHEMIN, "·", Color("c8a878"))
	sorties = {Vector2i(-1, 0): Vector2i(0, cy), Vector2i(1, 0): Vector2i(L - 1, cy),
		Vector2i(0, -1): Vector2i(cx, 0), Vector2i(0, 1): Vector2i(cx, H - 1)}
	# La place et son puits
	for y in range(cy - 3, cy + 4):
		for x in range(cx - 6, cx + 7):
			_poser(Vector2i(x, y), T.PAVE, "·", Color("a8a8a0"))
			place.append(Vector2i(x, y))
	_poser(Vector2i(cx - 3, cy - 1), T.PUITS, "o", Color("80b0ff"))
	place.erase(Vector2i(cx - 3, cy - 1))
	# Le temple au nord de la place
	var deite: String = w.religions[c["religion_maj"]]["deite"]
	var rt := Rect2i(cx - 6, cy - 13, 13, 9)
	rect_temple = rt
	temple_int = _batiment(rt, true, Vector2i(cx, cy - 5), Color("6a6050"))
	_poser(Vector2i(cx, cy - 11), T.AUTEL, SYMBOLES_DEITE.get(deite, "†"), w.religions[c["religion_maj"]]["couleur"])
	temple_int.erase(Vector2i(cx, cy - 11))
	for x in [cx - 3, cx - 2, cx + 2, cx + 3]:
		for y in [cy - 9, cy - 7]:
			_poser(Vector2i(x, y), T.MEUBLE, "=", Color("8a6a40"))
			temple_int.erase(Vector2i(x, y))
	# La grande maison du chef, à l'est
	var rs := Rect2i(cx + 9, cy - 10, 9, 7)
	rect_salle = rs
	porte_salle = Vector2i(cx + 13, cy - 4)
	salle_int = _batiment(rs, true, porte_salle, Color("6a5848"))
	_poser(Vector2i(cx + 13, cy - 8), T.MEUBLE, "Ψ", Color("e0c060"))
	salle_int.erase(Vector2i(cx + 13, cy - 8))
	# Maisons des foyers, au plus près du centre
	var nb_maisons := maxi(6, ceili(w.population(comm) / 3.6) + 2)
	var candidats: Array = []
	for y in range(4, H - 8):
		for x in range(4, L - 9):
			candidats.append(Vector2i(x, y))
	candidats.sort_custom(func(a, b):
		return absi(a.x + 3 - cx) + absi(a.y + 2 - cy) * 1.3 < absi(b.x + 3 - cx) + absi(b.y + 2 - cy) * 1.3)
	for p in candidats:
		if maisons.size() >= nb_maisons:
			break
		var r := Rect2i(p.x, p.y, 6, 5)
		if not _libre(r):
			continue
		# Porte du côté du centre
		var porte := Vector2i(r.position.x + 2 + rng.randi() % 2, r.end.y - 1) if r.position.y + 2 < cy else Vector2i(r.position.x + 2 + rng.randi() % 2, r.position.y)
		var interieur := _batiment(r, false, porte, Color("5a4a3a"))
		var lit := interieur[rng.randi() % interieur.size()] as Vector2i
		_poser(lit, T.MEUBLE, "θ", Color("a08060"))
		interieur.erase(lit)
		maisons.append({"rect": r, "porte": porte, "interieur": interieur})
		# Recoins derrière la maison
		var dos := r.position.y - 1 if porte.y == r.end.y - 1 else r.end.y
		for x in range(r.position.x, r.end.x):
			var q := Vector2i(x, dos)
			if dans(q) and type[i(q)] == T.HERBE:
				recoins.append(q)
	# Champs autour du village, forêt en lisière
	var rayon := 0.0
	for m in maisons:
		var r: Rect2i = m["rect"]
		rayon = maxf(rayon, Vector2(r.get_center()).distance_to(Vector2(cx, cy)))
	var bruit := FastNoiseLite.new()
	bruit.seed = rng.randi()
	bruit.frequency = 0.08
	for y in H:
		for x in L:
			var p := Vector2i(x, y)
			if type[i(p)] != T.HERBE:
				continue
			var d := Vector2(p).distance_to(Vector2(cx, cy))
			var bord := mini(mini(x, y), mini(L - 1 - x, H - 1 - y))
			if bord < 3 and rng.randf() < 0.75 - bord * 0.2:
				_poser(p, T.ARBRE, ["♣", "♠"][rng.randi() % 2], Color("2f6b2a"))
			elif d > rayon + 3 and d < rayon + 14 and bruit.get_noise_2d(x, y) > -0.15:
				_poser(p, T.CHAMP, "″", Color("a0a040"))
				champs.append(p)
			elif d > rayon + 14 and rng.randf() < 0.12:
				_poser(p, T.ARBRE, "♣", Color("3a7a30"))
	recoins = recoins.filter(func(q): return type[i(q)] == T.HERBE)
	# Graphe de marche
	astar.region = Rect2i(0, 0, L, H)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for y in H:
		for x in L:
			var p := Vector2i(x, y)
			var t: int = type[i(p)]
			if t in [T.MUR, T.ARBRE, T.PUITS, T.AUTEL, T.MEUBLE]:
				astar.set_point_solid(p, true)
			elif t == T.CHAMP:
				astar.set_point_weight_scale(p, 1.5)


# ======================================================================
# Apparence
# ======================================================================

func glyphe(p: Vector2i, saison: int) -> Array:
	var k := i(p)
	if type[k] == T.CHAMP:
		match saison:
			0:
				return ["″", Color("6aa040")]
			1:
				return ["″", Color("d8c850")]
			2:
				return ["″", Color("c09030")]
			_:
				return [".", Color("7a6a50")]
	if type[k] == T.HERBE and saison == 3:
		return [car[k], Color("a8b0b0")]  # givre
	return [car[k], coul[k]]


# ======================================================================
# Où sont les habitants ?
# ======================================================================

func maj_foyers(w) -> void:
	## Regroupe les habitants en foyers et attribue une maison à chacun.
	if _jour_foyers == w.jour:
		return
	_jour_foyers = w.jour
	foyer_de.clear()
	var m: Array = w.membres(cid)
	var chef: int = w.communautes[cid]["chef"]
	var cle := {}
	for pid in m:
		cle[pid] = _cle_foyer(w, pid, chef)
	var index := {}
	var n := 0
	for pid in m:
		var k: int = cle[pid]
		if k == -1:
			foyer_de[pid] = -1
			continue
		if not index.has(k):
			index[k] = n % maxi(1, maisons.size())
			n += 1
		foyer_de[pid] = index[k]


func _cle_foyer(w, pid: int, chef: int) -> int:
	var p := pid
	for prof in 3:
		if p == chef or (w.vivant(w.p_conjoint[p]) and w.p_conjoint[p] == chef):
			return -1
		var conj: int = w.p_conjoint[p]
		if w.vivant(conj) and w.p_comm[conj] == cid:
			return mini(p, conj)
		# Enfant ou jeune célibataire : chez ses parents
		var par: int = w.p_parent2[p] if w.vivant(w.p_parent2[p]) else w.p_parent1[p]
		if w.age(p) < 22 and w.vivant(par) and w.p_comm[par] == cid:
			p = par
			continue
		return p
	return p


func _maison(w, pid: int) -> Dictionary:
	var k: int = foyer_de.get(pid, 0)
	if k == -1 or maisons.is_empty():
		return {"interieur": salle_int, "porte": porte_salle}
	return maisons[k]


static func _h(a: int, b: int) -> int:
	return absi(hash(a * 92821 + b * 68917))


func cible(w, pid: int) -> Vector2i:
	## Case où cet habitant veut être, selon l'heure, son rôle et son action du jour.
	var mn: int = w.minute
	var h := _h(pid, w.jour)
	var maison := _maison(w, pid)
	var chez: Array = maison["interieur"]
	var c: Dictionary = w.communautes[cid]
	var age: int = w.age(pid)
	if mn < 360 or mn >= 1320:
		return chez[h % chez.size()]  # nuit : on dort à la maison
	var fete: bool = int(c.get("fete_jusqua", -1)) >= w.jour
	if fete and mn >= 540:
		return (temple_int[h % temple_int.size()] if h % 3 == 0 else place[h % place.size()])
	if mn < 480 or mn >= 1140:
		# Matin et soir : devant chez soi, ou sur la place pour les sociables
		if (w.perso(pid, w.SOC) > 0.55 or age < 14) and h % 3 == 0:
			return place[(h / 7) % place.size()]
		var porte: Vector2i = maison["porte"]
		for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if praticable(porte + d) and type[i(porte + d)] != T.PLANCHER:
				return porte + d
		return porte
	if c["chef"] == pid:
		return salle_int[h % salle_int.size()] if h % 2 == 0 else place[h % place.size()]
	if w.p_role[pid] == 2:
		return temple_int[h % temple_int.size()]
	match int(w.p_action[pid]):
		0:  # travaille
			if not champs.is_empty():
				return champs[h % champs.size()]
		1:  # prie
			return temple_int[h % temple_int.size()]
		3:  # prêche
			return place[h % place.size()]
		4:  # complote
			if not recoins.is_empty():
				return recoins[(h / 3) % recoins.size()]
		5:  # part commercer : sur un chemin de sortie
			var s: Array = sorties.values()
			var e: Vector2i = s[h % s.size()]
			return _vers_centre(e, 4)
		7:  # vole : rôde près d'une maison
			if not maisons.is_empty():
				return maisons[h % maisons.size()]["porte"]
		8:  # joue
			return place[h % place.size()]
	# Discussions, fêtes privées, jeux : sur la place pour certains, devant chez soi ou chez un voisin pour les autres
	if h % 3 == 0:
		return place[h % place.size()]
	var autre: Dictionary = maisons[(h / 5) % maisons.size()] if h % 3 == 1 and not maisons.is_empty() else maison
	return _devant(autre["porte"], h)


func _devant(porte: Vector2i, h: int) -> Vector2i:
	## Une case libre juste devant une porte.
	var dirs := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	for k in 4:
		var d: Vector2i = dirs[(k + h) % 4]
		for n in [1, 2]:
			var q: Vector2i = porte + d * n + Vector2i((h % 3) - 1, 0) * (n - 1)
			if praticable(q) and type[i(q)] != T.PLANCHER:
				return q
	return porte


func _vers_centre(e: Vector2i, n: int) -> Vector2i:
	var d := (Vector2i(L / 2, H / 2 + 2) - e).sign()
	return e + d * n
