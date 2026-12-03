extends RefCounted
## Niveaux de détail : seuls les villages autour du Voyageur sont simulés
## habitant par habitant. Les autres vivent « en résumé » : population,
## répartition des cultes et des idéaux politiques, réserves, chef, légitimité.
##
## Quand un village s'approche, detailler() fait naître des habitants cohérents
## avec ce résumé (ou réveille ceux qui y vivaient déjà). Quand il s'éloigne,
## agreger() le résume et ses habitants sont mis en sommeil (gardés intacts).
##
## Fonctions statiques sur le monde `w`. Ne preload pas world.gd (dépendance circulaire).

const Names := preload("res://scripts/sim/names.gd")

const RAYON_DETAIL := 240.0   # distance (unités de carte) des villages simulés en détail
const MAX_DETAIL := 5         # au plus, en comptant celui où l'on est
const CHEF := 1


# ======================================================================
# Choix des villages détaillés
# ======================================================================

static func maj_niveaux(w) -> void:
	var centre: Vector2 = w.j_pos if w.j_dehors else w.communautes[w.j_comm]["pos"]
	var voulus := {} if w.j_dehors else {w.j_comm: true}
	if w.j_destination >= 0:
		voulus[w.j_destination] = true
	var proches: Array = []
	for c in w.communautes:
		var d: float = (c["pos"] as Vector2).distance_to(centre)
		if d <= RAYON_DETAIL and w.population(c["id"]) > 0:
			proches.append([d, c["id"]])
	proches.sort_custom(func(a, b): return a[0] < b[0])
	for p in proches:
		if voulus.size() >= MAX_DETAIL:
			break
		voulus[p[1]] = true
	for c in w.communautes:
		var veut: bool = voulus.has(c["id"])
		if veut and not c["detail"]:
			detailler(w, c)
		elif not veut and c["detail"]:
			agreger(w, c)


static func population(w, c: int) -> int:
	return int(w.communautes[c]["pop"])


# ======================================================================
# Initialisation d'un village jamais visité
# ======================================================================

static func initialiser(w, c: Dictionary, rng: RandomNumberGenerator) -> void:
	var pop := rng.randi_range(40, 140)
	if rng.randf() < 0.12:
		pop = rng.randi_range(150, 220)  # quelques bourgs plus peuplés
	c["pop"] = pop
	c["detail"] = false
	var off: int = c["religion_officielle"]
	var mino: int = c.get("minorite", -1)
	if mino < 0 or mino == off:
		mino = (off + 1 + rng.randi() % (w.religions.size() - 1)) % w.religions.size()
	var part := rng.randf_range(0.72, 0.95)
	c["religions"] = {off: roundi(pop * part), mino: pop - roundi(pop * part)}
	c["religion_maj"] = off
	var ideaux := [0.0, 0.0, 0.0, 0.0, 0.0]
	ideaux[c["regime"]] = 0.55
	for k in 9:
		ideaux[rng.randi() % 5] += 0.05
	c["ideaux"] = ideaux
	c["chef_nom"] = Names.nom(rng, w.peuples[c["peuple"]]["syl"])
	c["chef_perso"] = {"agr": rng.randf() * 0.8, "amb": rng.randf(), "pie": rng.randf()}
	c["nourriture"] = pop * 60.0
	c["legitimite"] = rng.randf_range(0.45, 0.75)


# ======================================================================
# Passage au résumé
# ======================================================================

static func agreger(w, c: Dictionary) -> void:
	var m: Array = w.membres(c["id"])
	w._parts_religion(c)
	c["pop"] = m.size()
	var ideaux := [0.0, 0.0, 0.0, 0.0, 0.0]
	var n := 0
	for pid in m:
		if w.age(pid) >= 14:
			ideaux[w.p_culture[pid * w.N_TRAITS + w.TRAIT_POLITIQUE]] += 1.0
			n += 1
	for i in 5:
		ideaux[i] = ideaux[i] / maxi(1, n)
	c["ideaux"] = ideaux
	var chef: int = c["chef"]
	if w.vivant(chef):
		c["chef_nom"] = w.nom(chef)
		c["chef_perso"] = {"agr": w.perso(chef, w.AGR), "amb": w.perso(chef, w.AMB), "pie": w.perso(chef, w.PIE)}
	c["conspirateurs"].clear()
	c["detail"] = false
	w._sale = true


# ======================================================================
# Passage au détail
# ======================================================================

