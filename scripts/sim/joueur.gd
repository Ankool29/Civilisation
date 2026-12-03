extends RefCounted
## Le Voyageur : le joueur, un étranger qui va de communauté en communauté.
##
## Il parle aux habitants avec des « intentions » calculées selon la situation.
## Chaque intention a des effets réels sur la simulation : avis des habitants,
## réputation du Voyageur, croyances (rumeurs), justice du chef...

const W := preload("res://scripts/sim/world.gd")
const Dlg := preload("res://scripts/sim/dialogue.gd")

const COUT_CADEAU := 5.0
const COUT_POT_DE_VIN := 15.0
const ACCUEIL_ETRANGER := {"accueillant": 0.0, "méfiant": 12.0, "hostile": 28.0}


# ======================================================================
# État du Voyageur
# ======================================================================

static func avis(w, pid: int) -> float:
	## Avis sur le Voyageur : personnel + réputation dans la communauté.
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	return clampf(w.p_avis[pid] + float(c["reputation"]) * 0.5, -100.0, 100.0)


static func accueil(w, pid: int) -> float:
	## Disposition à se confier à un étranger.
	var pr: Dictionary = w.religion_de(pid)["preceptes"]
	return avis(w, pid) + (w.perso(pid, W.SOC) - 0.5) * 30.0 - ACCUEIL_ETRANGER[pr["etrangers"]]


static func changer_avis(w, pid: int, d: float) -> void:
	w.p_avis[pid] = clampf(w.p_avis[pid] + d, -100.0, 100.0)


static func changer_reputation(w, c: int, d: float) -> void:
	var com: Dictionary = w.communautes[c]
	com["reputation"] = clampf(float(com["reputation"]) + d, -100.0, 100.0)


static func en_route(w) -> bool:
	return w.j_destination >= 0


static func situation(w) -> String:
	if w.j_dehors:
		return "Sur les routes"
	if en_route(w):
		return "En route vers %s (%d j)" % [w.communautes[w.j_destination]["nom"], maxi(0, w.j_arrivee - w.jour)]
	if w.jour < w.j_occupe:
		return "Au travail à %s (%d j)" % [w.communautes[w.j_comm]["nom"], w.j_occupe - w.jour]
	return "Tu es à %s" % w.communautes[w.j_comm]["nom"]


static func jours_de_voyage(w, dest: int) -> int:
	var a: Vector2 = w.communautes[w.j_comm]["pos"]
	var b: Vector2 = w.communautes[dest]["pos"]
	return maxi(3, roundi(a.distance_to(b) / 1000.0 * 40.0))


static func peut_voyager(w, dest: int) -> String:
	## "" si possible, sinon la raison.
	if en_route(w):
		return "Tu es déjà en route."
	if dest == w.j_comm:
		return "Tu es déjà ici."
	if w.jour < int(w.communautes[dest]["bannit_voyageur"]):
		return "%s t'a banni jusqu'en %s." % [w.communautes[dest]["nom"], w.date_texte(w.communautes[dest]["bannit_voyageur"])]
	return ""


static func voyager(w, dest: int) -> void:
	if peut_voyager(w, dest) != "":
		return
	w.j_destination = dest
	w.j_depart = w.jour
	w.j_arrivee = w.jour + jours_de_voyage(w, dest)
	w.j_occupe = 0
	w.noter("Départ de %s vers %s." % [w.communautes[w.j_comm]["nom"], w.communautes[dest]["nom"]])
	w.Agregat.maj_niveaux(w)


static func travailler(w) -> String:
	if en_route(w) or w.jour < w.j_occupe:
		return "Tu es déjà occupé."
	var c: Dictionary = w.communautes[w.j_comm]
	var gain := 5.0 + 4.0 * clampf(float(c["reputation"]) / 50.0 + 0.5, 0.0, 1.5)
	w.j_occupe = w.jour + 5
	w.j_bourse += gain
	c["nourriture"] += 20.0
	changer_reputation(w, c["id"], 3.0)
	w.noter("Cinq jours de travail aux champs de %s : %d pièces." % [c["nom"], roundi(gain)])
	return ""


