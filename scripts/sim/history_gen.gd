extends RefCounted
## Génération du monde et de son passé (méthode « entités / événements »).
##
## Avant la partie, on fait vivre rapidement 150 ans d'histoire au niveau
## des communautés seulement : fondations, guerres, schismes, héros...
## Puis on crée les habitants d'aujourd'hui, qui héritent de ce passé
## (rancunes entre villages, ancêtres héroïques, cultes minoritaires).

const Names := preload("res://scripts/sim/names.gd")
const W := preload("res://scripts/sim/world.gd")

const EXPLOITS := [
	"repoussa seul%s une meute de loups", "trouva la source qui sauva le village d'une sécheresse",
	"négocia la paix avec les nomades", "bâtit le premier pont sur la rivière",
	"guérit les malades de la fièvre rouge", "mena l'exode à travers les montagnes",
	"vainquit le champion ennemi en combat singulier", "rédigea les premières lois",
]


static func generer(w, graine: int, nb_comm := 5) -> void:
	var rng: RandomNumberGenerator = w.rng
	w.graine = graine
	rng.seed = graine

	# --- Peuples --------------------------------------------------------
	var nb_peuples := 3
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
	for i in 3:
		w.nouvelle_religion(deites[i], w.preceptes_aleatoires(), -1)

	# --- Communautés -----------------------------------------------------
	var positions: Array = []
	var essais := 0
	while positions.size() < nb_comm and essais < 2000:
		essais += 1
		var p := Vector2(rng.randf_range(80, 920), rng.randf_range(80, 920))
		var ok := true
		for q in positions:
			if p.distance_to(q) < 300.0:
				ok = false
				break
		if ok:
			positions.append(p)
	for i in positions.size():
		var peuple := i % nb_peuples
		var rel := peuple if rng.randf() < 0.75 else rng.randi() % 3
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
			w.fixer_relation(i, j, w._relation_cible(w.communautes[i], w.communautes[j]) + rng.randf_range(-25, 25))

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
				w.fixer_relation(a["id"], b["id"], clampf(lerpf(r, w._relation_cible(a, b), 0.1) + rng.randf_range(-8, 8), -100, 100))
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
	# Une guerre peut encore durer au début de la partie.
	w.jour = -1
	for i in n:
		for j in range(i + 1, n):
			if w.relation(i, j) < -45 and rng.randf() < 0.5:
				w.declarer_guerre(i, j, false)
				_hist(w, i, "La guerre entre %s et %s fait toujours rage." % [w.communautes[i]["nom"], w.communautes[j]["nom"]], [j])

	w.jour = 0
	_peupler(w, rng)
	w.rafraichir()
	for c in w.communautes:
		w._succession(c, "", -1, false)
		w._legitimite(c)
	w.journal(2, -1, "Début de la chronique. %d habitants vivent dans %d communautés." % [w.vivants().size(), n])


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


# ----------------------------------------------------------------------
# Population d'aujourd'hui
# ----------------------------------------------------------------------

