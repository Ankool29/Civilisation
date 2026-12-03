extends RefCounted
## Interactions sociales entre villages et entre habitants :
## mariages lointains, fêtes et pèlerinages, émeutes, missionnaires,
## entraide pendant les famines, tributs de guerre, vendettas et rixes.
##
## Fonctions statiques qui agissent sur le monde `w` (world.gd).
## Pas de preload de world.gd ici (pour éviter une dépendance circulaire) :
## les constantes sont lues sur l'instance (w.JOURS_AN, w.AGR...).

const CHEF := 1
const PRETRE := 2
const MOIS_NOMS := ["du dégel", "des semailles", "des fleurs", "du soleil", "des moissons", "des fruits",
	"des vendanges", "des brumes", "des feuilles mortes", "du givre", "des longues nuits", "des loups"]


static func mensuel(w) -> void:
	var mois: int = posmod(w.jour, w.JOURS_AN) / w.JOURS_MOIS
	for c in w.communautes:
		if w.population(c["id"]) == 0:
			continue
		_tribut(w, c)
		if not c["detail"] or w.membres(c["id"]).is_empty():
			continue
		_fete(w, c, mois)
		_missionnaire(w, c)
	_vendettas(w)


# ======================================================================
# Mariages entre villages (lors du commerce)
# ======================================================================

static func union_lointaine(w, a: int, b: int) -> void:
	if w.p_comm[a] == w.p_comm[b] or w.p_conjoint[a] >= 0 or w.p_conjoint[b] >= 0:
		return
	if w.age(a) < 17 or w.age(b) < 17 or absi(w.age(a) - w.age(b)) > 15:
		return
	if w.opinion(a, b) < 10.0 or w.opinion(b, a) < 10.0 or w.similarite(a, b) < 0.6 or w.rng.randf() > 0.08:
		return
	if w.p_role[a] != 0 and w.p_role[b] != 0:
		return
	var ca: Dictionary = w.communautes[w.p_comm[a]]
	var cb: Dictionary = w.communautes[w.p_comm[b]]
	if ca["guerres"].has(cb["id"]):
		return
	if w.p_religion[a] != w.p_religion[b]:
		if w.religion_de(a)["preceptes"]["etrangers"] == "hostile" or w.religion_de(b)["preceptes"]["etrangers"] == "hostile":
			return
	# Celui qui n'a pas de rôle (et le moins riche) part vivre chez l'autre.
	var part := a
	if w.p_role[a] != 0 or (w.p_role[b] == 0 and w.p_richesse[b] < w.p_richesse[a]):
		part = b
	var reste := b if part == a else a
	var depart: Dictionary = w.communautes[w.p_comm[part]]
	var arrivee: Dictionary = w.communautes[w.p_comm[reste]]
	w.p_conjoint[a] = b
	w.p_conjoint[b] = a
	w.souvenir(a, "union", {"avec": b})
	w.souvenir(b, "union", {"avec": a})
	w.souvenir(part, "migration_mariage", {"de": depart["id"], "vers": arrivee["id"]})
	w._demenager(part, arrivee["id"])
	w.fixer_relation(depart["id"], arrivee["id"], w.relation(depart["id"], arrivee["id"]) + 6.0)
	for f in w.proches(part):
		if f != reste:
			w.changer_opinion(f, reste, 15.0)
	w.journal(1, arrivee["id"], "Mariage entre villages : %s, de %s, épouse %s et s'installe à %s." % [
		w.nom(part), depart["nom"], w.nom(reste), arrivee["nom"]], [depart["id"]])


# ======================================================================
# Fêtes religieuses, pèlerins et émeutes
# ======================================================================

static func mois_fete(w, r: int) -> int:
	return int(w.religions[r].get("fete", r * 5 % 12))


static func nom_fete(w, r: int) -> String:
	return "la fête %s %s" % [MOIS_NOMS[mois_fete(w, r)], w.de_article(w.religions[r]["deite"])]