static func detailler(w, c: Dictionary) -> void:
	var rng: RandomNumberGenerator = w.rng
	var cid: int = c["id"]
	c["detail"] = true
	w._sale = true
	var gens: Array = []
	for pid in w.nb:
		if w.p_vivant[pid] == 1 and w.p_comm[pid] == cid:
			gens.append(pid)
	var cible: int = maxi(int(c["pop"]), 8)
	# Trop de dormeurs : certains sont morts ou partis pendant l'absence
	if gens.size() > cible:
		gens.shuffle()
		gens.sort_custom(func(a, b): return w.age(a) > w.age(b))
		var en_trop := gens.size() - cible
		for i in en_trop:
			var pid: int = gens[i]
			if w.p_role[pid] == CHEF and w.nom(pid) == c.get("chef_nom", ""):
				continue
			w.p_vivant[pid] = 0
			w.p_mort[pid] = w.jour
		gens = gens.slice(en_trop)
	# Trop peu : de nouveaux habitants (naissances, arrivées)
	if gens.size() < cible:
		peupler(w, rng, c, cible - gens.size())
	w._sale = true
	var m: Array = w.membres(cid)
	_ajuster_religions(w, c, m)
	_ajuster_ideaux(w, c, m)
	# Le chef
	var chef: int = c["chef"]
	var nom_chef: String = c.get("chef_nom", "")
	if not (w.vivant(chef) and w.p_comm[chef] == cid and (nom_chef == "" or w.nom(chef) == nom_chef)):
		if chef >= 0 and chef < w.nb and w.p_role[chef] == CHEF:
			w.p_role[chef] = 0
		chef = _creer_chef(w, rng, c)
	c["chef"] = chef
	w.p_role[chef] = CHEF
	w._parts_religion(c)
	w._assurer_pretres(c, false)


static func _creer_chef(w, rng: RandomNumberGenerator, c: Dictionary) -> int:
	## Un nouveau foyer dont l'adulte principal est le chef connu de loin.
	var avant: int = w.nb
	peupler(w, rng, c, 2)
	var chef := avant
	for pid in range(avant, w.nb):
		if w.age(pid) >= 25:
			chef = pid
			break
	if c.get("chef_nom", "") != "":
		w.p_nom[chef] = c["chef_nom"]
	var cp: Dictionary = c.get("chef_perso", {})
	if not cp.is_empty():
		w.p_perso[chef * 5 + w.AGR] = cp["agr"]
		w.p_perso[chef * 5 + w.AMB] = cp["amb"]
		w.p_perso[chef * 5 + w.PIE] = cp["pie"]
	w.p_religion[chef] = c["religion_maj"]
	w.p_culture[chef * w.N_TRAITS + w.TRAIT_POLITIQUE] = c["regime"]
	w._sale = true
	return chef


static func _ajuster_religions(w, c: Dictionary, m: Array) -> void:
	## Fait correspondre la répartition des cultes à celle du résumé.
	var cible: Dictionary = c["religions"]
	var total := 0
	for r in cible:
		total += int(cible[r])
	if total <= 0:
		return
	var actuel := {}
	for pid in m:
		actuel[w.p_religion[pid]] = int(actuel.get(w.p_religion[pid], 0)) + 1
	var voulu := {}
	for r in cible:
		voulu[r] = roundi(float(cible[r]) / total * m.size())
	var ordre: Array = m.duplicate()
	ordre.shuffle()
	for pid in ordre:
		if w.p_role[pid] == CHEF:
			continue
		var r: int = w.p_religion[pid]
		if int(actuel.get(r, 0)) <= int(voulu.get(r, 0)):
			continue
		for r2 in voulu:
			if int(actuel.get(r2, 0)) < int(voulu[r2]):
				actuel[r] = int(actuel[r]) - 1
				actuel[r2] = int(actuel.get(r2, 0)) + 1
				w.p_religion[pid] = r2
				if w.p_role[pid] == 2:
					w.p_role[pid] = 0
				break


static func _ajuster_ideaux(w, c: Dictionary, m: Array) -> void:
	var ideaux: Array = c.get("ideaux", [])
	if ideaux.size() != 5:
		return
	var adultes: Array = []
	for pid in m:
		if w.age(pid) >= 14:
			adultes.append(pid)
	adultes.shuffle()
	var i := 0
	for k in 5:
		var n := roundi(float(ideaux[k]) * adultes.size())
		for t in n:
			if i >= adultes.size():
				return
			w.p_culture[adultes[i] * w.N_TRAITS + w.TRAIT_POLITIQUE] = k
			i += 1


# ======================================================================
# Création d'habitants (foyers)
# ======================================================================

