extends RefCounted
## Carte du monde en cases (200 × 200), générée à partir de la graine du monde :
## relief et humidité (bruit), lacs, rivières, forêts, collines, montagnes,
## villages (aux positions de la simulation) et routes qui les relient.
## Une case = 5 unités de la carte de simulation (1000 × 1000).

const ECHELLE := 5.0
const L := 200
const H := 200

enum T { HERBE, PRAIRIE, FORET, COLLINE, MONTAGNE, EAU, RIVIERE, ROUTE, PONT, VILLAGE, SABLE }

# Temps de marche par case (en minutes), selon le terrain. 288 min = 1/5 de jour.
const MINUTES := {T.HERBE: 288, T.PRAIRIE: 288, T.FORET: 430, T.COLLINE: 560, T.MONTAGNE: 860,
	T.EAU: 900, T.RIVIERE: 600, T.ROUTE: 200, T.PONT: 200, T.VILLAGE: 150, T.SABLE: 320}

var cases := PackedByteArray()
var village := PackedInt32Array()   # id de communauté sur les cases de village, sinon -1
var var_glyphe := PackedByteArray() # petite variation visuelle par case
var comm_case: Array = []           # Vector2i du centre de chaque village
var astar := AStarGrid2D.new()


static func creer(w):
	var t = load("res://scripts/monde/terrain.gd").new()
	t._generer(w)
	return t


func i(x: int, y: int) -> int:
	return y * L + x