static func peut_parler(w, pid: int) -> String:
	if not w.vivant(pid):
		return "%s n'est plus de ce monde." % w.nom(pid)
	if en_route(w):
		return "Tu es en route vers %s." % w.communautes[w.j_destination]["nom"]
	if w.j_dehors:
		return "Tu es sur les routes, loin de %s." % w.communautes[w.p_comm[pid]]["nom"]
	if w.p_comm[pid] != w.j_comm:
		return "%s vit à %s ; tu es à %s." % [w.nom(pid), w.communautes[w.p_comm[pid]]["nom"], w.communautes[w.j_comm]["nom"]]
	if w.jour < w.j_occupe:
		return "Tu travailles aux champs encore %d jours." % (w.j_occupe - w.jour)
	return ""


# ======================================================================
# Intentions proposées
# ======================================================================

static func intentions(w, pid: int) -> Array:
	var l: Array = [{"id": "bavarder", "texte": "Bavarder"}]
	if w.age(pid) < 12:
		return l
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	l.append({"id": "rumeurs", "texte": "Que dit-on ici ?"})
	if c["chef"] == pid:
		l.append({"id": "chef", "texte": "Comment gouvernes-tu ?"})
	elif w.vivant(c["chef"]):
		l.append({"id": "chef", "texte": "Que penses-tu %s ?" % W.de_nom(w.nom(c["chef"]))})
	# Un troisième sujet selon ce qui compte le plus pour lui en ce moment
	var recent := _souvenir_recent(w, pid)
	if not c["guerres"].is_empty():
		var j: int = c["guerres"].keys()[0]
		l.append({"id": "guerre", "texte": "Et la guerre contre %s ?" % w.communautes[j]["nom"]})
	elif not recent.is_empty():
		l.append({"id": "vecu", "texte": "Que t'est-il arrivé ?"})
	else:
		l.append({"id": "foi", "texte": "Parle-moi de ta foi"})
	l.append({"id": "cadeau", "texte": "Offrir un cadeau (%d pièces)" % COUT_CADEAU})
	l.append({"id": "soudoyer", "texte": "Soudoyer (%d pièces)" % COUT_POT_DE_VIN})
	l.append({"id": "menacer", "texte": "Menacer"})
	l.append({"id": "rumeur", "texte": "Glisser une rumeur…", "cible": true})
	if c["chef"] == pid:
		l.append({"id": "denoncer", "texte": "Dénoncer quelqu'un…", "cible": true})
	return l


static func _souvenir_recent(w, pid: int) -> Dictionary:
	var sv: Array = w.p_souvenirs[pid]
	for i in range(sv.size() - 1, -1, -1):
		var s: Dictionary = sv[i]
		if w.jour - int(s["jour"]) < 180 and s["k"] != "complot" and s["k"] != "ancetre":
			return s
	return {}


# ======================================================================
# Exécution d'une intention
# Retourne {"joueur": ta réplique, "pnj": sa réponse, "effet": texte court}
# ======================================================================

static func agir(w, pid: int, id: String, rng: RandomNumberGenerator, cible := -1, crime := "") -> Dictionary:
	var r := {"joueur": "", "pnj": "", "effet": ""}
	var raison := peut_parler(w, pid)
	if raison != "":
		r["effet"] = raison
		return r
	var acc := accueil(w, pid)
	var avant := avis(w, pid)
	match id:
		"bavarder":
			r["joueur"] = "Bonjour, je suis de passage."
			r["pnj"] = Dlg.parler(w, pid, rng)
			changer_avis(w, pid, 2.0 * w.perso(pid, W.SOC))
		"rumeurs":
			r["joueur"] = "Que dit-on ici ?"
			_rumeurs(w, pid, acc, r, rng)
		"chef":
			_chef(w, pid, acc, r, rng)
		"guerre":
			_guerre(w, pid, acc, r, rng)
		"vecu":
			r["joueur"] = "Que t'est-il arrivé ?"
			if acc < -15:
				r["pnj"] = "Ça ne te regarde pas."
			else:
				r["pnj"] = Dlg.souvenir_parle(w, pid, _souvenir_recent(w, pid), rng, w.religion_de(pid)["deite"])
				changer_avis(w, pid, 3.0)
		"foi":
			_foi(w, pid, acc, r, rng)
		"cadeau":
			_cadeau(w, pid, r)
		"soudoyer":
			_soudoyer(w, pid, acc, r, rng)
		"menacer":
			_menacer(w, pid, r, rng)
		"rumeur":
			_rumeur(w, pid, acc, r, rng, cible, crime, false)
		"denoncer":
			_rumeur(w, pid, acc, r, rng, cible, crime, true)
	r["pnj"] = W.elider(r["pnj"])
	r["joueur"] = W.elider(r["joueur"])
	var d := avis(w, pid) - avant
	if absf(d) >= 1.0 and r["effet"] == "":
		r["effet"] = "Son avis sur toi : %+d" % roundi(d)
	return r


