extends RefCounted
## Dialogues par modèles de phrases (« grammaire contextuelle »).
##
## Une réplique assemble : une salutation (selon le culte), l'humeur du
## moment, puis un ou deux sujets tirés du vécu réel de l'habitant dans
## la simulation (deuils, rumeurs, avis sur le chef, guerre...).
## Plus tard, contexte() servira à préparer la demande envoyée à une IA.

const W := preload("res://scripts/sim/world.gd")

const CRIME_MOI := {"vol": "suis un voleur", "heresie": "insulte les dieux", "complot": "complote contre le chef", "meurtre": "ai du sang sur les mains"}


static func parler(w, pid: int, rng: RandomNumberGenerator) -> String:
	if w.age(pid) < 8:
		return _enfant(w, pid, rng)
	var morceaux: Array = []
	morceaux.append(_salutation(w, pid, rng))
	var h := _humeur(w, pid, rng)
	if h != "":
		morceaux.append(h)
	var sujets := _sujets(w, pid, rng)
	for k in mini(2, sujets.size()):
		var total := 0.0
		for s in sujets:
			total += s[0]
		var t := rng.randf() * total
		for i in sujets.size():
			t -= sujets[i][0]
			if t <= 0.0:
				morceaux.append(sujets[i][1])
				sujets.remove_at(i)
				break
	return " ".join(morceaux)


static func _v(deite: String, sing: String, plur: String) -> String:
	## Accord du verbe avec la divinité (« les Ancêtres veillent »).
	return plur if deite.begins_with("les ") else sing


static func _choix(rng: RandomNumberGenerator, liste: Array) -> String:
	return liste[rng.randi() % liste.size()]


static func _enfant(w, pid: int, rng: RandomNumberGenerator) -> String:
	return _choix(rng, ["Tu veux jouer avec moi ?", "Maman dit que je ne dois pas parler aux étrangers.",
		"J'ai vu un gros scarabée près du puits !", "Quand je serai grand%s, je serai chef !" % w.e(pid)])


static func _salutation(w, pid: int, rng: RandomNumberGenerator) -> String:
	var deite: String = w.religion_de(pid)["deite"]
	if w.p_humeur[pid] < 0.3:
		return _choix(rng, ["Hm. Qu'est-ce que tu veux ?", "Laisse-moi tranquille… Bon, parle.", "Encore toi ?"])
	return _choix(rng, ["Que %s %s sur toi." % [deite, _v(deite, "veille", "veillent")], "%s te %s, voyageur." % [W.majuscule(deite), _v(deite, "garde", "gardent")],
		"Salut à toi, au nom %s." % W.de_article(deite), "Bonjour à toi."])


static func _humeur(w, pid: int, rng: RandomNumberGenerator) -> String:
	if w.p_faim[pid] > 0.6:
		return _choix(rng, ["J'ai le ventre vide depuis des jours.", "La faim me ronge, je n'arrive plus à penser."])
	if w.p_humeur[pid] > 0.78:
		return _choix(rng, ["Les jours sont doux en ce moment.", "Je me sens bien, ces temps-ci."])
	if w.p_humeur[pid] < 0.3:
		return _choix(rng, ["Rien ne va, ces temps-ci.", "J'ai le cœur lourd."])
	return ""


