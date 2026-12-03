extends RefCounted
## Génération du monde et de son passé (méthode « entités / événements »).
##
## Avant la partie, on fait vivre rapidement 150 ans d'histoire au niveau
## des communautés seulement : fondations, guerres, schismes, héros...
## Puis on crée les habitants d'aujourd'hui, qui héritent de ce passé
## (rancunes entre villages, ancêtres héroïques, cultes minoritaires).

const Names := preload("res://scripts/sim/names.gd")
const W := preload("res://scripts/sim/world.gd")
const Agregat := preload("res://scripts/sim/agregat.gd")

const EXPLOITS := [
	"repoussa seul%s une meute de loups", "trouva la source qui sauva le village d'une sécheresse",
	"négocia la paix avec les nomades", "bâtit le premier pont sur la rivière",
	"guérit les malades de la fièvre rouge", "mena l'exode à travers les montagnes",
	"vainquit le champion ennemi en combat singulier", "rédigea les premières lois",
]


static func generer(w, graine: int, nb_comm := 28) -> void:
	var rng: RandomNumberGenerator = w.rng
	w.graine = graine
	rng.seed = graine

	# --- Peuples --------------------------------------------------------
	var nb_peuples := 4
	var ordre_peuples: Array = [0, 1, 2, 3]
	_melanger(ordre_peuples, rng)
	for i in nb_peuples:
		var ps: int = ordre_peuples[i]
		var cult: Array = []
		for f in W.N_TRAITS:
			cult.append(rng.randi() % W.N_VALEURS)
		w.peuples.append({"id": i, "nom": Names.nom(rng, ps, 2, 2), "syl": ps, "culture": cult})

	# --- Religions primordiales ---------------------------------------
	var deites: Array = W.DEITES.duplicate()
	_melanger(deites, rng)
	w.jour = -150 * W.JOURS_AN
	for i in 4:
		w.nouvelle_religion(deites[i], w.preceptes_aleatoires(), -1)

	# --- Communautés -----------------------------------------------------
	var positions: Array = []
	var essais := 0
	while positions.size() < nb_comm and essais < 2000:
		essais += 1
		var p := Vector2(rng.randf_range(50, 950), rng.randf_range(50, 950))
		var ok := true
		for q in positions:
			if p.distance_to(q) < 135.0:
				ok = false
				break
		if ok:
			positions.append(p)
	# Chaque peuple occupe une région : on rattache chaque village au foyer de peuple le plus proche.
	var foyers: Array = []
	for i in nb_peuples:
		foyers.append(Vector2(rng.randf_range(150, 850), rng.randf_range(150, 850)))
	for i in positions.size():
		var peuple := 0
		for k in nb_peuples:
			if (positions[i] as Vector2).distance_to(foyers[k]) < (positions[i] as Vector2).distance_to(foyers[peuple]):
				peuple = k
		var rel := peuple if rng.randf() < 0.75 else rng.randi() % 4
		var fond := rng.randi_range(-150, -70)
		w.nouvelle_communaute(Names.nom(rng, w.peuples[peuple]["syl"], 2, 3), peuple, positions[i], rel, rng.randi() % 5, fond)

	# Culture de départ de chaque communauté : celle de son peuple, un peu modifiée.
	for c in w.communautes:
		var base: Array = w.peuples[c["peuple"]]["culture"].duplicate()
		base[rng.randi() % W.N_TRAITS] = rng.randi() % W.N_VALEURS
		base[W.TRAIT_POLITIQUE] = c["regime"]
		c["culture_dom"] = base
		c["religion_maj"] = c["religion_officielle"]

	# Relations de départ
	var n: int = w.communautes.size()
	for i in n:
		for j in range(i + 1, n):
			var prox := clampf(1.3 - (w.communautes[i]["pos"] as Vector2).distance_to(w.communautes[j]["pos"]) / 450.0, 0.15, 1.0)
			w.fixer_relation(i, j, (w._relation_cible(w.communautes[i], w.communautes[j]) + rng.randf_range(-25, 25)) * prox)

	# --- 150 ans d'histoire ----------------------------------------------
	for an in range(-150, 0):
		w.jour = an * W.JOURS_AN
		var actives: Array = []
		for c in w.communautes:
			if c["fondation"] == an:
				_hist(w, c["id"], "Fondation de %s par le peuple %s, fidèle %s." % [
					c["nom"], w.peuples[c["peuple"]]["nom"], w.religions[c["religion_officielle"]]["au"]])
			if c["fondation"] <= an:
				actives.append(c)
		if actives.size() < 2:
			continue
		for c in actives:
			c["religion_maj"] = c["religion_officielle"]
		# relations qui dérivent
		for i in actives.size():
			for j in range(i + 1, actives.size()):
				var a: Dictionary = actives[i]
				var b: Dictionary = actives[j]
				var r: float = w.relation(a["id"], b["id"])
				var prox := clampf(1.3 - (a["pos"] as Vector2).distance_to(b["pos"]) / 450.0, 0.15, 1.0)
				w.fixer_relation(a["id"], b["id"], clampf(lerpf(r, w._relation_cible(a, b) * prox, 0.1) + rng.randf_range(-8, 8), -100, 100))
		for tirage in maxi(1, actives.size() / 10):
			_evenement_hist(w, rng, actives, an)
	# Une guerre peut encore durer au début de la partie (entre voisins seulement).
	w.jour = -1
	for i in n:
		for j in range(i + 1, n):
			var d: float = (w.communautes[i]["pos"] as Vector2).distance_to(w.communautes[j]["pos"])
			if d < 380 and w.relation(i, j) < -45 and rng.randf() < 0.4:
				w.declarer_guerre(i, j, false)
				_hist(w, i, "La guerre entre %s et %s fait toujours rage." % [w.communautes[i]["nom"], w.communautes[j]["nom"]], [j])

	# --- Le présent : tous les villages résumés, puis ceux autour du Voyageur prennent vie.
	w.jour = 0
	for c in w.communautes:
		Agregat.initialiser(w, c, rng)
	w.j_comm = rng.randi() % n
	w._sale = true
	Agregat.maj_niveaux(w)
	w.rafraichir()
	for c in w.communautes:
		if c["detail"]:
			w._legitimite(c)
	var total := 0
	for c in w.communautes:
		total += w.population(c["id"])
	w.journal(2, -1, "Début de la chronique. %d habitants vivent dans %d communautés." % [total, n])