static func _refus(acc: float, rng: RandomNumberGenerator) -> String:
	if acc < -40:
		return Dlg._choix(rng, ["Passe ton chemin, étranger.", "Je ne parle pas aux gens comme toi."])
	return Dlg._choix(rng, ["Je n'ai rien à dire à un étranger.", "Hm. Demande à quelqu'un d'autre."])


static func _rumeurs(w, pid: int, acc: float, r: Dictionary, rng: RandomNumberGenerator) -> void:
	if acc < -10:
		r["pnj"] = _refus(acc, rng)
		changer_avis(w, pid, -1.0)
		return
	var crs: Array = w.p_croyances[pid].duplicate()
	crs.reverse()
	var dits: Array = []
	for cr in crs:
		if not w.vivant(cr["sur"]) or dits.size() >= 2:
			continue
		dits.append(cr)
	if dits.is_empty():
		r["pnj"] = "Rien de spécial. Les gens parlent de la pluie et des récoltes."
		return
	var phrases: Array = []
	for cr in dits:
		var t := _phrase_rumeur(w, pid, cr)
		var source := ""
		if int(cr["de"]) != pid and w.vivant(cr["de"]):
			source = " C'est %s qui me l'a dit." % w.nom(cr["de"])
		phrases.append(t + source)
		var note := "%s accuse %s de %s" % [w.nom(pid), w.nom(cr["sur"]), W.CRIMES[cr["k"]]]
		if int(cr["de"]) == pid:
			note += " (de sa propre initiative)"
		elif int(cr["de"]) == W.VOYAGEUR:
			note += " (c'est toi qui le lui as dit)"
		elif int(cr["de"]) >= 0:
			note += " (rumeur venue de %s)" % w.nom(cr["de"])
		w.noter(note + ".")
	r["pnj"] = " ".join(phrases)
	changer_avis(w, pid, 1.0)


static func _phrase_rumeur(w, pid: int, cr: Dictionary) -> String:
	var sur: String = w.nom(cr["sur"])
	match cr["k"]:
		"vol":
			return "On dit que %s vole chez ses voisins." % sur
		"heresie":
			return "%s est un%s hérétique." % [sur, w.e(cr["sur"])]
		"complot":
			return "%s complote contre %s." % [sur, w.nom(w.communautes[w.p_comm[pid]]["chef"])]
		"meurtre":
			return "%s a du sang sur les mains." % sur
	return ""


static func _complices(w, pid: int) -> Array:
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	var l: Array = []
	for q in c["conspirateurs"]:
		if q != pid and w.vivant(q):
			l.append(q)
	return l


static func _noms(w, ids: Array) -> String:
	var n: Array = []
	for q in ids:
		n.append(w.nom(q))
	return ", ".join(n)


static func _chef(w, pid: int, acc: float, r: Dictionary, rng: RandomNumberGenerator) -> void:
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	var chef: int = c["chef"]
	if chef == pid:
		r["joueur"] = "Comment gouvernes-tu ?"
		var t := "Je dirige %s selon %s." % [c["nom"], W.REGIMES_ART[c["regime"]]]
		if c["legitimite"] < 0.35:
			t += " Mais je sens des murmures dans mon dos. Si tu apprends quelque chose, viens me le dire."
		else:
			t += " Les gens sont satisfaits, je crois."
		var suspects: Array = []
		for cr in w.p_croyances[pid]:
			if cr["k"] == "complot" and w.vivant(cr["sur"]):
				suspects.append(cr["sur"])
		if not suspects.is_empty() and acc > 0:
			t += " Je garde un œil sur %s." % _noms(w, suspects)
			w.noter("%s (chef de %s) soupçonne %s de complot." % [w.nom(pid), c["nom"], _noms(w, suspects)])
		r["pnj"] = t
		return
	r["joueur"] = "Que penses-tu %s ?" % W.de_nom(w.nom(chef))
	if acc < -10:
		r["pnj"] = _refus(acc, rng)
		return
	var op: float = w.opinion(pid, chef)
	var nc: String = w.nom(chef)
	if c["conspirateurs"].has(pid):
		if acc > 40:
			var compl := _complices(w, pid)
			r["pnj"] = "Entre nous ? %s a fait son temps. Nous sommes quelques-uns à préparer la suite%s." % [
				nc, (" : " + _noms(w, compl)) if not compl.is_empty() else ""]
			w.noter("COMPLOT à %s contre %s : %s%s." % [c["nom"], nc, w.nom(pid), (", " + _noms(w, compl)) if not compl.is_empty() else ""])
		else:
			r["pnj"] = "Je n'en pense rien que je puisse dire à voix haute."
			w.noter("%s semble cacher quelque chose au sujet de %s." % [w.nom(pid), nc])
	elif op > 30:
		r["pnj"] = "%s nous guide avec sagesse. Je le suivrais n'importe où." % nc
	elif op < -30:
		r["pnj"] = "%s ? Il ne mérite pas sa place. Mais je ne t'ai rien dit." % nc
		w.noter("%s déteste %s." % [w.nom(pid), nc])
	else:
		r["pnj"] = "%s ? Un chef comme un autre." % nc
	var ideal: int = w.p_culture[pid * W.N_TRAITS + W.TRAIT_POLITIQUE]
	if ideal != c["regime"]:
		r["pnj"] += " Ce qu'il nous faudrait, c'est %s." % W.REGIMES_ART[ideal]
	changer_avis(w, pid, 1.0)