func dans(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < L and y < H


func type_en(p: Vector2i) -> int:
	return cases[i(p.x, p.y)] if dans(p.x, p.y) else T.EAU


func vers_case(pos: Vector2) -> Vector2i:
	return Vector2i(clampi(int(pos.x / ECHELLE), 0, L - 1), clampi(int(pos.y / ECHELLE), 0, H - 1))


func vers_monde(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * ECHELLE, (c.y + 0.5) * ECHELLE)


# ======================================================================
# Génération
# ======================================================================

func _generer(w) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(w.graine) * 7919 + 13
	cases.resize(L * H)
	village.resize(L * H)
	village.fill(-1)
	var_glyphe.resize(L * H)
	var relief := FastNoiseLite.new()
	relief.seed = rng.randi()
	relief.frequency = 0.018
	relief.fractal_octaves = 4
	var humide := FastNoiseLite.new()
	humide.seed = rng.randi()
	humide.frequency = 0.03
	var alt := PackedFloat32Array()
	alt.resize(L * H)
	for y in H:
		for x in L:
			var e := relief.get_noise_2d(x, y)
			var h := humide.get_noise_2d(x, y)
			alt[i(x, y)] = e
			var t := T.HERBE
			if e < -0.42:
				t = T.EAU
			elif e < -0.36:
				t = T.SABLE
			elif e > 0.48:
				t = T.MONTAGNE
			elif e > 0.3:
				t = T.COLLINE
			elif h > 0.12:
				t = T.FORET
			elif h < -0.25:
				t = T.PRAIRIE
			cases[i(x, y)] = t
			var_glyphe[i(x, y)] = rng.randi() % 256
	# Rivières : elles descendent des hauteurs vers l'eau ou le bord
	for k in 7:
		var p := Vector2i(rng.randi_range(10, L - 11), rng.randi_range(10, H - 11))
		for essai in 40:
			if alt[i(p.x, p.y)] > 0.3:
				break
			p = Vector2i(rng.randi_range(10, L - 11), rng.randi_range(10, H - 11))
		_riviere(p, alt, rng)
	# Villages : on dégage le terrain autour
	comm_case = []
	for c in w.communautes:
		var cc := vers_case(c["pos"])
		cc = Vector2i(clampi(cc.x, 3, L - 4), clampi(cc.y, 3, H - 4))
		comm_case.append(cc)
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var q := cc + Vector2i(dx, dy)
				if absi(dx) <= 1 and absi(dy) <= 1:
					cases[i(q.x, q.y)] = T.VILLAGE
					village[i(q.x, q.y)] = c["id"]
				elif cases[i(q.x, q.y)] in [T.EAU, T.MONTAGNE, T.FORET, T.RIVIERE]:
					cases[i(q.x, q.y)] = T.HERBE
	# Routes : chaque village est relié à ses deux voisins les plus proches
	var route := AStarGrid2D.new()
	route.region = Rect2i(0, 0, L, H)
	route.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	route.update()
	for y in H:
		for x in L:
			var poids := 1.0
			match cases[i(x, y)]:
				T.FORET:
					poids = 2.5
				T.COLLINE:
					poids = 4.0
				T.MONTAGNE:
					poids = 14.0
				T.EAU:
					poids = 30.0
				T.RIVIERE:
					poids = 6.0
				T.SABLE:
					poids = 1.5
			route.set_point_weight_scale(Vector2i(x, y), poids)
	var faites := {}
	for a in comm_case.size():
		var proches: Array = []
		for b in comm_case.size():
			if a != b:
				proches.append([(comm_case[a] as Vector2i).distance_to(comm_case[b]), b])
		proches.sort_custom(func(u, v): return u[0] < v[0])
		for k in mini(2, proches.size()):
			var b: int = proches[k][1]
			var cle := "%d-%d" % [mini(a, b), maxi(a, b)]
			if faites.has(cle):
				continue
			faites[cle] = true
			for q in route.get_id_path(comm_case[a], comm_case[b]):
				var t: int = cases[i(q.x, q.y)]
				if t == T.VILLAGE:
					continue
				cases[i(q.x, q.y)] = T.PONT if t == T.RIVIERE or t == T.EAU else T.ROUTE
				route.set_point_weight_scale(q, 0.5)  # les routes suivantes réutilisent celles-ci
	# Graphe de marche du joueur
	astar.region = Rect2i(0, 0, L, H)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for y in H:
		for x in L:
			var t: int = cases[i(x, y)]
			var p := Vector2i(x, y)
			if t == T.EAU:
				astar.set_point_solid(p, true)
			else:
				astar.set_point_weight_scale(p, MINUTES[t] / 288.0)


func _riviere(depart: Vector2i, alt: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var p := depart
	var vus := {}
	for pas in 400:
		vus[p] = true
		if cases[i(p.x, p.y)] == T.EAU:
			return
		cases[i(p.x, p.y)] = T.RIVIERE
		var meilleur := p
		var bas := INF
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if not dans(q.x, q.y):
				return
			if vus.has(q):
				continue
			var a: float = alt[i(q.x, q.y)] + rng.randf() * 0.04
			if a < bas:
				bas = a
				meilleur = q
		if meilleur == p:
			return
		p = meilleur


# ======================================================================
# Apparence
# ======================================================================

const C_HERBE := Color("5d8a3c")
const C_PRAIRIE := Color("9aa84a")
const C_FORET := Color("2f6b2a")
const C_COLLINE := Color("8a7a4a")
const C_MONTAGNE := Color("a0a0a8")
const C_EAU := Color("3a6fd0")
const C_RIVIERE := Color("5a9ae8")
const C_ROUTE := Color("c8a878")
const C_SABLE := Color("d8c890")


func glyphe(x: int, y: int) -> Array:
	## [caractère, couleur] de la case.
	var t: int = cases[i(x, y)]
	var v: int = var_glyphe[i(x, y)]
	match t:
		T.HERBE:
			return [[".", ",", "'", "."][v % 4], C_HERBE]
		T.PRAIRIE:
			return [["\"", ".", "'", "\""][v % 4], C_PRAIRIE]
		T.FORET:
			return [["♣", "♠", "♣", "♣"][v % 4], C_FORET.lightened((v % 5) * 0.04)]
		T.COLLINE:
			return ["∩", C_COLLINE]
		T.MONTAGNE:
			return ["▲", C_MONTAGNE.darkened((v % 4) * 0.08)]
		T.EAU:
			return [["≈", "~"][v % 2], C_EAU]
		T.RIVIERE:
			return ["≈", C_RIVIERE]
		T.ROUTE:
			return ["·", C_ROUTE]
		T.PONT:
			return ["═", C_ROUTE]
		T.SABLE:
			return [".", C_SABLE]
		T.VILLAGE:
			return ["⌂", Color.WHITE]
	return ["?", Color.MAGENTA]