static func peupler(w, rng: RandomNumberGenerator, c: Dictionary, nombre: int, parts_forcees := {}) -> void:
	## Ajoute `nombre` habitants environ, en foyers, selon le résumé du village.
	var depart: int = w.nb
	var base: Array = c["culture_dom"]
	var parts: Dictionary = c["religions"] if parts_forcees.is_empty() else parts_forcees
	var ideaux: Array = c.get("ideaux", [])
	while w.nb - depart < nombre:
		var rel: int = _tirer_religion(rng, parts, c["religion_maj"])
		var cult: Array = base.duplicate()
		for f in w.N_TRAITS:
			if rng.randf() < 0.15:
				cult[f] = rng.randi() % w.N_VALEURS
		cult[w.TRAIT_POLITIQUE] = _tirer_ideal(rng, ideaux, c["regime"])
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
		if max_enfant > 0 and w.nb - depart < nombre:
			for k in rng.randi_range(0, 4):
				var en := _creer(w, rng, c, rel, cult, rng.randi_range(0, mini(max_enfant, 30)), rng.randf() < 0.5)
				w.p_parent1[en] = mere
				w.p_parent2[en] = pere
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
		if not c["heros"].is_empty() and rng.randf() < 0.35:
			var h: Dictionary = c["heros"][rng.randi() % c["heros"].size()]
			for q in foyer:
				w.souvenir(q, "ancetre", {"nom": h["nom"], "exploit": h["exploit"]})
	# Connaissances : avec les nouveaux et les anciens du village
	var tous: Array = []
	for pid in w.nb:
		if w.p_vivant[pid] == 1 and w.p_comm[pid] == c["id"]:
			tous.append(pid)
	for pid in range(depart, w.nb):
		for k in 6:
			var q: int = tous[rng.randi() % tous.size()]
			if q == pid or w.p_opinion[pid].has(q):
				continue
			var o: float = (w.similarite(pid, q) - 0.4) * 60.0 + rng.randf_range(-15, 15)
			o += 10.0 if w.p_religion[pid] == w.p_religion[q] else -w._friction(pid, q) * 5.0
			w.changer_opinion(pid, q, o)
			w.changer_opinion(q, pid, o * 0.8)
	# Quelques rumeurs déjà en circulation
	for k in maxi(1, (w.nb - depart) / 20):
		var src: int = tous[rng.randi() % tous.size()]
		var cible_r: int = tous[rng.randi() % tous.size()]
		if src != cible_r and w.age(src) >= 16 and w.age(cible_r) >= 16:
			w.changer_opinion(src, cible_r, -50)
			var kk: String = ["vol", "complot", "vol"][k % 3]
			w.p_croyances[src].append({"sur": cible_r, "k": kk, "vrai": false, "de": src, "origine": src, "jour": w.jour - rng.randi_range(10, 300)})


static func _tirer_religion(rng: RandomNumberGenerator, parts: Dictionary, defaut: int) -> int:
	var total := 0
	for r in parts:
		total += int(parts[r])
	if total <= 0:
		return defaut
	var t := rng.randi() % total
	for r in parts:
		t -= int(parts[r])
		if t < 0:
			return r
	return defaut


static func _tirer_ideal(rng: RandomNumberGenerator, ideaux: Array, defaut: int) -> int:
	if ideaux.size() != 5:
		return defaut if rng.randf() < 0.6 else rng.randi() % 5
	var t := rng.randf()
	for k in 5:
		t -= float(ideaux[k])
		if t <= 0.0:
			return k
	return defaut


static func _creer(w, rng: RandomNumberGenerator, c: Dictionary, rel: int, cult: Array, age: int, femme: bool) -> int:
	var cu: Array = cult.duplicate()
	for f in w.N_TRAITS:
		if f != w.TRAIT_POLITIQUE and rng.randf() < 0.08:
			cu[f] = rng.randi() % w.N_VALEURS
	var pers: Array = []
	for k in 5:
		pers.append((rng.randf() + rng.randf()) * 0.5 if k != w.AGR else rng.randf() * rng.randf() + rng.randf() * 0.3)
	var peuple: int = c["peuple"]
	var naissance: int = w.jour - age * w.JOURS_AN - rng.randi() % w.JOURS_AN
	return w.ajouter_habitant(c["id"], peuple, rel, femme, naissance, cu, pers, Names.nom(rng, w.peuples[peuple]["syl"]))


static func _lier(w, rng: RandomNumberGenerator, a: int, b: int, base: float) -> void:
	w.changer_opinion(a, b, base + rng.randf_range(-20, 20))
	w.changer_opinion(b, a, base + rng.randf_range(-20, 20))


# ======================================================================
# Vie d'un village résumé (chaque mois)
# ======================================================================