static func _guerre(w, pid: int, acc: float, r: Dictionary, rng: RandomNumberGenerator) -> void:
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	var j: int = c["guerres"].keys()[0]
	var en: String = w.communautes[j]["nom"]
	r["joueur"] = "Et la guerre contre %s ?" % en
	if acc < -25:
		r["pnj"] = "Tu poses beaucoup de questions. Tu ne serais pas un espion de %s ?" % en
		changer_avis(w, pid, -5.0)
		return
	var perte := ""
	for sv in w.p_souvenirs[pid]:
		if sv["k"] == "deuil" and int(sv.get("par_comm", -1)) == j:
			perte = " Ils ont tué %s. Je ne pardonnerai jamais." % w.nom(sv["qui"])
	var fatigue: int = c["fatigue"].get(j, 0)
	var t := "Ceux de %s nous saignent depuis des mois." % en if fatigue > 3 else "Ceux de %s l'ont bien cherché." % en
	if fatigue > 4 and perte == "":
		t += " Je voudrais juste que ça s'arrête."
	r["pnj"] = t + perte
	changer_avis(w, pid, 1.0)


static func _foi(w, pid: int, acc: float, r: Dictionary, rng: RandomNumberGenerator) -> void:
	var rel: Dictionary = w.religion_de(pid)
	var pr: Dictionary = rel["preceptes"]
	r["joueur"] = "Parle-moi de ta foi."
	var deite: String = rel["deite"]
	var t := "Je sers %s, comme le veut %s." % [deite, rel["le"]]
	if w.perso(pid, W.PIE) < 0.3:
		t = "Je reste fidèle %s, comme mes parents, mais je ne suis pas très pratiquant%s." % [rel["au"], w.e(pid)]
	else:
		if pr["piete"] == "exigeante":
			t += " Nous prions chaque jour, sans faute."
		if pr["tabou"] != "rien":
			t += " Nous ne touchons jamais %s." % W.a_article(pr["tabou"])
		match pr["etrangers"]:
			"hostile":
				t += " Ceux qui suivent d'autres cultes sont dans l'erreur, et l'erreur se paie."
			"méfiant":
				t += " Les autres cultes ? Je m'en méfie."
			_:
				t += " Chacun prie qui il veut."
		if pr["conversion"] == "prosélyte" and acc > 0:
			t += " Tu devrais te joindre à nous, voyageur."
		if pr["violence"] == "guerrière":
			t += " Et s'il faut prendre les armes pour notre foi, nous le ferons."
	r["pnj"] = t
	changer_avis(w, pid, 3.0 * w.perso(pid, W.PIE))


static func _cadeau(w, pid: int, r: Dictionary) -> void:
	r["joueur"] = "Tiens, c'est pour toi."
	if w.j_bourse < COUT_CADEAU:
		r["joueur"] = ""
		r["effet"] = "Ta bourse est trop légère."
		return
	w.j_bourse -= COUT_CADEAU
	var gain := 10.0 + 10.0 * (1.0 - minf(1.0, w.p_richesse[pid] / 10.0))
	changer_avis(w, pid, gain)
	w.p_richesse[pid] += COUT_CADEAU * 0.5
	r["pnj"] = "Oh… merci, voyageur. Tu es le bienvenu ici." if gain > 15 else "Merci. C'est gentil."


