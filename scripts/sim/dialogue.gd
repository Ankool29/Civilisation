extends RefCounted
## Dialogues par modèles de phrases (« grammaire contextuelle »).
##
## Une réplique assemble :
##   salutation (selon le caractère et le culte)
##   + humeur du moment
##   + un ou deux sujets tirés de la vie réelle de l'habitant dans la simulation
##   + parfois un proverbe (du peuple ou du culte) et une phrase de clôture.
## Le caractère dominant (« voix ») colore toute la réplique.
## contexte() prépare les données pour une future IA de dialogue.

const W := preload("res://scripts/sim/world.gd")

const CRIME_MOI := {"vol": "je suis un voleur", "heresie": "j'insulte les dieux", "complot": "je complote contre le chef", "meurtre": "j'ai du sang sur les mains"}

# Proverbes selon la divinité ({d} = la divinité)
const PROVERBES_CULTE := {
	"le Soleil": ["Ce que le Soleil éclaire ne peut rester caché.", "Le jour finit toujours par revenir, même après la plus longue nuit."],
	"les Ancêtres": ["Les morts regardent ce que font les vivants.", "Un arbre sans racines tombe au premier vent."],
	"la Mère-Rivière": ["L'eau trouve toujours son chemin.", "On ne se baigne jamais deux fois dans la même colère."],
	"l'Un": ["Tout ce qui est divisé finit par se rassembler.", "Il n'y a qu'un chemin, mais mille façons de s'y perdre."],
	"les Esprits de la forêt": ["Qui coupe un arbre sans prière s'attire la nuit.", "La forêt entend tout, même ce qu'on ne dit pas."],
	"la Lune": ["Ce qui se cache le jour se révèle la nuit.", "La Lune change de visage, mais jamais de cœur."],
	"le Feu sacré": ["Le feu purifie ce que la parole a sali.", "Une braise suffit à embraser la plaine."],
	"la Montagne": ["La Montagne ne se presse pas, et pourtant elle est là depuis toujours.", "Qui grimpe trop vite redescend en roulant."],
	"les Étoiles": ["Les Étoiles ont tout écrit, il suffit de savoir lire.", "Même la plus petite étoile guide un voyageur perdu."],
	"la Terre": ["Ce que tu sèmes, la Terre te le rend.", "La Terre nourrit le juste comme le méchant, mais elle les reprend tous."],
}
const PROVERBES_COMMUNS := [
	"Langue trop longue raccourcit la vie.", "Le loup ne mange pas le loup, mais il mange le voisin.",
	"Qui prête sa hache revient avec un manche.", "Un voisin proche vaut mieux qu'un frère lointain.",
	"La rumeur va à cheval, la vérité à pied.", "Grenier plein, cœur léger.",
	"Celui qui creuse un piège y tombe le premier.", "On ne juge pas le puits à son seau.",
	"Le chef change, la pluie reste.", "Qui n'a rien n'a rien à perdre, mais tout à craindre.",
]
# Jurons propres à chaque peuple (selon ses sonorités)
const JURONS := [
	["Par la pierre !", "Kah !", "Que la grêle m'emporte !"],
	["Par les saules…", "Eli, eli…", "Douce pluie !"],
	["Ha ! Par mes aïeux !", "Zu !", "Que le vent m'emporte !"],
	["Par la hache !", "Brr !", "Mille corbeaux !"],
]


static func parler(w, pid: int, rng: RandomNumberGenerator) -> String:
	var a: int = w.age(pid)
	if a < 3:
		return _choix(rng, ["(Le bébé gazouille et te tend la main.)", "(Le bébé dort à poings fermés.)", "Areuh ! Ba-ba-ba…", "(Le bébé se met à pleurer en te voyant.)"])
	if a < 8:
		return _enfant(w, pid, rng)
	if a < 14:
		return _jeune(w, pid, rng)
	var morceaux: Array = []
	morceaux.append(_salutation(w, pid, rng))
	var h := _humeur(w, pid, rng)
	if h != "":
		morceaux.append(h)
	var sujets := _sujets(w, pid, rng)
	var n := 1 if voix(w, pid) == "timide" else (3 if voix(w, pid) == "bavard" and rng.randf() < 0.5 else 2)
	for k in mini(n, sujets.size()):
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
	if rng.randf() < 0.2:
		morceaux.append(proverbe(w, pid, rng))
	if rng.randf() < 0.35:
		morceaux.append(_cloture(w, pid, rng))
	return W.elider(" ".join(morceaux))