static func _fete(w, c: Dictionary, mois: int) -> void:
	var r: int = c["religion_maj"]
	if mois_fete(w, r) != mois:
		return
	var m: Array = w.membres(c["id"])
	var fideles: Array = []
	var autres: Array = []
	for pid in m:
		if w.p_religion[pid] == r:
			fideles.append(pid)
		elif w.age(pid) >= 14:
			autres.append(pid)
	c["fete_jusqua"] = w.jour + 3  # les habitants se rassemblent (vue ASCII)
	for pid in fideles:
		w.p_humeur[pid] = minf(1.0, w.p_humeur[pid] + 0.2)
	# On danse et on boit ensemble : liens resserrés
	for k in mini(30, fideles.size()):
		var a: int = fideles[w.rng.randi() % fideles.size()]
		var b: int = fideles[w.rng.randi() % fideles.size()]
		if a != b:
			w.changer_opinion(a, b, 4.0)
			w.changer_opinion(b, a, 4.0)
	# Pèlerins des villages de même foi
	var venus: Array = []
	for o in w.communautes:
		var j: int = o["id"]
		if j == c["id"] or c["guerres"].has(j) or o["religion_maj"] != r:
			continue
		var mo: Array = w.membres(j)
		if mo.is_empty():
			continue
		var n: int = w.rng.randi_range(2, 4)
		for k in n:
			var p: int = mo[w.rng.randi() % mo.size()]
			if w.age(p) < 14:
				continue
			for t in 3:
				w._rencontre(p, fideles[w.rng.randi() % fideles.size()] if not fideles.is_empty() else m[0])
			union_lointaine(w, p, m[w.rng.randi() % m.size()])
		w.fixer_relation(c["id"], j, w.relation(c["id"], j) + 5.0)
		venus.append(o["nom"])
	var txt := "%s célèbre %s." % [c["nom"], nom_fete(w, r)]
	if not venus.is_empty():
		txt += " Des pèlerins de %s sont venus prier." % ", ".join(venus)
	# Tensions avec les minorités pendant la fête
	var pr: Dictionary = w.religions[r]["preceptes"]
	if pr["etrangers"] == "hostile" and autres.size() >= maxi(3, m.size() / 8) and w.rng.randf() < 0.15:
		txt += _emeute(w, c, fideles, autres)
		w.journal(2, c["id"], txt)
	else:
		w.journal(1 if not venus.is_empty() else 0, c["id"], txt)


static func _emeute(w, c: Dictionary, fideles: Array, autres: Array) -> String:
	## Des fidèles échauffés s'en prennent aux fidèles d'autres cultes.
	var meneur := -1
	for pid in fideles:
		if w.age(pid) >= 16 and (meneur < 0 or w.perso(pid, w.AGR) + w.perso(pid, w.PIE) > w.perso(meneur, w.AGR) + w.perso(meneur, w.PIE)):
			meneur = pid
	for pid in autres:
		for k in 3:
			if fideles.is_empty():
				break
			var f: int = fideles[w.rng.randi() % fideles.size()]
			w.changer_opinion(pid, f, -25.0)
		w.souvenir(pid, "emeute", {"comm": c["id"], "meneur": meneur})
		w.p_humeur[pid] = maxf(0.0, w.p_humeur[pid] - 0.3)
	var victime: int = autres[w.rng.randi() % autres.size()]
	var txt := " La fête tourne à l'émeute : les fidèles d'autres cultes sont pris à partie"
	if meneur >= 0 and w.perso(meneur, w.AGR) > 0.6 and w.rng.randf() < 0.35:
		txt += ", et %s est tué%s sous les coups de la foule menée par %s." % [w.nom(victime), w.e(victime), w.nom(meneur)]
		_temoins_meurtre(w, meneur, c["id"])
		w.mourir(victime, "lynché%s pendant %s" % [w.e(victime), nom_fete(w, c["religion_maj"])], -1, meneur)
	else:
		txt += " ; %s est roué%s de coups." % [w.nom(victime), w.e(victime)]
	return txt


# ======================================================================
# Missionnaires
# ======================================================================