static func _secret(w, pid: int) -> String:
	## Ce qu'un habitant lâche quand on le paie ou qu'on le fait plier.
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	if c["conspirateurs"].has(pid):
		var compl := _complices(w, pid)
		w.noter("COMPLOT à %s contre %s : %s%s (aveu)." % [c["nom"], w.nom(c["chef"]), w.nom(pid), (", " + _noms(w, compl)) if not compl.is_empty() else ""])
		return "D'accord… Nous préparons la chute de %s.%s" % [w.nom(c["chef"]), (" Avec " + _noms(w, compl) + ".") if not compl.is_empty() else ""]
	for cr in w.p_croyances[pid]:
		if int(cr["origine"]) == pid and not cr["vrai"] and w.vivant(cr["sur"]):
			w.noter("%s avoue avoir inventé que %s : %s." % [w.nom(pid), w.nom(cr["sur"]), W.CRIMES[cr["k"]]])
			return "Bon… C'est moi qui ai lancé l'histoire sur %s. Je ne le supporte pas, voilà tout." % w.nom(cr["sur"])
	for cr in w.p_croyances[pid]:
		if cr["k"] == "complot" and w.vivant(cr["sur"]):
			w.noter("%s affirme que %s complote." % [w.nom(pid), w.nom(cr["sur"])])
			return "Je sais que %s complote. Je l'ai entendu de mes oreilles." % w.nom(cr["sur"])
	var pire := -1
	for q in w.p_opinion[pid]:
		if w.vivant(q) and w.p_opinion[pid][q] < -40 and (pire < 0 or w.p_opinion[pid][q] < w.p_opinion[pid][pire]):
			pire = q
	if pire >= 0:
		w.noter("%s hait %s." % [w.nom(pid), w.nom(pire)])
		return "Je n'ai pas de grand secret. Mais si tu veux savoir, je hais %s, et je ne suis pas le seul." % w.nom(pire)
	return ""


static func _soudoyer(w, pid: int, acc: float, r: Dictionary, rng: RandomNumberGenerator) -> void:
	r["joueur"] = "Quelques pièces contre ce que tu sais ?"
	if w.j_bourse < COUT_POT_DE_VIN:
		r["joueur"] = ""
		r["effet"] = "Ta bourse est trop légère."
		return
	var pie: float = w.perso(pid, W.PIE)
	var p: float = clampf((1.0 - pie * 0.7) * (0.6 + 0.4 * (1.0 - minf(1.0, w.p_richesse[pid] / 15.0))) + acc / 200.0, 0.05, 0.95)
	if rng.randf() < p:
		w.j_bourse -= COUT_POT_DE_VIN
		var secret := _secret(w, pid)
		if secret == "":
			w.j_bourse += COUT_POT_DE_VIN
			r["pnj"] = "Garde tes pièces, je ne sais rien qui les vaille."
			return
		w.p_richesse[pid] += COUT_POT_DE_VIN
		changer_avis(w, pid, 3.0)
		r["pnj"] = secret
	else:
		changer_avis(w, pid, -20.0)
		var c: Dictionary = w.communautes[w.p_comm[pid]]
		if pie > 0.55:
			changer_reputation(w, c["id"], -6.0)
			r["pnj"] = "Garde ton argent sale ! Tout %s saura ce que tu es." % c["nom"]
			w.journal(1, c["id"], "%s refuse le pot-de-vin du Voyageur et le crie sur la place de %s." % [w.nom(pid), c["nom"]])
		else:
			r["pnj"] = "Non. Je ne mange pas de ce pain-là."