# ======================================================================
# Outils
# ======================================================================

static func _v(deite: String, sing: String, plur: String) -> String:
	## Accord du verbe avec la divinité (« les Ancêtres veillent »).
	return plur if deite.begins_with("les ") else sing


static func _choix(rng: RandomNumberGenerator, liste: Array) -> String:
	return liste[rng.randi() % liste.size()]


static func voix(w, pid: int) -> String:
	## Trait de caractère le plus marqué : il colore la façon de parler.
	var meilleur := "calme"
	var score := 0.62
	var traits := {"bavard": W.SOC, "devot": W.PIE, "ambitieux": W.AMB, "colerique": W.AGR, "naif": W.CRE}
	for k in traits:
		var v: float = w.perso(pid, traits[k])
		if v > score:
			score = v
			meilleur = k
	if meilleur == "calme" and w.perso(pid, W.SOC) < 0.3:
		return "timide"
	return meilleur


static func juron(w, pid: int, rng: RandomNumberGenerator) -> String:
	var ps: int = w.peuples[w.p_peuple[pid]]["syl"]
	return _choix(rng, JURONS[ps % JURONS.size()])


static func proverbe(w, pid: int, rng: RandomNumberGenerator) -> String:
	var deite: String = w.religion_de(pid)["deite"]
	if PROVERBES_CULTE.has(deite) and rng.randf() < 0.5:
		return "Comme on dit chez nous : « %s »" % _choix(rng, PROVERBES_CULTE[deite])
	return "%s le dit bien : « %s »" % [_choix(rng, ["Le vieux dicton", "Ma grand-mère", "Le proverbe"]), _choix(rng, PROVERBES_COMMUNS)]


# ======================================================================
# Morceaux de réplique
# ======================================================================

static func _enfant(w, pid: int, rng: RandomNumberGenerator) -> String:
	var l: Array = ["Tu veux jouer avec moi ?", "Maman dit que je ne dois pas parler aux étrangers.",
		"J'ai vu un gros scarabée près du puits !", "Quand je serai grand%s, je serai chef !" % w.e(pid),
		"Tu viens d'où ? C'est loin ? Il y a des monstres ?", "Je sais compter jusqu'à cent. Un, deux, trois…",
		"Chut ! On joue à cache-cache.", "Tu as des bonbons ?"]
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	if c["en_famine"]:
		l.append("J'ai faim… Tu as quelque chose à manger ?")
	if not c["guerres"].is_empty():
		l.append("Papa dit que les gens de %s sont méchants." % w.communautes[c["guerres"].keys()[0]]["nom"])
	return _choix(rng, l)


static func _jeune(w, pid: int, rng: RandomNumberGenerator) -> String:
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	var l: Array = ["Un jour, je partirai voir le monde, comme toi.", "Les adultes ne parlent que de récoltes. C'est d'un ennui…",
		"Tu as vu %s ? Il paraît que tu peux la traverser en trois jours." % (w.communautes[(c["id"] + 1) % w.communautes.size()]["nom"]),
		"Je m'entraîne au lancer de pierres. Je suis le meilleur du village !" if w.p_femme[pid] == 0 else "Je m'entraîne au lancer de pierres. Je suis la meilleure du village !"]
	for sv in w.p_souvenirs[pid]:
		if sv["k"] == "deuil" and w.jour - int(sv["jour"]) < 360:
			l.append("%s me manque…" % w.nom(sv["qui"]))
	if w.vivant(c["chef"]):
		l.append("%s me fait peur." % w.nom(c["chef"]) if w.perso(c["chef"], W.AGR) > 0.6 else "Quand je serai grand%s, je serai comme %s." % [w.e(pid), w.nom(c["chef"])])
	return _choix(rng, l)