static func _evenement_hist(w, rng: RandomNumberGenerator, actives: Array, an: int) -> void:
	var t := rng.randf()
	if t < 0.06:
		_guerre_hist(w, rng, actives)
	elif t < 0.085:
		_schisme_hist(w, rng, actives)
	elif t < 0.11:
		_conversion_hist(w, rng, actives)
	elif t < 0.14:
		var c: Dictionary = actives[rng.randi() % actives.size()]
		var nr := rng.randi() % 5
		if nr != c["regime"]:
			_hist(w, c["id"], "Révolution à %s : %s cède la place à %s." % [c["nom"], W.REGIMES_ART[c["regime"]], W.REGIMES_ART[nr]])
			c["regime"] = nr
	elif t < 0.16:
		var c: Dictionary = actives[rng.randi() % actives.size()]
		_hist(w, c["id"], "La grande famine ravage %s ; on parlera longtemps de « l'an des ventres creux »." % c["nom"])
	elif t < 0.18:
		_alliance_hist(w, rng, actives)
	elif t < 0.20:
		var c: Dictionary = actives[rng.randi() % actives.size()]
		var femme := rng.randf() < 0.5
		var h := Names.nom(rng, w.peuples[c["peuple"]]["syl"])
		var ex: String = EXPLOITS[rng.randi() % EXPLOITS.size()]
		ex = ex % ("e" if femme else "") if ex.contains("%s") else ex
		c["heros"].append({"nom": h, "exploit": ex, "an": an})
		_hist(w, c["id"], "%s de %s %s. Son nom devient légende." % [h, c["nom"], ex])
	elif t < 0.215:
		var a: Dictionary = actives[rng.randi() % actives.size()]
		var b: Dictionary = actives[rng.randi() % actives.size()]
		if a != b:
			b["rancunes"][a["id"]] = float(b["rancunes"].get(a["id"], 0.0)) + 40.0
			w.fixer_relation(a["id"], b["id"], w.relation(a["id"], b["id"]) - 30)
			_hist(w, a["id"], "Trahison : des guerriers de %s massacrent une caravane de %s. %s ne l'a jamais oublié." % [a["nom"], b["nom"], b["nom"]], [b["id"]])


static func _hist(w, comm: int, texte: String, autres: Array = []) -> void:
	w.histoire.append({"jour": w.jour, "imp": 2, "comm": comm, "autres": autres, "texte": W.elider(texte)})