static func _sujets(w, pid: int, rng: RandomNumberGenerator) -> Array:
	var s: Array = []
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	var deite: String = w.religion_de(pid)["deite"]
	# --- Souvenirs -----------------------------------------------------
	for sv in w.p_souvenirs[pid]:
		var anc: int = w.jour - int(sv["jour"])
		var poids := 3.0 if anc < 120 else (1.0 if anc < 720 else 0.3)
		var t := souvenir_parle(w, pid, sv, rng, deite)
		if t != "":
			s.append([poids, t])
	# --- Rumeurs ---------------------------------------------------------
	for cr in w.p_croyances[pid]:
		var sur: int = cr["sur"]
		if not w.vivant(sur):
			continue
		var poids := 2.0 if w.jour - int(cr["jour"]) < 90 else 1.0
		var t := ""
		var chef: String = w.nom(c["chef"])
		match cr["k"]:
			"vol":
				t = _choix(rng, ["On dit que %s vole chez ses voisins." % w.nom(sur), "Garde un œil sur ta bourse quand %s est dans le coin." % w.nom(sur)])
			"heresie":
				t = _choix(rng, ["%s insulte %s, tout le monde le sait." % [w.nom(sur), deite], "%s est un%s hérétique, ni plus ni moins." % [w.nom(sur), w.e(sur)]])
			"complot":
				t = _choix(rng, ["%s complote contre %s, j'en mettrais ma main au feu." % [w.nom(sur), chef], "J'ai entendu %s parler de renverser %s." % [w.nom(sur), chef]])
			"meurtre":
				t = "%s a du sang sur les mains." % w.nom(sur)
		if int(cr["de"]) != pid and w.vivant(cr["de"]) and rng.randf() < 0.5:
			t += " C'est %s qui me l'a dit." % w.nom(cr["de"])
		s.append([poids, t])
	# --- Le chef et le régime -------------------------------------------------
	var chef_id: int = c["chef"]
	if chef_id == pid:
		var t := "C'est à moi de veiller sur %s." % c["nom"]
		if c["legitimite"] < 0.35:
			t += " Mais j'entends les murmures dans mon dos."
		s.append([2.0, t])
	elif w.vivant(chef_id):
		var op: float = w.opinion(pid, chef_id)
		var nc: String = w.nom(chef_id)
		if op > 30:
			s.append([1.2, _choix(rng, ["%s nous guide avec sagesse." % nc, "Tant que %s nous mène, je dors tranquille." % nc])])
		elif op < -30:
			s.append([1.5, _choix(rng, ["%s ne mérite pas de nous diriger." % nc, "Un jour, %s paiera pour ses fautes." % nc])])
		else:
			s.append([0.5, "%s ? Un chef comme un autre." % nc])
	var ideal: int = w.p_culture[pid * W.N_TRAITS + W.TRAIT_POLITIQUE]
	if ideal != c["regime"] and w.age(pid) >= 16:
		s.append([0.9, "Ce qu'il nous faudrait, c'est %s, pas %s." % [W.REGIMES_ART[ideal], W.REGIMES_ART[c["regime"]]]])
	# --- Guerres, alliances, rancunes ------------------------------------------
	for j in c["guerres"]:
		var en: String = w.communautes[j]["nom"]
		s.append([2.0, _choix(rng, ["Tant que %s existera, nous n'aurons pas la paix." % en, "Cette guerre contre %s nous saigne." % en])])
	for j in c["allies"]:
		s.append([0.5, "Nos amis de %s ne nous lâcheront pas." % w.communautes[j]["nom"]])
	for j in c["rancunes"]:
		if float(c["rancunes"][j]) > 20.0 and not c["guerres"].has(j):
			s.append([0.7, "Ceux de %s nous ont fait du tort, autrefois. On n'oublie pas." % w.communautes[j]["nom"]])
	if c["en_famine"]:
		s.append([2.0, "Les greniers sont vides. Je ne sais pas comment nous passerons la saison."])
	# --- Religion ---------------------------------------------------------
	var pr: Dictionary = w.religion_de(pid)["preceptes"]
	var nb_autres := 0
	for r in c["religions"]:
		if r != w.p_religion[pid]:
			nb_autres += int(c["religions"][r])
	if pr["etrangers"] == "hostile" and nb_autres > 0:
		s.append([0.8 + w.perso(pid, W.PIE), "Les infidèles n'ont rien à faire parmi nous."])
	elif pr["etrangers"] == "accueillant":
		s.append([0.4, "Tous sont les bienvenus sous le regard %s." % W.de_article(deite)])
	if pr["tabou"] != "rien":
		s.append([0.3, "Jamais je ne toucherai %s : %s l'%s." % [W.a_article(pr["tabou"]), deite, _v(deite, "interdit", "interdisent")]])
	if w.p_role[pid] == W.Role.PRETRE:
		s.append([1.0, "Viens prier avec nous. %s %s ceux qui les cherchent." % [W.majuscule(deite), _v(deite, "écoute", "écoutent")] if deite.begins_with("les ") else "Viens prier avec nous. %s écoute ceux qui le cherchent." % W.majuscule(deite)])
	# --- Amis et ennemis --------------------------------------------------
	var ami := -1
	var ennemi := -1
	for q in w.p_opinion[pid]:
		if not w.vivant(q):
			continue
		var o: float = w.p_opinion[pid][q]
		if o > 60 and (ami < 0 or o > w.opinion(pid, ami)):
			ami = q
		if o < -50 and (ennemi < 0 or o < w.opinion(pid, ennemi)):
			ennemi = q
	if ami >= 0 and ami != w.p_conjoint[pid]:
		s.append([0.6, "%s est ce que j'ai de plus précieux ici." % w.nom(ami)])
	if ennemi >= 0:
		s.append([0.9, "Je ne supporte pas %s." % w.nom(ennemi)])
	if s.is_empty():
		s.append([1.0, "La vie suit son cours, à %s." % c["nom"]])
	return s