static func _salutation(w, pid: int, rng: RandomNumberGenerator) -> String:
	var deite: String = w.religion_de(pid)["deite"]
	var avis: float = w.p_avis[pid] + float(w.communautes[w.p_comm[pid]]["reputation"]) * 0.5
	if avis < -40:
		return _choix(rng, ["Toi… Je sais ce que tu fais ici.", "Encore toi ? Tu as du culot.", "Va-t'en, étranger. On t'a assez vu."])
	if w.p_humeur[pid] < 0.3:
		return _choix(rng, ["Hm. Qu'est-ce que tu veux ?", "Laisse-moi tranquille… Bon, parle.", "Je n'ai pas le cœur à causer."])
	if avis > 40:
		return _choix(rng, ["Ah, mon ami voyageur ! Quelle joie !", "Te revoilà ! Assieds-toi donc.", "Mon ami ! Tu tombes bien."])
	match voix(w, pid):
		"bavard":
			return _choix(rng, ["Ah, un visage nouveau ! Viens, viens, assieds-toi.", "Bonjour, bonjour ! Tu as l'air d'avoir marché longtemps.", "Voyageur ! Raconte-moi tout, et je te raconterai le reste."])
		"devot":
			return _choix(rng, ["Que %s %s sur toi." % [deite, _v(deite, "veille", "veillent")], "%s te %s, voyageur." % [W.majuscule(deite), _v(deite, "garde", "gardent")], "Salut à toi, au nom %s." % W.de_article(deite)])
		"colerique":
			return _choix(rng, ["Quoi ?", "Qu'est-ce que tu me veux ?", "%s Encore un étranger." % juron(w, pid, rng)])
		"timide":
			return _choix(rng, ["Oh… Bonjour.", "Euh… Oui ?", "Je… Bonjour."])
		"ambitieux":
			return _choix(rng, ["Un voyageur ? Tu pourrais m'être utile.", "Bienvenue. Les gens qui voyagent savent des choses, non ?"])
		"naif":
			return _choix(rng, ["Oh, un voyageur ! C'est vrai que tu viens de très loin ?", "Bonjour ! Tu as des nouvelles d'ailleurs ?"])
	return _choix(rng, ["Bonjour à toi.", "Bien le bonjour, voyageur.", "Salut. Tu es de passage ?"])


static func _humeur(w, pid: int, rng: RandomNumberGenerator) -> String:
	if w.p_faim[pid] > 0.6:
		return _choix(rng, ["J'ai le ventre vide depuis des jours.", "La faim me ronge, je n'arrive plus à penser.", "Mes enfants pleurent de faim la nuit." if not w.enfants(pid).is_empty() else "Je n'ai pas mangé à ma faim depuis longtemps."])
	if w.p_humeur[pid] > 0.85 and rng.randf() < 0.5:
		return _choix(rng, ["Les jours sont doux en ce moment.", "Je me sens bien, ces temps-ci.", "La vie est belle, tu ne trouves pas ?"])
	if w.p_humeur[pid] < 0.3:
		return _choix(rng, ["Rien ne va, ces temps-ci.", "J'ai le cœur lourd.", "Tout va de travers…"])
	return ""


static func _cloture(w, pid: int, rng: RandomNumberGenerator) -> String:
	match voix(w, pid):
		"colerique":
			return _choix(rng, ["Maintenant, laisse-moi.", "Allez, ouste.", "C'est tout ? Bon."])
		"devot":
			return _choix(rng, ["Je dois aller prier.", "Que ta route soit bénie."])
		"bavard":
			return _choix(rng, ["Reviens me voir, j'aurai d'autres histoires !", "Ah, on pourrait parler des heures !"])
		"timide":
			return _choix(rng, ["Je… je dois y aller.", "Pardon, on m'attend."])
	return _choix(rng, ["Bon, le travail m'attend.", "Que ta route soit sûre.", "Prends soin de toi, voyageur.", "Les champs ne vont pas se labourer tout seuls."])