static func _missionnaire(w, c: Dictionary) -> void:
	for pid in w.membres(c["id"]):
		if w.p_role[pid] != PRETRE or w.perso(pid, w.PIE) < 0.55:
			continue
		var pr: Dictionary = w.religion_de(pid)["preceptes"]
		if pr["conversion"] != "prosélyte" or w.rng.randf() > 0.04:
			continue
		# Vers un voisin en paix qui ne partage pas cette foi
		var cible := -1
		var bd := INF
		for o in w.communautes:
			var j: int = o["id"]
			if j == c["id"] or c["guerres"].has(j) or o["religion_maj"] == w.p_religion[pid] or w.membres(j).is_empty():
				continue
			var d: float = (o["pos"] as Vector2).distance_to(c["pos"]) * w.rng.randf_range(0.7, 1.3)
			if d < bd:
				bd = d
				cible = j
		if cible < 0:
			return
		var o: Dictionary = w.communautes[cible]
		var hote: Dictionary = w.religions[o["religion_maj"]]["preceptes"]
		var mo: Array = w.membres(cible)
		var convertis := 0
		for k in 6:
			var q: int = mo[w.rng.randi() % mo.size()]
			if w.p_religion[q] == w.p_religion[pid] or w.age(q) < 14:
				continue
			var resist := 0.3 if w.religion_de(q)["preceptes"]["conversion"] == "fermée" else 1.0
			var p: float = 0.1 * w.perso(q, w.CRE) * (1.0 - 0.6 * w.perso(q, w.PIE)) * resist
			if w.rng.randf() < p:
				w.convertir(q, w.p_religion[pid], pid)
				convertis += 1
			else:
				w.changer_opinion(q, pid, -6.0 if hote["etrangers"] == "hostile" else -1.0)
		var txt := "%s, %s %s, part prêcher à %s" % [w.nom(pid), "prêtresse" if w.p_femme[pid] == 1 else "prêtre", w.religion_de(pid)["du"], o["nom"]]
		if hote["etrangers"] == "hostile" and convertis == 0 and w.rng.randf() < (0.5 if hote["violence"] == "guerrière" else 0.2):
			var bourreau: int = mo[w.rng.randi() % mo.size()]
			txt += " : les fidèles %s %s lapident." % [w.religions[o["religion_maj"]]["du"], "la" if w.p_femme[pid] == 1 else "le"]
			_temoins_meurtre(w, bourreau, cible)
			w.mourir(pid, "lapidé%s à %s" % [w.e(pid), o["nom"]], cible, bourreau)
			c["rancunes"][cible] = float(c["rancunes"].get(cible, 0.0)) + 20.0
			w.fixer_relation(c["id"], cible, w.relation(c["id"], cible) - 15.0)
			w.journal(2, c["id"], txt, [cible])
		elif convertis > 0:
			w.journal(1, c["id"], txt + " et convertit %d habitant%s." % [convertis, "s" if convertis > 1 else ""], [cible])
		elif hote["etrangers"] == "hostile":
			w.journal(1, c["id"], txt + ", mais se fait chasser à coups de pierres.", [cible])
		return  # un missionnaire par village et par mois au plus


# ======================================================================
# Entraide pendant les famines (appelé par world._famine)
# ======================================================================

static func demander_aide(w, c: Dictionary) -> void:
	var n: int = w.population(c["id"])
	for o in w.communautes:
		var j: int = o["id"]
		if j == c["id"] or c["guerres"].has(j):
			continue
		var r: float = w.relation(c["id"], j)
		var no: int = w.population(j)
		if no == 0 or r < 25.0:
			continue
		var par_tete: float = o["nourriture"] / no
		if par_tete < 35.0:
			continue
		var chef: int = o["chef"]
		var genereux: bool = o["allies"].has(c["id"]) or o["religion_maj"] == c["religion_maj"] or r > 50.0
		var avare := 0.5
		if w.vivant(chef):
			avare = w.perso(chef, w.AMB) * 0.6 + w.perso(chef, w.AGR) * 0.4
		if genereux and w.rng.randf() > avare * 0.7:
			var don: float = minf(o["nourriture"] * 0.15, n * 30.0)
			o["nourriture"] -= don
			c["nourriture"] += don
			w.fixer_relation(c["id"], j, r + 12.0)
			c["rancunes"][j] = maxf(0.0, float(c["rancunes"].get(j, 0.0)) - 10.0)
			w.journal(1, j, "Entraide : %s envoie %d jours de vivres à %s, frappé par la famine." % [o["nom"], roundi(don / maxi(1, n)), c["nom"]], [c["id"]])
		else:
			c["rancunes"][j] = float(c["rancunes"].get(j, 0.0)) + 8.0
			w.fixer_relation(c["id"], j, r - 8.0)
			w.journal(1, j, "%s refuse d'ouvrir ses greniers à %s affamé. On s'en souviendra." % [o["nom"], c["nom"]], [c["id"]])


# ======================================================================
# Tributs de guerre (appelé par world.faire_la_paix)
# ======================================================================

static func imposer_tribut(w, i: int, j: int) -> String:
	var a: Dictionary = w.communautes[i]
	var b: Dictionary = w.communautes[j]
	var va: int = a.get("victoires", {}).get(j, 0)
	var vb: int = b.get("victoires", {}).get(i, 0)
	a.get("victoires", {}).erase(j)
	b.get("victoires", {}).erase(i)
	if absi(va - vb) < 2:
		return ""
	var gagnant: Dictionary = a if va > vb else b
	var perdant: Dictionary = b if va > vb else a
	if not perdant.has("tribut"):
		perdant["tribut"] = {}
	perdant["tribut"][gagnant["id"]] = w.jour + 2 * w.JOURS_AN
	return " Vaincu, %s devra payer tribut à %s pendant deux ans." % [perdant["nom"], gagnant["nom"]]