static func retirer(w, c: Dictionary, n: int) -> int:
	## Retire n habitants d'un village résumé (morts, départs), cultes au prorata.
	n = mini(n, int(c["pop"]))
	for k in n:
		var r: int = _tirer_religion(w.rng, c["religions"], c["religion_maj"])
		if int(c["religions"].get(r, 0)) > 0:
			c["religions"][r] = int(c["religions"][r]) - 1
	c["pop"] = int(c["pop"]) - n
	return n


static func ajouter(w, c: Dictionary, n: int, rel := -1) -> void:
	for k in n:
		var r: int = rel if rel >= 0 else _tirer_religion(w.rng, c["religions"], c["religion_maj"])
		c["religions"][r] = int(c["religions"].get(r, 0)) + 1
	c["pop"] = int(c["pop"]) + n


static func _arrondi(w, x: float) -> int:
	## Arrondi aléatoire : 2,3 donne 2 (70 %) ou 3 (30 %).
	var b := floori(x)
	return b + (1 if w.rng.randf() < x - b else 0)


static func mensuel(w, c: Dictionary, mois: int) -> void:
	var pop: int = c["pop"]
	if pop <= 0:
		return
	var rng: RandomNumberGenerator = w.rng
	var cid: int = c["id"]
	var saison: int = mini(3, mois / 3)
	# --- Nourriture ------------------------------------------------------
	var production: float = pop * 30.0 * w.PROD_SAISON[saison] / 0.98 * c["fertilite"] * c["recolte"] * rng.randf_range(0.9, 1.12)
	c["nourriture"] = minf(c["nourriture"] + production - pop * 30.0, pop * 100.0)
	var famine: bool = c["nourriture"] < 0.0
	if famine:
		c["nourriture"] = 0.0
		if not c["en_famine"]:
			c["en_famine"] = true
			w.journal(1, cid, "La famine frappe %s." % c["nom"])
			w.Societe.demander_aide(w, c)
		retirer(w, c, _arrondi(w, pop * 0.015))
	elif c["en_famine"]:
		c["en_famine"] = false
	# --- Naissances et décès ---------------------------------------------
	var naiss := pop * 0.036 / 12.0 * (0.4 if famine else 1.0) * (1.0 + maxf(0.0, (50.0 - pop) / 50.0))
	ajouter(w, c, _arrondi(w, naiss))
	retirer(w, c, _arrondi(w, pop * 0.02 / 12.0))
	pop = c["pop"]
	if pop <= 0:
		w.journal(2, cid, "%s est abandonnée : il n'y reste plus personne." % c["nom"])
		return
	# --- Cultes ------------------------------------------------------------
	_cultes(w, c)
	# --- Idéaux, légitimité, révolutions ---------------------------------------
	var ideaux: Array = c["ideaux"]
	var guerres: int = c["guerres"].size()
	if famine or guerres > 0 or c["legitimite"] < 0.35:
		var dep := minf(float(ideaux[c["regime"]]), 0.03)
		ideaux[c["regime"]] = float(ideaux[c["regime"]]) - dep
		var autre: int = (int(c["regime"]) + 1 + rng.randi() % 4) % 5
		ideaux[autre] = float(ideaux[autre]) + dep
	var cible: float = 0.42 + 0.4 * float(ideaux[c["regime"]]) - (0.35 if famine else 0.0) - 0.05 * guerres + rng.randf_range(-0.05, 0.05)
	c["legitimite"] = clampf(lerpf(c["legitimite"], cible, 0.4), 0.0, 1.0)
	if c["legitimite"] < 0.22 and rng.randf() < 0.2:
		var meilleur := 0
		for k in 5:
			if float(ideaux[k]) > float(ideaux[meilleur]):
				meilleur = k
		var ancien: String = c["chef_nom"]
		_nouveau_chef(w, c, rng)
		if meilleur != c["regime"]:
			c["regime"] = meilleur
			w.journal(2, cid, "Révolution à %s : %s est chassé, place à %s. %s prend la tête du village." % [
				c["nom"], ancien, w.REGIMES_ART[meilleur], c["chef_nom"]])
		else:
			w.journal(1, cid, "Révolte à %s : %s est chassé, %s le remplace." % [c["nom"], ancien, c["chef_nom"]])
		c["legitimite"] = 0.55
	elif rng.randf() < 0.006:
		var ancien: String = c["chef_nom"]
		_nouveau_chef(w, c, rng)
		w.journal(0, cid, "À %s, %s succède à %s, mort de vieillesse." % [c["nom"], c["chef_nom"], ancien])