# ======================================================================
# Sujets possibles, chacun avec un poids
# ======================================================================

static func _sujets(w, pid: int, rng: RandomNumberGenerator) -> Array:
	var s: Array = []
	var c: Dictionary = w.communautes[w.p_comm[pid]]
	var deite: String = w.religion_de(pid)["deite"]
	var v := voix(w, pid)
	# --- Souvenirs -----------------------------------------------------
	for sv in w.p_souvenirs[pid]:
		var anc: int = w.jour - int(sv["jour"])
		var poids := 3.0 if anc < 120 else (1.0 if anc < 720 else 0.3)
		var t := souvenir_parle(w, pid, sv, rng, deite)
		if t != "":
			s.append([poids, t])
	# --- Rumeurs (deux au plus, pour ne pas monopoliser la conversation) ---
	var crs: Array = w.p_croyances[pid].duplicate()
	crs.shuffle()
	for cr in crs.slice(0, 2):
		var sur: int = cr["sur"]
		if not w.vivant(sur):
			continue
		var poids := 2.0 if w.jour - int(cr["jour"]) < 90 else 1.0
		if v == "naif" or v == "bavard":
			poids *= 1.5
		var ns: String = w.nom(sur)
		var chef: String = w.nom(c["chef"])
		var t := ""
		match cr["k"]:
			"vol":
				t = _choix(rng, ["On dit que %s vole chez ses voisins." % ns, "Garde un œil sur ta bourse quand %s est dans le coin." % ns, "Ma poule a disparu. Je parie que c'est encore %s." % ns])
			"heresie":
				t = _choix(rng, ["%s insulte %s, tout le monde le sait." % [ns, deite], "%s est un%s hérétique, ni plus ni moins." % [ns, w.e(sur)], "J'ai vu %s cracher devant l'autel." % ns])
			"complot":
				t = _choix(rng, ["%s complote contre %s, j'en mettrais ma main au feu." % [ns, chef], "J'ai entendu %s parler de renverser %s." % [ns, chef], "%s se réunit la nuit avec d'autres. Ça sent mauvais." % ns])
			"meurtre":
				t = _choix(rng, ["%s a du sang sur les mains." % ns, "Ne tourne jamais le dos à %s. C'est un%s assassin%s." % [ns, w.e(sur), w.e(sur)]])
		if v == "naif" and t.begins_with("On dit que"):
			t = "Il paraît que… " + t.substr(11)
		var vu := t.begins_with("J'ai") or t.begins_with("Ma poule")
		if not vu and int(cr["de"]) != pid and w.vivant(cr["de"]) and rng.randf() < 0.5:
			t += " C'est %s qui me l'a dit." % w.nom(cr["de"])
		s.append([poids, t])
	# --- Le chef et le régime -------------------------------------------------
	var chef_id: int = c["chef"]
	if chef_id == pid:
		var t := _choix(rng, ["C'est à moi de veiller sur %s." % c["nom"], "Diriger %s n'est pas une mince affaire." % c["nom"]])
		if c["legitimite"] < 0.35:
			t += " Mais j'entends les murmures dans mon dos."
		s.append([2.0, t])
	elif w.vivant(chef_id):
		var op: float = w.opinion(pid, chef_id)
		var nc: String = w.nom(chef_id)
		if op > 30:
			s.append([1.2, _choix(rng, ["%s nous guide avec sagesse." % nc, "Tant que %s nous mène, je dors tranquille." % nc, "Je donnerais ma vie pour %s." % nc])])
		elif op < -30:
			if v == "colerique":
				s.append([1.8, _choix(rng, ["%s ? Si je pouvais, je lui tordrais le cou." % nc, "Un jour, %s paiera. Et ce jour approche." % nc])])
			else:
				s.append([1.5, _choix(rng, ["%s ne mérite pas de nous diriger." % nc, "Un jour, %s paiera pour ses fautes." % nc, "Parle moins fort… %s a des oreilles partout." % nc])])
		else:
			s.append([0.5, _choix(rng, ["%s ? Un chef comme un autre." % nc, "%s fait ce qu'il peut, je suppose." % nc])])
	if v == "ambitieux" and chef_id != pid:
		s.append([1.0, _choix(rng, ["Un jour, c'est moi qui dirigerai %s." % c["nom"], "Ce village a besoin de quelqu'un qui voit plus loin que le bout de son champ."])])
	var ideal: int = w.p_culture[pid * W.N_TRAITS + W.TRAIT_POLITIQUE]
	if ideal != c["regime"]:
		s.append([0.9, _choix(rng, ["Ce qu'il nous faudrait, c'est %s, pas %s." % [W.REGIMES_ART[ideal], W.REGIMES_ART[c["regime"]]],
			"Avec %s, les choses iraient mieux, crois-moi." % W.REGIMES_ART[ideal]])])
	# --- Guerres, alliances, tributs, rancunes ------------------------------------
	for j in c["guerres"]:
		var en: String = w.communautes[j]["nom"]
		s.append([2.0, _choix(rng, ["Tant que %s existera, nous n'aurons pas la paix." % en, "Cette guerre contre %s nous saigne." % en,
			"Les guerriers de %s rôdent près des champs. On ne sort plus seul." % en])])
	for j in c["allies"]:
		s.append([0.5, _choix(rng, ["Nos amis de %s ne nous lâcheront pas." % w.communautes[j]["nom"], "Heureusement que %s est à nos côtés." % w.communautes[j]["nom"]])])
	for j in c.get("tribut", {}):
		s.append([1.5, _choix(rng, ["Nous payons tribut à %s. C'est une honte." % w.communautes[j]["nom"], "Chaque mois, une part de nos récoltes part à %s." % w.communautes[j]["nom"]])])
	for j in c["rancunes"]:
		if float(c["rancunes"][j]) > 20.0 and not c["guerres"].has(j):
			s.append([0.7, _choix(rng, ["Ceux de %s nous ont fait du tort, autrefois. On n'oublie pas." % w.communautes[j]["nom"], "Ne fais jamais confiance à quelqu'un de %s." % w.communautes[j]["nom"]])])
	# Village voisin le plus apprécié
	var meilleur := -1
	for o in w.communautes:
		if o["id"] != c["id"] and w.population(o["id"]) > 0 and (meilleur < 0 or w.relation(c["id"], o["id"]) > w.relation(c["id"], meilleur)):
			meilleur = o["id"]
	if meilleur >= 0 and w.relation(c["id"], meilleur) > 30:
		s.append([0.4, "Les gens de %s sont de braves gens. Leur fête vaut le détour." % w.communautes[meilleur]["nom"]])
	# --- Nourriture, saison, récolte ------------------------------------------------
	var saison: int = mini(3, posmod(w.jour, W.JOURS_AN) / 90)
	if c["en_famine"]:
		s.append([2.0, _choix(rng, ["Les greniers sont vides. Je ne sais pas comment nous passerons la saison.", "On mange l'écorce des arbres, maintenant."])])
	elif float(c["recolte"]) < 0.6:
		s.append([1.5, _choix(rng, ["Les récoltes pourrissent sur pied cette année. Mauvais signe.", "La terre ne donne plus rien. Les dieux sont fâchés."])])
	else:
		var l: Array = [
			["Le printemps est là, il faut semer avant les pluies.", "Les champs reverdissent enfin."],
			["Quelle chaleur ! Les blés seront beaux cette année.", "L'été, on travaille du lever au coucher."],
			["La moisson approche, tout le monde aux champs !", "Les greniers se remplissent, ça fait du bien de les voir."],
			["L'hiver est rude. On reste au coin du feu à se raconter des histoires.", "Il fait un froid à fendre les pierres."]]
		s.append([0.6, _choix(rng, l[saison])])
	# --- Fête à venir ------------------------------------------------------------------------
	var mois: int = posmod(w.jour, W.JOURS_AN) / W.JOURS_MOIS
	var r: int = c["religion_maj"]
	if w.religions[r].has("fete") and (int(w.religions[r]["fete"]) - mois + 12) % 12 == 1:
		s.append([1.5, "Le mois prochain, c'est %s ! Tu devrais rester." % _nom_fete(w, r)])
	# --- Nouvelles récentes du village et d'ailleurs ------------------------------------
	var evs: Array = w.evenements
	var vus := 0
	for i in range(evs.size() - 1, -1, -1):
		var ev: Dictionary = evs[i]
		if w.jour - int(ev["jour"]) > 120 or vus >= 3:
			break
		if ev["imp"] < 1 or ev["texte"].begins_with("Nouvel an"):
			continue
		if ev["comm"] == c["id"] or c["id"] in ev["autres"]:
			s.append([1.0, _choix(rng, ["Tu as entendu ? ", "On ne parle que de ça : ", "Tu sais la nouvelle ? "]) + _nouvelle(ev["texte"])])
			vus += 1
		elif ev["imp"] >= 2 and rng.randf() < 0.5:
			var nv := _nouvelle(ev["texte"])
			s.append([0.6, "Un marchand racontait que " + nv.substr(0, 1).to_lower() + nv.substr(1)])
			vus += 1
	# --- Famille ---------------------------------------------------------------------
	var conj: int = w.p_conjoint[pid]
	if w.vivant(conj):
		var oc: float = w.opinion(pid, conj)
		if oc > 50:
			s.append([0.6, _choix(rng, ["%s est la lumière de mes jours." % w.nom(conj), "Sans %s, je ne suis rien." % w.nom(conj)])])
		elif oc < 0:
			s.append([0.9, _choix(rng, ["%s et moi, on ne se parle plus guère." % w.nom(conj), "Parfois je me demande pourquoi j'ai épousé %s." % w.nom(conj)])])
	elif w.age(pid) >= 18 and w.age(pid) <= 35:
		s.append([0.5, _choix(rng, ["Je n'ai encore trouvé personne avec qui partager ma vie.", "Ma mère veut me marier, mais personne ne me plaît ici."])])
	var enf: Array = []
	for q in w.enfants(pid):
		if w.vivant(q):
			enf.append(q)
	if not enf.is_empty():
		var e1: int = enf[rng.randi() % enf.size()]
		if w.age(e1) < 14:
			s.append([0.6, _choix(rng, ["%s %s me rend fou%s, toujours à courir partout." % ["Ma petite" if w.p_femme[e1] == 1 else "Mon petit", w.nom(e1), w.e(pid)], "%s grandit si vite…" % w.nom(e1)])])
		else:
			s.append([0.5, "%s, mon enfant, est devenu%s grand%s. Je suis fier%s." % [w.nom(e1), w.e(e1), w.e(e1), w.e(pid)]])
	# --- Âge, richesse, religion ---------------------------------------------------------
	if w.age(pid) > 60:
		s.append([0.8, _choix(rng, ["De mon temps, les jeunes respectaient les anciens.", "J'ai vu passer trois chefs. Aucun n'a changé la pluie.", "Mes os me disent que l'hiver sera long."])])
	if w.p_richesse[pid] > 12:
		s.append([0.5, "Les affaires marchent bien pour moi. Certains en sont jaloux."])
	elif w.p_richesse[pid] < 1 and w.p_faim[pid] < 0.6:
		s.append([0.6, "Je n'ai plus un sou. Encore une saison comme ça et je suis perdu%s." % w.e(pid)])
	var pr: Dictionary = w.religion_de(pid)["preceptes"]
	var nb_autres := 0
	for rr in c["religions"]:
		if rr != w.p_religion[pid]:
			nb_autres += int(c["religions"][rr])
	if pr["etrangers"] == "hostile" and nb_autres > 0:
		s.append([0.8 + w.perso(pid, W.PIE), _choix(rng, ["Les infidèles n'ont rien à faire parmi nous.", "Un jour, il faudra choisir : %s ou l'exil." % deite])])
	elif pr["etrangers"] == "accueillant":
		s.append([0.4, "Tous sont les bienvenus sous le regard %s." % W.de_article(deite)])
	if pr["tabou"] != "rien":
		s.append([0.3, "Jamais je ne toucherai %s : %s l'%s." % [W.a_article(pr["tabou"]), deite, _v(deite, "interdit", "interdisent")]])
	if w.p_role[pid] == W.Role.PRETRE or v == "devot":
		s.append([1.0, _choix(rng, ["Viens prier avec nous. %s %s ceux qui %s cherchent." % [W.majuscule(deite), _v(deite, "écoute", "écoutent"), "les" if deite.begins_with("les ") else "le"],
			"As-tu fait ton offrande %s aujourd'hui ?" % W.a_article(deite),
			"Sans %s, nous ne serions que poussière." % deite])])
	# --- Amis et ennemis -----------------------------------------------------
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
	if ami >= 0 and ami != conj and not ami in enf:
		s.append([0.6, _choix(rng, ["%s est ce que j'ai de plus précieux ici." % w.nom(ami), "Si tu cherches quelqu'un de confiance, va voir %s." % w.nom(ami)])])
	if ennemi >= 0:
		s.append([0.9 + (0.6 if v == "colerique" else 0.0), _choix(rng, ["Je ne supporte pas %s." % w.nom(ennemi), "Si tu croises %s, dis-lui que je ne l'ai pas oublié%s." % [w.nom(ennemi), w.e(ennemi)]])])
	# --- Ce qu'on dit du Voyageur ---------------------------------------------------
	var rep: float = c["reputation"]
	if rep > 20:
		s.append([0.8, "On dit du bien de toi, au village."])
	elif rep < -20:
		s.append([1.2, _choix(rng, ["On murmure que tu sèmes la discorde. C'est vrai ?", "Les gens se méfient de toi, ici. Fais attention."])])
	# --- Légendes ------------------------------------------------------------------
	if not c["heros"].is_empty():
		var hh: Dictionary = c["heros"][rng.randi() % c["heros"].size()]
		s.append([0.4, "Tu connais l'histoire de %s ? %s %s, autrefois." % [hh["nom"], W.majuscule(hh["nom"]), hh["exploit"]]])
	if s.is_empty():
		s.append([1.0, "La vie suit son cours, à %s." % c["nom"]])
	return s