static func _tribut(w, c: Dictionary) -> void:
	var tr: Dictionary = c.get("tribut", {})
	for j in tr.keys():
		var g: Dictionary = w.communautes[j]
		if w.jour >= int(tr[j]) or w.population(j) == 0:
			tr.erase(j)
			w.journal(1, c["id"], "%s a fini de payer son tribut à %s." % [c["nom"], g["nom"]], [j])
			continue
		# Refus de payer : la guerre reprend
		var chef: int = c["chef"]
		var fierte: float = w.perso(chef, w.AGR) if w.vivant(chef) else 0.3
		if w.relation(c["id"], j) < -50.0 and w.rng.randf() < 0.05 * fierte:
			tr.erase(j)
			c["treve"].erase(j)
			g["treve"].erase(c["id"])
			w.journal(2, c["id"], "%s refuse de payer le tribut. %s prend les armes pour se faire payer." % [c["nom"], g["nom"]], [j])
			w.declarer_guerre(j, c["id"], false)
			continue
		var part: float = c["nourriture"] * 0.04
		c["nourriture"] -= part
		g["nourriture"] += part
		c["rancunes"][j] = float(c["rancunes"].get(j, 0.0)) + 1.5
		c["legitimite"] = maxf(0.0, c["legitimite"] - 0.02)


# ======================================================================
# Rixes et meurtres
# ======================================================================

static func rixe(w, a: int, b: int) -> void:
	## Appelé lors d'une rencontre entre deux personnes qui se haïssent.
	if w.opinion(a, b) > -60.0 or w.perso(a, w.AGR) < 0.65 or w.age(a) < 16 or w.age(b) < 14:
		return
	if w.rng.randf() > 0.12:
		return
	w.changer_opinion(a, b, -10.0)
	w.changer_opinion(b, a, -20.0)
	w.souvenir(b, "rixe", {"qui": a})
	w.souvenir(a, "rixe", {"qui": b})
	var c: int = w.p_comm[a]
	if w.rng.randf() < 0.08 * w.perso(a, w.AGR):
		_temoins_meurtre(w, a, c)
		w.journal(2 if w.p_role[b] != 0 else 1, c, "Une dispute tourne mal à %s : %s tue %s." % [w.communautes[c]["nom"], w.nom(a), w.nom(b)])
		w.mourir(b, "tué%s dans une rixe par %s" % [w.e(b), w.nom(a)], -1, a)
	else:
		w.journal(0, c, "Rixe à %s : %s et %s en viennent aux mains." % [w.communautes[c]["nom"], w.nom(a), w.nom(b)])


static func _temoins_meurtre(w, tueur: int, comm: int) -> void:
	var m: Array = w.membres(comm)
	if m.is_empty():
		return
	for k in 4:
		var t: int = m[w.rng.randi() % m.size()]
		if t != tueur and w.rng.randf() < 0.7:
			w.ajouter_croyance(t, tueur, "meurtre", true, t, t)


static func _vendettas(w) -> void:
	## Ceux qui ont perdu un proche par la main de quelqu'un peuvent se venger.
	for pid in w.vivants():
		if w.perso(pid, w.AGR) < 0.6 or w.age(pid) < 16:
			continue
		for sv in w.p_souvenirs[pid]:
			if sv["k"] != "deuil" or w.jour - int(sv["jour"]) > 2 * w.JOURS_AN:
				continue
			var coupable: int = sv.get("par", -1)
			if not w.vivant(coupable) or w.p_comm[coupable] != w.p_comm[pid] or coupable == pid:
				continue
			if w.opinion(pid, coupable) > -50.0 or w.rng.randf() > 0.03 * w.perso(pid, w.AGR):
				continue
			var c: Dictionary = w.communautes[w.p_comm[pid]]
			var victime_chef: bool = c["chef"] == coupable
			_temoins_meurtre(w, pid, c["id"])
			w.journal(2 if victime_chef else 1, c["id"], "Vendetta à %s : %s tue %s pour venger %s." % [c["nom"], w.nom(pid), w.nom(coupable), w.nom(sv["qui"])])
			w.mourir(coupable, "assassiné%s par %s" % [w.e(coupable), w.nom(pid)], -1, pid)
			break