static func _melanger(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


static func _guerre_hist(w, rng: RandomNumberGenerator, actives: Array) -> void:
	var pire := 1e9
	var pa: Dictionary = {}
	var pb: Dictionary = {}
	for i in actives.size():
		for j in range(i + 1, actives.size()):
			var r: float = w.relation(actives[i]["id"], actives[j]["id"])
			if (actives[i]["pos"] as Vector2).distance_to(actives[j]["pos"]) > 380:
				continue
			if r < pire:
				pire = r
				pa = actives[i]
				pb = actives[j]
	if pa.is_empty() or pire > 0:
		return
	var vainqueur := pa if rng.randf() < 0.5 else pb
	var vaincu := pb if vainqueur == pa else pa
	vaincu["rancunes"][vainqueur["id"]] = float(vaincu["rancunes"].get(vainqueur["id"], 0.0)) + 30.0
	w.fixer_relation(pa["id"], pb["id"], pire - 20)
	var txt := "Guerre entre %s et %s : %s est vaincu et doit payer tribut." % [pa["nom"], pb["nom"], vaincu["nom"]]
	if rng.randf() < 0.4:
		var h := Names.nom(rng, w.peuples[vaincu["peuple"]]["syl"])
		vaincu["heros"].append({"nom": h, "exploit": "tomba en défendant %s" % vaincu["nom"], "an": w.jour / W.JOURS_AN})
		txt += " Le héros %s tombe en défendant les siens." % h
	_hist(w, pa["id"], txt, [pb["id"]])


static func _schisme_hist(w, rng: RandomNumberGenerator, actives: Array) -> void:
	var c: Dictionary = actives[rng.randi() % actives.size()]
	var parent: int = c["religion_officielle"]
	var pr: Dictionary = w.religions[parent]["preceptes"].duplicate()
	var cles: Array = W.PRECEPTES.keys()
	var cle: String = cles[rng.randi() % cles.size()]
	var opts: Array = W.PRECEPTES[cle]
	pr[cle] = opts[rng.randi() % opts.size()]
	var prophete := Names.nom(rng, w.peuples[c["peuple"]]["syl"])
	var nr: int = w.nouvelle_religion(w.religions[parent]["deite"], pr, parent, "Voie " + W.de_nom(prophete))
	var txt := "Schisme à %s : le prophète %s rompt avec %s et fonde %s." % [c["nom"], prophete, w.religions[parent]["le"], w.religions[nr]["le"]]
	if rng.randf() < 0.5:
		c["religion_officielle"] = nr
		txt += " La communauté le suit."
	else:
		txt += " Ses fidèles restent une minorité."
		c["minorite"] = nr
	_hist(w, c["id"], txt)


static func _conversion_hist(w, rng: RandomNumberGenerator, actives: Array) -> void:
	var c: Dictionary = actives[rng.randi() % actives.size()]
	for o in actives:
		if o == c or o["religion_officielle"] == c["religion_officielle"]:
			continue
		if w.relation(c["id"], o["id"]) > 10 and w.religions[o["religion_officielle"]]["preceptes"]["conversion"] == "prosélyte":
			c["minorite"] = c["religion_officielle"]
			c["religion_officielle"] = o["religion_officielle"]
			_hist(w, c["id"], "Les missionnaires de %s convertissent %s %s." % [o["nom"], c["nom"], w.religions[o["religion_officielle"]]["au"]], [o["id"]])
			return


static func _alliance_hist(w, rng: RandomNumberGenerator, actives: Array) -> void:
	var best := -1e9
	var pa: Dictionary = {}
	var pb: Dictionary = {}
	for i in actives.size():
		for j in range(i + 1, actives.size()):
			var r: float = w.relation(actives[i]["id"], actives[j]["id"]) + rng.randf() * 10
			if (actives[i]["pos"] as Vector2).distance_to(actives[j]["pos"]) > 380:
				continue
			if r > best:
				best = r
				pa = actives[i]
				pb = actives[j]
	if pa.is_empty() or best < 20:
		return
	w.fixer_relation(pa["id"], pb["id"], best + 20)
	pa["allies"][pb["id"]] = true
	pb["allies"][pa["id"]] = true
	_hist(w, pa["id"], "%s et %s scellent une alliance par un mariage entre leurs familles." % [pa["nom"], pb["nom"]], [pb["id"]])