static func _nouvelle(texte: String) -> String:
	## Retire l'étiquette de la chronique (« Guerre : … ») pour en faire une nouvelle racontée.
	# Ce que seul un dieu sait (innocence, origine d'une rumeur) ne se raconte pas.
	for coupe in [" Innocent", " C'est le Voyageur qui"]:
		var k := texte.find(coupe)
		if k > 0:
			texte = texte.substr(0, k)
	var i := texte.find(" : ")
	if i > 0 and i < 32:
		texte = texte.substr(i + 3)
	return texte.substr(0, 1).to_upper() + texte.substr(1)


static func _nom_fete(w, r: int) -> String:
	const MOIS := ["du dégel", "des semailles", "des fleurs", "du soleil", "des moissons", "des fruits",
		"des vendanges", "des brumes", "des feuilles mortes", "du givre", "des longues nuits", "des loups"]
	return "la fête %s %s" % [MOIS[int(w.religions[r]["fete"])], W.de_article(w.religions[r]["deite"])]


# ======================================================================
# Souvenirs racontés (1re personne) et résumés (3e personne)
# ======================================================================

static func souvenir_parle(w, pid: int, sv: Dictionary, rng: RandomNumberGenerator, deite: String) -> String:
	match sv["k"]:
		"deuil":
			var qui: int = sv["qui"]
			if int(sv.get("par_comm", -1)) >= 0:
				return _choix(rng, ["Ceux de %s ont tué %s. Je ne pardonnerai jamais." % [w.communautes[sv["par_comm"]]["nom"], w.nom(qui)],
					"%s est tombé%s face à %s. Son sang crie vengeance." % [w.nom(qui), w.e(qui), w.communautes[sv["par_comm"]]["nom"]]])
			if w.vivant(int(sv.get("par", -1))):
				return "%s a pris la vie de %s. Et %s vit encore…" % [w.nom(sv["par"]), w.nom(qui), w.nom(sv["par"])]
			return _choix(rng, ["%s nous a quittés. Que %s l'%s." % [w.nom(qui), deite, _v(deite, "accueille", "accueillent")],
				"Je pense encore à %s, chaque jour." % w.nom(qui), "Depuis que %s est parti%s, la maison est bien vide." % [w.nom(qui), w.e(qui)]])
		"conversion":
			return _choix(rng, ["J'ai quitté %s pour %s. %s m'a ouvert les yeux." % [w.religions[sv["de"]]["le"], w.religions[sv["vers"]]["le"], w.nom(sv["par"])],
				"Avant, j'étais %s. Mais c'est fini." % w.religions[sv["de"]]["du"]])
		"accuse":
			return _choix(rng, ["%s raconte partout que %s. Des mensonges !" % [w.nom(sv["qui"]), CRIME_MOI[sv["crime"]]],
				"Si j'attrape %s, qui dit que %s…" % [w.nom(sv["qui"]), CRIME_MOI[sv["crime"]]]])
		"vole":
			if int(sv["par"]) >= 0:
				return "%s m'a volé. Je l'ai vu de mes yeux." % w.nom(sv["par"])
			return "On m'a volé, et je ne sais pas qui."
		"union":
			return _choix(rng, ["J'ai uni ma vie à %s." % w.nom(sv["avec"]), "Tu savais que je me suis marié%s avec %s ?" % [w.e(pid), w.nom(sv["avec"])]])
		"naissance":
			return _choix(rng, ["Mon enfant, %s, est venu au monde il y a peu." % w.nom(sv["qui"]), "Mon bébé, %s, braille toute la nuit. Je ne dors plus !" % w.nom(sv["qui"])])
		"exil":
			var t := "On m'a chassé%s de %s." % [w.e(pid), w.communautes[sv["de"]]["nom"]]
			if sv["innocent"]:
				t += " Je n'avais rien fait !"
			return t
		"migration":
			return "La faim m'a poussé%s à quitter %s." % [w.e(pid), w.communautes[sv["de"]]["nom"]]
		"migration_mariage":
			return "Je viens de %s. Je suis venu%s ici par amour." % [w.communautes[sv["de"]]["nom"], w.e(pid)]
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
		"emeute":
			return "Pendant la fête, ils nous sont tombés dessus. Juste parce que nous ne prions pas comme eux."
		"rixe":
			return "%s et moi, on s'est battus. La prochaine fois, je ne retiendrai pas mes coups." % w.nom(sv["qui"])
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
		"migration_mariage":
			return "a quitté %s pour se marier" % w.communautes[sv["de"]]["nom"]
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
		"emeute":
			return "a été pris%s à partie lors d'une émeute à %s" % [w.e(pid), w.communautes[sv["comm"]]["nom"]]
		"rixe":
			return "s'est battu%s avec %s" % [w.e(pid), w.nom(sv["qui"])]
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
		"nom": w.nom(pid), "age": w.age(pid), "role": W.ROLE_NOMS[w.p_role[pid]], "voix": voix(w, pid),
		"communaute": c["nom"], "regime": W.REGIMES[c["regime"]], "chef": w.nom(c["chef"]),
		"religion": w.religion_de(pid)["nom"], "preceptes": w.religion_de(pid)["preceptes"],
		"personnalite": pers, "humeur": snappedf(w.p_humeur[pid], 0.01), "faim": snappedf(w.p_faim[pid], 0.01),
		"souvenirs": souv, "rumeurs_crues": rum,
	}