static func _peupler(w, rng: RandomNumberGenerator) -> void:
	for c in w.communautes:
		var cible := rng.randi_range(45, 70)
		var depart: int = w.nb
		var base: Array = c["culture_dom"]
		var minorite: int = c.get("minorite", -1)
		if minorite < 0 or minorite == c["religion_officielle"]:
			minorite = (int(c["religion_officielle"]) + 1 + rng.randi() % (w.religions.size() - 1)) % w.religions.size()
		while w.nb - depart < cible:
			var rel: int = c["religion_officielle"] if rng.randf() < 0.82 else minorite
			var cult: Array = base.duplicate()
			for f in W.N_TRAITS:
				if rng.randf() < 0.15:
					cult[f] = rng.randi() % W.N_VALEURS
			if rng.randf() < 0.4:
				cult[W.TRAIT_POLITIQUE] = rng.randi() % 5
			var foyer: Array = []
			var a1 := rng.randi_range(20, 55)
			var a2 := clampi(a1 + rng.randi_range(-6, 6), 18, 70)
			var f1 := rng.randf() < 0.5
			var p1 := _creer(w, rng, c, rel, cult, a1, f1)
			var p2 := _creer(w, rng, c, rel, cult, a2, not f1)
			w.p_conjoint[p1] = p2
			w.p_conjoint[p2] = p1
			_lier(w, rng, p1, p2, 55)
			foyer.append_array([p1, p2])
			var mere := p1 if f1 else p2
			var pere := p2 if f1 else p1
			var max_enfant := mini(a1, a2) - 17
			if max_enfant > 0:
				for k in rng.randi_range(0, 4):
					var en := _creer(w, rng, c, rel, cult, rng.randi_range(0, mini(max_enfant, 30)), rng.randf() < 0.5)
					w.p_parent1[en] = mere
					w.p_parent2[en] = pere
					w.p_peuple[en] = w.p_peuple[mere]
					w.p_richesse[en] = 0.5
					_lier(w, rng, en, mere, 60)
					_lier(w, rng, en, pere, 60)
					for fr in foyer:
						if fr != mere and fr != pere:
							_lier(w, rng, en, fr, 40)
					foyer.append(en)
			if rng.randf() < 0.25 and a1 < 50:
				var vieux := _creer(w, rng, c, rel, cult, rng.randi_range(a1 + 18, a1 + 35), rng.randf() < 0.6)
				w.p_parent1[p1] = vieux
				_lier(w, rng, vieux, p1, 55)
				foyer.append(vieux)
			# Ancêtre héroïque
			if not c["heros"].is_empty() and rng.randf() < 0.35:
				var h: Dictionary = c["heros"][rng.randi() % c["heros"].size()]
				for q in foyer:
					w.souvenir(q, "ancetre", {"nom": h["nom"], "exploit": h["exploit"]})
		# Connaissances dans le village
		var m: Array = []
		for i in range(depart, w.nb):
			m.append(i)
		for pid in m:
			for k in 6:
				var q: int = m[rng.randi() % m.size()]
				if q == pid or w.p_opinion[pid].has(q):
					continue
				var o: float = (w.similarite(pid, q) - 0.4) * 60.0 + rng.randf_range(-15, 15)
				o += 10.0 if w.p_religion[pid] == w.p_religion[q] else -w._friction(pid, q) * 5.0
				w.changer_opinion(pid, q, o)
		# Quelques rumeurs déjà en circulation
		for k in 3:
			var src: int = m[rng.randi() % m.size()]
			var cible_r: int = m[rng.randi() % m.size()]
			if src != cible_r and w.age(src) >= 16 and w.age(cible_r) >= 16:
				w.changer_opinion(src, cible_r, -50)
				var kk: String = ["vol", "complot", "vol"][k]
				w.p_croyances[src].append({"sur": cible_r, "k": kk, "vrai": false, "de": src, "origine": src, "jour": -rng.randi_range(10, 300)})
		c["nourriture"] = cible * 60.0


static func _creer(w, rng: RandomNumberGenerator, c: Dictionary, rel: int, cult: Array, age: int, femme: bool) -> int:
	var cu: Array = cult.duplicate()
	for f in W.N_TRAITS:
		if rng.randf() < 0.08:
			cu[f] = rng.randi() % W.N_VALEURS
	var pers: Array = []
	for k in 5:
		pers.append((rng.randf() + rng.randf()) * 0.5 if k != W.AGR else rng.randf() * rng.randf() + rng.randf() * 0.3)
	var peuple: int = c["peuple"]
	var naissance := -age * W.JOURS_AN - rng.randi() % W.JOURS_AN
	return w.ajouter_habitant(c["id"], peuple, rel, femme, naissance, cu, pers, Names.nom(rng, w.peuples[peuple]["syl"]))


static func _lier(w, rng: RandomNumberGenerator, a: int, b: int, base: float) -> void:
	w.changer_opinion(a, b, base + rng.randf_range(-20, 20))
	w.changer_opinion(b, a, base + rng.randf_range(-20, 20))