static func souvenir_parle(w, pid: int, sv: Dictionary, rng: RandomNumberGenerator, deite: String) -> String:
	match sv["k"]:
		"deuil":
			var qui: int = sv["qui"]
			if int(sv.get("par_comm", -1)) >= 0:
				return "Ceux de %s ont tué %s. Je ne pardonnerai jamais." % [w.communautes[sv["par_comm"]]["nom"], w.nom(qui)]
			return _choix(rng, ["%s nous a quittés. Que %s l'%s." % [w.nom(qui), deite, _v(deite, "accueille", "accueillent")], "Je pense encore à %s, chaque jour." % w.nom(qui)])
		"conversion":
			return "J'ai quitté %s pour %s. %s m'a ouvert les yeux." % [w.religions[sv["de"]]["le"], w.religions[sv["vers"]]["le"], w.nom(sv["par"])]
		"accuse":
			return "%s raconte partout que je %s. Des mensonges !" % [w.nom(sv["qui"]), CRIME_MOI[sv["crime"]]]
		"vole":
			if int(sv["par"]) >= 0:
				return "%s m'a volé. Je l'ai vu de mes yeux." % w.nom(sv["par"])
			return "On m'a volé, et je ne sais pas qui."
		"union":
			return "J'ai uni ma vie à %s." % w.nom(sv["avec"])
		"naissance":
			return "Mon enfant, %s, est venu au monde il y a peu." % w.nom(sv["qui"])
		"exil":
			var t := "On m'a chassé%s de %s." % [w.e(pid), w.communautes[sv["de"]]["nom"]]
			if sv["innocent"]:
				t += " Je n'avais rien fait !"
			return t
		"migration":
			return "La faim m'a poussé%s à quitter %s." % [w.e(pid), w.communautes[sv["de"]]["nom"]]
		"coup":
			if int(sv["meneur"]) == pid:
				return "J'ai pris le pouvoir, et je ne le rendrai pas."
			return "Depuis que %s a renversé %s, tout a changé." % [w.nom(sv["meneur"]), w.nom(sv["ancien"])]
		"revolte":
			return "Nous avons chassé %s. Le peuple a parlé." % w.nom(sv["ancien"])
		"complot":
			return "Certaines choses doivent changer ici, crois-moi. Je n'en dirai pas plus."
		"fondation":
			return "J'ai fondé %s. La vérité ne pouvait plus attendre." % w.religions[sv["religion"]]["le"]
		"ancetre":
			return "Le sang de %s coule dans mes veines. Mon aïeul %s." % [sv["nom"], sv["exploit"]]
	return ""


static func souvenir_texte(w, pid: int, sv: Dictionary) -> String:
	## Version neutre (à la 3e personne) pour la fiche de l'habitant.
	match sv["k"]:
		"deuil":
			return "a perdu %s (%s)" % [w.nom(sv["qui"]), sv["cause"]]
		"conversion":
			return "s'est converti%s %s (par %s)" % [w.e(pid), w.religions[sv["vers"]]["au"], w.nom(sv["par"])]
		"accuse":
			return "a appris que %s l'accuse de %s" % [w.nom(sv["qui"]), W.CRIMES[sv["crime"]]]
		"vole":
			return "a été volé%s%s" % [w.e(pid), (" par " + w.nom(sv["par"])) if int(sv["par"]) >= 0 else ""]
		"union":
			return "s'est uni%s à %s" % [w.e(pid), w.nom(sv["avec"])]
		"naissance":
			return "a eu un enfant : %s" % w.nom(sv["qui"])
		"exil":
			return "a été banni%s de %s (%s)%s" % [w.e(pid), w.communautes[sv["de"]]["nom"], sv["raison"], " — innocent%s" % w.e(pid) if sv["innocent"] else ""]
		"migration":
			return "a fui la famine de %s" % w.communautes[sv["de"]]["nom"]
		"coup":
			return "a vu %s renverser %s" % [w.nom(sv["meneur"]), w.nom(sv["ancien"])]
		"revolte":
			return "a pris part à la révolte contre %s" % w.nom(sv["ancien"])
		"complot":
			return "complote contre %s" % w.nom(sv.get("contre", -1))
		"fondation":
			return "a fondé %s" % w.religions[sv["religion"]]["le"]
		"ancetre":
			return "descend de %s, qui %s" % [sv["nom"], sv["exploit"]]
	return str(sv["k"])


static func contexte(w, pid: int) -> Dictionary:
	## Résumé structuré d'un habitant : servira à nourrir une IA de dialogue.
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	var souv: Array = []
	for sv in w.p_souvenirs[pid]:
		souv.append(souvenir_texte(w, pid, sv))
	var rum: Array = []
	for cr in w.p_croyances[pid]:
		rum.append("%s : %s" % [w.nom(cr["sur"]), W.CRIMES[cr["k"]]])
	var pers := {}
	for k in 5:
		pers[W.PERSO_NOMS[k]] = snappedf(w.perso(pid, k), 0.01)
	return {
		"nom": w.nom(pid), "age": w.age(pid), "role": W.ROLE_NOMS[w.p_role[pid]],
		"communaute": c["nom"], "regime": W.REGIMES[c["regime"]], "chef": w.nom(c["chef"]),
		"religion": w.religion_de(pid)["nom"], "preceptes": w.religion_de(pid)["preceptes"],
		"personnalite": pers, "humeur": snappedf(w.p_humeur[pid], 0.01), "faim": snappedf(w.p_faim[pid], 0.01),
		"souvenirs": souv, "rumeurs_crues": rum,
	}