static func _nouveau_chef(w, c: Dictionary, rng: RandomNumberGenerator) -> void:
	c["chef_nom"] = Names.nom(rng, w.peuples[c["peuple"]]["syl"])
	c["chef_perso"] = {"agr": rng.randf() * 0.9, "amb": rng.randf(), "pie": rng.randf()}


static func _cultes(w, c: Dictionary) -> void:
	var rng: RandomNumberGenerator = w.rng
	var rels: Dictionary = c["religions"]
	var maj: int = c["religion_maj"]
	var pr: Dictionary = w.religions[maj]["preceptes"]
	# Assimilation lente des minorités, ou persécution si le culte majoritaire est hostile
	for r in rels.keys():
		if r == maj or int(rels[r]) <= 0:
			continue
		var n: int = rels[r]
		if pr["etrangers"] == "hostile":
			var partent := _arrondi(w, n * 0.03)
			if partent > 0:
				rels[r] = n - partent
				c["pop"] = int(c["pop"]) - partent
				_accueillir_refugies(w, c, r, partent)
		elif pr["conversion"] != "fermée" or rng.randf() < 0.3:
			var conv := _arrondi(w, n * 0.006)
			rels[r] = n - conv
			rels[maj] = int(rels.get(maj, 0)) + conv
	# Missionnaires venus des voisins prosélytes
	for o in w.communautes:
		var j: int = o["id"]
		if j == c["id"] or int(o["pop"]) <= 0 or c["guerres"].has(j) or o["religion_maj"] == maj:
			continue
		if (o["pos"] as Vector2).distance_to(c["pos"]) > 320.0:
			continue
		if w.religions[o["religion_maj"]]["preceptes"]["conversion"] != "prosélyte" or rng.randf() > 0.06:
			continue
		var conv := rng.randi_range(1, 3)
		if pr["conversion"] == "fermée":
			conv = 0 if rng.randf() < 0.7 else 1
		conv = mini(conv, int(rels.get(maj, 0)))
		rels[maj] = int(rels.get(maj, 0)) - conv
		rels[o["religion_maj"]] = int(rels.get(o["religion_maj"], 0)) + conv
	# Schisme (rare)
	if rng.randf() < 0.0015 and int(rels.get(maj, 0)) > 20:
		var prophete := Names.nom(rng, w.peuples[c["peuple"]]["syl"])
		var nouv: Dictionary = pr.duplicate()
		var cles: Array = w.PRECEPTES.keys()
		var cle: String = cles[rng.randi() % cles.size()]
		var opts: Array = w.PRECEPTES[cle]
		nouv[cle] = opts[rng.randi() % opts.size()]
		var nr: int = w.nouvelle_religion(w.religions[maj]["deite"], nouv, maj, "Voie " + w.de_nom(prophete))
		var suivent := roundi(int(rels[maj]) * rng.randf_range(0.15, 0.45))
		rels[maj] = int(rels[maj]) - suivent
		rels[nr] = suivent
		w.journal(2, c["id"], "Schisme à %s : le prophète %s rompt avec %s et fonde %s (%d fidèles)." % [
			c["nom"], prophete, w.religions[maj]["le"], w.religions[nr]["le"], suivent])
	# Majorité
	var best := maj
	for r in rels:
		if int(rels[r]) > int(rels.get(best, 0)):
			best = r
	if best != maj:
		w.journal(1, c["id"], "À %s, les fidèles %s sont désormais plus nombreux que ceux %s." % [c["nom"], w.religions[best]["du"], w.religions[maj]["du"]])
	c["religion_maj"] = best
	for r in rels.keys():
		if int(rels[r]) <= 0:
			rels.erase(r)


static func _accueillir_refugies(w, c: Dictionary, r: int, n: int) -> void:
	## Les persécutés partent vers le village le plus proche où leur foi domine.
	var dest := -1
	var bd := INF
	for o in w.communautes:
		if o["id"] == c["id"] or int(o["pop"]) <= 0 or o["religion_maj"] != r:
			continue
		var d: float = (o["pos"] as Vector2).distance_to(c["pos"])
		if d < bd:
			bd = d
			dest = o["id"]
	if dest < 0:
		return
	var o: Dictionary = w.communautes[dest]
	if o["detail"]:
		peupler(w, w.rng, o, n, {r: 1})
		w._sale = true
	else:
		ajouter(w, o, n, r)
	if n >= 3:
		w.journal(1, c["id"], "Persécutés à %s, %d fidèles %s se réfugient à %s." % [c["nom"], n, w.religions[r]["du"], o["nom"]], [dest])