static func _menacer(w, pid: int, r: Dictionary, rng: RandomNumberGenerator) -> void:
	r["joueur"] = "Parle, ou tu le regretteras."
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	var agr: float = w.perso(pid, W.AGR)
	var p: float = (1.0 - agr) * 0.8 * (1.0 - 0.3 * w.perso(pid, W.AMB))
	if c["chef"] == pid:
		p *= 0.4
	changer_reputation(w, c["id"], -2.0)
	if rng.randf() < p:
		changer_avis(w, pid, -30.0)
		var secret := _secret(w, pid)
		r["pnj"] = "D'accord, d'accord ! " + (secret if secret != "" else "Je ne sais rien, je te le jure !")
		return
	changer_avis(w, pid, -40.0)
	if agr > 0.6 or c["chef"] == pid:
		w.j_bourse = maxf(0.0, w.j_bourse - 5.0)
		c["bannit_voyageur"] = w.jour + 180
		changer_reputation(w, c["id"], -10.0)
		r["pnj"] = "Tu oses ? Hors d'ici !"
		r["effet"] = "Tu es chassé de %s pour six mois." % c["nom"]
		w.journal(1, c["id"], "%s chasse le Voyageur de %s après ses menaces." % [w.nom(pid), c["nom"]])
		w.noter("Chassé de %s par %s." % [c["nom"], w.nom(pid)])
		# Il faut partir : vers le voisin le plus proche qui ne nous a pas banni.
		var dest := -1
		var bd := INF
		for o in w.communautes:
			if o["id"] == c["id"] or w.jour < int(o["bannit_voyageur"]) or w.population(o["id"]) == 0:
				continue
			var d: float = (o["pos"] as Vector2).distance_to(c["pos"])
			if d < bd:
				bd = d
				dest = o["id"]
		if dest >= 0:
			voyager(w, dest)
	else:
		r["pnj"] = "Tes menaces ne me font pas peur. Je n'ai rien à te dire."


static func crime_vrai(w, cible: int, crime: String, croyant: int) -> bool:
	match crime:
		"complot":
			return w.communautes[w.p_comm[cible]]["conspirateurs"].has(cible)
		"heresie":
			return w.p_religion[cible] != w.p_religion[croyant]
		"vol":
			for q in w.membres(w.p_comm[cible]):
				for cr in w.p_croyances[q]:
					if int(cr["sur"]) == cible and cr["k"] == "vol" and cr["vrai"]:
						return true
	return false


static func _rumeur(w, pid: int, acc: float, r: Dictionary, rng: RandomNumberGenerator, cible: int, crime: String, denonciation: bool) -> void:
	if cible < 0 or not w.vivant(cible) or cible == pid or not W.CRIMES.has(crime):
		r["effet"] = "Choisis une personne et une accusation."
		return
	var nc: String = w.nom(cible)
	var phrases := {"vol": "%s vole ses voisins", "complot": "%s complote contre le chef", "heresie": "%s insulte les dieux"}
	r["joueur"] = ("Je dois te prévenir : %s." if denonciation else "Tu savais que %s ?") % (phrases[crime] % nc)
	var vrai := crime_vrai(w, cible, crime, pid)
	if w.croit(pid, cible, crime):
		r["pnj"] = "Je le sais déjà."
		return
	var p: float = w.perso(pid, W.CRE) * (acc + 100.0) / 200.0 * 1.3 - maxf(0.0, w.opinion(pid, cible)) / 150.0
	if crime == "heresie" and w.p_religion[cible] == w.p_religion[pid]:
		p *= 0.4
	if vrai:
		p += 0.15
	if rng.randf() < p:
		w.ajouter_croyance(pid, cible, crime, vrai, W.VOYAGEUR, W.VOYAGEUR)
		changer_avis(w, pid, 2.0)
		if denonciation:
			r["pnj"] = "Je m'en doutais. Je vais m'occuper de %s." % nc
			w.noter("Tu as dénoncé %s à %s pour %s%s." % [nc, w.nom(pid), W.CRIMES[crime], "" if vrai else " (faussement)"])
		else:
			r["pnj"] = Dlg._choix(rng, ["Vraiment ? Je m'en doutais…", "Ça ne m'étonne pas de %s." % nc, "Je vais ouvrir l'œil."])
			w.noter("Tu as fait croire à %s que %s : %s%s." % [w.nom(pid), nc, W.CRIMES[crime], "" if vrai else " (mensonge)"])
		r["effet"] = "%s te croit." % w.nom(pid)
	else:
		changer_avis(w, pid, -12.0)
		if w.opinion(pid, cible) > 40:
			changer_avis(w, pid, -15.0)
			changer_avis(w, cible, -30.0)
			r["pnj"] = "Tu mens ! %s est quelqu'un de bien, et je vais lui répéter ce que tu racontes." % nc
		else:
			r["pnj"] = "Hm. Je n'en crois pas un mot."
		r["effet"] = "%s ne te croit pas." % w.nom(pid)
