extends RefCounted
## Monde de Civilisation : état complet et simulation déterministe.
##
## Les habitants sont rangés en tableaux compacts (une case par habitant
## dans chaque tableau) plutôt qu'en objets ou en nœuds Godot : c'est ce
## qui permettra plus tard de monter à des milliers d'habitants.
## Aucune IA générative ici : tout découle de règles simples.

signal evenement(ev: Dictionary)

const Names := preload("res://scripts/sim/names.gd")
const Societe := preload("res://scripts/sim/societe.gd")
const Agregat := preload("res://scripts/sim/agregat.gd")

# --- Temps -------------------------------------------------------------
const JOURS_MOIS := 30
const JOURS_AN := 360
const SAISONS := ["printemps", "été", "automne", "hiver"]
const PROD_SAISON := [1.1, 1.35, 1.2, 0.45]

# --- Culture (modèle d'Axelrod) ---------------------------------------
const N_TRAITS := 5
const N_VALEURS := 5
const TRAIT_NOMS := ["dialecte", "coutume", "parure", "cuisine", "idéal politique"]
const TRAIT_POLITIQUE := 4
const REGIMES := ["conseil des anciens", "chefferie héréditaire", "théocratie", "assemblée", "loi du plus fort"]
const REGIMES_ART := ["un conseil des anciens", "une chefferie héréditaire", "une théocratie", "une assemblée", "la loi du plus fort"]

# --- Personnalité ------------------------------------------------------
const SOC := 0
const PIE := 1
const AMB := 2
const AGR := 3
const CRE := 4
const PERSO_NOMS := ["sociabilité", "piété", "ambition", "agressivité", "crédulité"]

enum Role { VILLAGEOIS, CHEF, PRETRE }
const ROLE_NOMS := ["villageois", "chef", "prêtre"]
const ROLE_NOMS_F := ["villageoise", "cheffe", "prêtresse"]

enum Act { TRAVAILLER, PRIER, DISCUTER, PRECHER, COMPLOTER, COMMERCER, FESTOYER, VOLER, JOUER }
const ACT_NOMS := ["travaille", "prie", "discute", "prêche", "complote (en secret)", "part commercer", "festoie", "vole", "joue"]

# --- Religions ---------------------------------------------------------
const PRECEPTES := {
	"etrangers": ["accueillant", "méfiant", "hostile"],
	"conversion": ["prosélyte", "libre", "fermée"],
	"clerge": ["hiérarchique", "égalitaire"],
	"violence": ["pacifiste", "juste guerre", "guerrière"],
	"piete": ["modérée", "exigeante"],
	"tabou": ["la viande", "le poisson", "l'alcool", "le travail au jour sacré", "rien"],
}
const PRECEPTES_NOMS := {
	"etrangers": "envers les autres cultes", "conversion": "conversion", "clerge": "clergé",
	"violence": "violence", "piete": "piété", "tabou": "interdit",
}
const HOSTILITE := {"accueillant": 0.0, "méfiant": 1.0, "hostile": 2.5}
const VIOLENCE := {"pacifiste": 0.2, "juste guerre": 0.8, "guerrière": 1.6}
const DEITES := ["le Soleil", "les Ancêtres", "la Mère-Rivière", "l'Un", "les Esprits de la forêt",
	"la Lune", "le Feu sacré", "la Montagne", "les Étoiles", "la Terre"]
const COULEURS := [Color("e0b040"), Color("5aa0e0"), Color("d05050"), Color("70c070"), Color("b070d0"),
	Color("e08040"), Color("50c0b0"), Color("e070a0"), Color("a0a050"), Color("c0c0c0")]

# Gravité d'une accusation : baisse d'opinion envers l'accusé.
const GRAVITE := {"vol": 18.0, "heresie": 10.0, "complot": 14.0, "meurtre": 35.0}

var rng := RandomNumberGenerator.new()
var graine := 0
var jour := 0  # jour 0 = début de la partie ; négatif = histoire générée

var peuples: Array = []       # {id, nom, culture}
var religions: Array = []     # {id, nom, deite, preceptes, parent, fondation, couleur, fondateur}
var communautes: Array = []   # voir nouvelle_communaute()
var histoire: Array = []      # événements d'avant la partie
var evenements: Array = []    # {jour, imp (0 à 2), comm, autres, texte}

# --- Habitants (tableaux compacts) -------------------------------------
var nb := 0
var p_vivant := PackedByteArray()
var p_nom := PackedStringArray()
var p_femme := PackedByteArray()
var p_naissance := PackedInt32Array()
var p_mort := PackedInt32Array()
var p_comm := PackedInt32Array()
var p_peuple := PackedInt32Array()
var p_religion := PackedInt32Array()
var p_role := PackedByteArray()
var p_culture := PackedByteArray()    # nb * N_TRAITS
var p_perso := PackedFloat32Array()   # nb * 5
var p_humeur := PackedFloat32Array()
var p_faim := PackedFloat32Array()
var p_richesse := PackedFloat32Array()
var p_conjoint := PackedInt32Array()
var p_parent1 := PackedInt32Array()
var p_parent2 := PackedInt32Array()
var p_action := PackedByteArray()
var p_puni := PackedInt32Array()      # jour de la dernière sanction
var p_opinion: Array = []    # Dictionary : autre -> opinion [-100, 100]
var p_croyances: Array = []  # Array de {sur, k, vrai, de, origine, jour}
var p_souvenirs: Array = []  # Array de {jour, k, ...}

# --- Le Voyageur (joueur) -----------------------------------------------
const VOYAGEUR := -2
var j_comm := 0           # communauté où il se trouve
var j_destination := -1   # en route vers... (-1 = sur place)
var j_depart := 0
var j_arrivee := 0
var j_occupe := 0         # occupé (travail) jusqu'à ce jour
var j_bourse := 40.0
var j_dehors := false     # sur les routes, hors de tout village (vue ASCII)
var j_pos := Vector2(-1, -1)  # position sur la carte du monde quand il est dehors
var minute := 480         # heure du jour (0 à 1439), avance pas à pas dans la vue ASCII
var p_avis := PackedFloat32Array()  # avis de chaque habitant sur le Voyageur
var carnet: Array = []    # {jour, texte} : ce que le Voyageur a appris

var _vivants: Array = []
var _membres: Array = []
var _sale := true


# ======================================================================
# Création
# ======================================================================

func nouvelle_religion(deite: String, preceptes: Dictionary, parent: int, nom_r := "", fondateur := -1) -> int:
	var id := religions.size()
	if nom_r == "":
		nom_r = "Culte " + de_article(deite)
	var fem := nom_r.begins_with("Voie")
	religions.append({"id": id, "nom": nom_r, "deite": deite, "preceptes": preceptes, "parent": parent,
		"fondation": jour, "couleur": COULEURS[id] if id < COULEURS.size() else Color.from_hsv(fmod(id * 0.618034, 1.0), 0.6, 0.95), "fondateur": fondateur,
		"le": ("la " if fem else "le ") + nom_r, "du": ("de la " if fem else "du ") + nom_r,
		"au": ("à la " if fem else "au ") + nom_r, "fete": rng.randi() % 12})
	return id


func preceptes_aleatoires() -> Dictionary:
	var p := {}
	for k in PRECEPTES:
		var opts: Array = PRECEPTES[k]
		p[k] = opts[rng.randi() % opts.size()]
	return p


func nouvelle_communaute(nom_c: String, peuple: int, pos: Vector2, religion: int, regime: int, fondation: int) -> int:
	var id := communautes.size()
	communautes.append({
		"id": id, "nom": nom_c, "peuple": peuple, "pos": pos, "religion_officielle": religion,
		"regime": regime, "chef": -1, "legitimite": 0.6, "nourriture": 0.0,
		"fertilite": rng.randf_range(0.9, 1.15), "fondation": fondation,
		"relations": {}, "rancunes": {}, "guerres": {}, "fatigue": {}, "allies": {},
		"conspirateurs": {}, "treve": {}, "victoires": {}, "tribut": {}, "detail": true, "pop": 0, "ideaux": [],
		"chef_nom": "", "chef_perso": {}, "recolte": 1.0, "reputation": 0.0, "bannit_voyageur": -1, "jours_famine": 0, "en_famine": false, "heros": [],
		"commerce": {}, "religions": {}, "religion_maj": religion, "culture_dom": [0, 0, 0, 0, 0],
	})
	_sale = true
	return id


func ajouter_habitant(comm: int, peuple: int, religion: int, femme: bool, naissance: int,
		culture: Array, perso: Array, nom_p := "") -> int:
	var id := nb
	nb += 1
	p_vivant.append(1)
	if nom_p == "":
		nom_p = Names.nom(rng, int(peuples[peuple]["syl"]) if peuple < peuples.size() else peuple)
	p_nom.append(nom_p)
	p_femme.append(1 if femme else 0)
	p_naissance.append(naissance)
	p_mort.append(0)
	p_comm.append(comm)
	p_peuple.append(peuple)
	p_religion.append(religion)
	p_role.append(Role.VILLAGEOIS)
	for f in N_TRAITS:
		p_culture.append(int(culture[f]))
	for k in 5:
		p_perso.append(float(perso[k]))
	p_humeur.append(0.6)
	p_faim.append(0.0)
	p_richesse.append(rng.randf_range(1.0, 5.0))
	p_conjoint.append(-1)
	p_parent1.append(-1)
	p_parent2.append(-1)
	p_action.append(Act.TRAVAILLER)
	p_puni.append(-100000)
	p_avis.append(0.0)
	p_opinion.append({})
	p_croyances.append([])
	p_souvenirs.append([])
	_sale = true
	return id


# ======================================================================
# Accès et utilitaires
# ======================================================================

static func de_article(s: String) -> String:
	if s.begins_with("le "):
		return "du " + s.substr(3)
	if s.begins_with("les "):
		return "des " + s.substr(4)
	return "de " + s


static func a_article(s: String) -> String:
	## « à » + article : au poisson, à la viande, à l'alcool.
	if s.begins_with("le "):
		return "au " + s.substr(3)
	if s.begins_with("les "):
		return "aux " + s.substr(4)
	return "à " + s


static func de_nom(n: String) -> String:
	## « de » élidé devant une voyelle : d'Uldurmin, de Kavoum.
	return ("d'" if "AEIOUYÉÈaeiouyéè".contains(n.substr(0, 1)) else "de ") + n


static var _re_elision: RegEx


static func elider(t: String) -> String:
	## « de Uribar » → « d'Uribar », « que Anselo » → « qu'Anselo ».
	if _re_elision == null:
		_re_elision = RegEx.create_from_string("\\b(de|que|le|la) ([AEIOUYÉÈ])")
	var r := _re_elision.sub(t, "$1' $2", true)
	return r.replace("de' ", "d'").replace("que' ", "qu'").replace("le' ", "l'").replace("la' ", "l'")


static func majuscule(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


func nom(pid: int) -> String:
	if pid == VOYAGEUR:
		return "le Voyageur"
	return p_nom[pid] if pid >= 0 and pid < nb else "personne"


func noter(texte: String) -> void:
	## Ajoute une ligne au carnet du Voyageur.
	carnet.append({"jour": jour, "texte": elider(texte)})
	if carnet.size() > 400:
		carnet.pop_front()


func e(pid: int) -> String:
	return "e" if pid >= 0 and pid < nb and p_femme[pid] == 1 else ""


func age(pid: int) -> int:
	var fin := jour if p_vivant[pid] == 1 else p_mort[pid]
	return floori(float(fin - p_naissance[pid]) / JOURS_AN)


func perso(pid: int, k: int) -> float:
	return p_perso[pid * 5 + k]


func vivant(pid: int) -> bool:
	return pid >= 0 and pid < nb and p_vivant[pid] == 1


func date_texte(j: int) -> String:
	var an := floori(float(j) / JOURS_AN)
	var r := j - an * JOURS_AN
	return "An %d · %s" % [an + 1 if an >= 0 else an, SAISONS[mini(3, r / 90)]]


func date_longue(j: int) -> String:
	var an := floori(float(j) / JOURS_AN)
	var r := j - an * JOURS_AN
	return "An %d · %s · jour %d" % [an + 1, SAISONS[mini(3, r / 90)], r % 90 + 1]


func membres(c: int) -> Array:
	if _sale:
		_reconstruire()
	return _membres[c]


func vivants() -> Array:
	if _sale:
		_reconstruire()
	return _vivants


func _reconstruire() -> void:
	_vivants = []
	_membres = []
	for c in communautes.size():
		_membres.append([])
	for i in nb:
		if p_vivant[i] == 1 and communautes[p_comm[i]]["detail"]:
			_vivants.append(i)
			_membres[p_comm[i]].append(i)
	for c in communautes:
		if c["detail"]:
			c["pop"] = _membres[c["id"]].size()
	_sale = false


func population(c: int) -> int:
	## Nombre d'habitants, que le village soit détaillé ou résumé.
	if _sale:
		_reconstruire()
	return int(communautes[c]["pop"])


func similarite(a: int, b: int) -> float:
	var s := 0
	for f in N_TRAITS:
		if p_culture[a * N_TRAITS + f] == p_culture[b * N_TRAITS + f]:
			s += 1
	return float(s) / N_TRAITS


func opinion(a: int, b: int) -> float:
	return float(p_opinion[a].get(b, 0.0))


func changer_opinion(a: int, b: int, d: float) -> void:
	if a == b:
		return
	var o: Dictionary = p_opinion[a]
	o[b] = clampf(float(o.get(b, 0.0)) + d, -100.0, 100.0)


func relation(i: int, j: int) -> float:
	return float(communautes[i]["relations"].get(j, 0.0))


func fixer_relation(i: int, j: int, v: float) -> void:
	communautes[i]["relations"][j] = v
	communautes[j]["relations"][i] = v


func croit(a: int, sur: int, k: String) -> bool:
	for cr in p_croyances[a]:
		if int(cr["sur"]) == sur and cr["k"] == k:
			return true
	return false


func ajouter_croyance(a: int, sur: int, k: String, vrai: bool, de: int, origine: int) -> void:
	if sur == a or croit(a, sur, k):
		return
	var c: Array = p_croyances[a]
	c.append({"sur": sur, "k": k, "vrai": vrai, "de": de, "origine": origine, "jour": jour})
	if c.size() > 12:
		c.pop_front()
	var g: float = GRAVITE[k]
	if k == "heresie":
		g *= 0.4 + perso(a, PIE)
	changer_opinion(a, sur, -g)


func souvenir(a: int, k: String, d := {}) -> void:
	var s: Dictionary = d.duplicate()
	s["jour"] = jour
	s["k"] = k
	var m: Array = p_souvenirs[a]
	m.append(s)
	if m.size() > 24:
		m.pop_front()


func journal(imp: int, comm: int, texte: String, autres: Array = []) -> void:
	var ev := {"jour": jour, "imp": imp, "comm": comm, "autres": autres, "texte": elider(texte)}
	evenements.append(ev)
	if evenements.size() > 6000:
		evenements = evenements.slice(1000)
	evenement.emit(ev)


func religion_de(pid: int) -> Dictionary:
	return religions[p_religion[pid]]


func proches(pid: int) -> Array:
	## Conjoint, parents et enfants vivants.
	var r: Array = []
	if vivant(p_conjoint[pid]):
		r.append(p_conjoint[pid])
	if vivant(p_parent1[pid]):
		r.append(p_parent1[pid])
	if vivant(p_parent2[pid]):
		r.append(p_parent2[pid])
	for q in vivants():
		if p_parent1[q] == pid or p_parent2[q] == pid:
			r.append(q)
	return r


func enfants(pid: int) -> Array:
	var r: Array = []
	for q in nb:
		if p_parent1[q] == pid or p_parent2[q] == pid:
			r.append(q)
	return r


# ======================================================================
# Boucle de simulation : un pas = un jour
# ======================================================================

func pas() -> void:
	jour += 1
	var saison: int = mini(3, (posmod(jour, JOURS_AN)) / 90)
	var ordre: Array = vivants().duplicate()
	for i in range(ordre.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = ordre[i]
		ordre[i] = ordre[j]
		ordre[j] = t
	for pid in ordre:
		if p_vivant[pid] == 1:
			_agir(pid, saison)
	_consommer()
	if j_destination >= 0 and jour >= j_arrivee:
		j_comm = j_destination
		j_destination = -1
		noter("Arrivée à %s." % communautes[j_comm]["nom"])
		Agregat.maj_niveaux(self)
	if jour % 90 == 0:
		_recoltes(mini(3, (posmod(jour, JOURS_AN)) / 90))
	if jour % JOURS_MOIS == 0:
		_mensuel()
	if jour % JOURS_AN == 0:
		_annuel()


func rafraichir() -> void:
	## Recalcule les données agrégées des communautés (fait chaque mois).
	for c in communautes:
		if c["detail"]:
			_parts_religion(c)
			_assurer_pretres(c, false)


func _recoltes(saison: int) -> void:
	## Chaque saison, le climat peut gâcher les cultures d'une communauté.
	for c in communautes:
		c["recolte"] = 1.0
		if saison != 3 and rng.randf() < 0.08:
			c["recolte"] = rng.randf_range(0.25, 0.5)
			journal(1 if c["detail"] else 0, c["id"], "%s : la saison s'annonce mauvaise à %s, les récoltes pourrissent sur pied." % [
				majuscule(SAISONS[saison]), c["nom"]])


func _consommer() -> void:
	for c in communautes:
		var m := membres(c["id"])
		if m.is_empty():
			continue
		c["nourriture"] -= m.size() * 1.0
		var famine: bool = c["nourriture"] < 0.0
		if famine:
			c["nourriture"] = 0.0
			c["jours_famine"] += 1
		c["nourriture"] = minf(c["nourriture"] * 0.999, m.size() * 100.0)
		for pid in m:
			if famine:
				p_faim[pid] = minf(1.0, p_faim[pid] + 0.07)
			else:
				p_faim[pid] = maxf(0.0, p_faim[pid] - 0.15)
			var cible := 0.62 - p_faim[pid] * 0.55
			p_humeur[pid] = clampf(lerpf(p_humeur[pid], cible, 0.03), 0.0, 1.0)


# ----------------------------------------------------------------------
# Décision : chaque action reçoit un score, puis tirage pondéré.
# ----------------------------------------------------------------------

func _agir(pid: int, saison: int) -> void:
	var c: Dictionary = communautes[p_comm[pid]]
	var a := age(pid)
	if a < 12:
		p_action[pid] = Act.JOUER
		if rng.randf() < 0.4:
			_discuter(pid)
		return
	var soc := perso(pid, SOC)
	var pie := perso(pid, PIE)
	var amb := perso(pid, AMB)
	var agr := perso(pid, AGR)
	var faim := p_faim[pid]
	var humeur := p_humeur[pid]
	var pr: Dictionary = religion_de(pid)["preceptes"]
	var pop := maxi(1, membres(c["id"]).size())
	var reserve: float = c["nourriture"] / (pop * 30.0)  # en mois

	var s := PackedFloat32Array()
	s.resize(9)
	s[Act.TRAVAILLER] = 0.4 + 0.55 * clampf(1.5 - reserve, 0.0, 1.5) + 0.3 * faim + (0.15 if saison == 1 or saison == 2 else 0.0)
	s[Act.PRIER] = pie * (0.25 + (0.25 if pr["piete"] == "exigeante" else 0.0)) + 0.25 * pie * (1.0 - humeur)
	s[Act.DISCUTER] = 0.15 + 0.45 * soc
	var religions_c: Dictionary = c["religions"]
	var autres := 1.0 - float(religions_c.get(p_religion[pid], 0)) / pop
	if pr["conversion"] == "prosélyte" or p_role[pid] == Role.PRETRE:
		s[Act.PRECHER] = pie * 0.5 * autres + (0.12 if p_role[pid] == Role.PRETRE else 0.0)
	var chef: int = c["chef"]
	if chef >= 0 and chef != pid:
		var hostile := clampf(-opinion(pid, chef) / 100.0, 0.0, 1.0)
		s[Act.COMPLOTER] = amb * (1.0 - c["legitimite"]) * hostile * 1.4
	if a >= 16:
		s[Act.COMMERCER] = 0.08 + 0.2 * soc
	if p_richesse[pid] > 4.0:
		s[Act.FESTOYER] = 0.3 * (1.0 - humeur) + 0.05
	if faim > 0.5:
		s[Act.VOLER] = agr * faim * (1.0 - 0.6 * pie)

	var total := 0.0
	for i in s.size():
		s[i] = s[i] * s[i] * s[i]
		total += s[i]
	var tirage := rng.randf() * total
	var act := 0
	for i in s.size():
		tirage -= s[i]
		if tirage <= 0.0:
			act = i
			break
	p_action[pid] = act
	match act:
		Act.TRAVAILLER:
			c["nourriture"] += 3.0 * PROD_SAISON[saison] * c["fertilite"] * c["recolte"]
			p_richesse[pid] += 0.08
		Act.PRIER:
			p_humeur[pid] = minf(1.0, humeur + 0.04)
		Act.DISCUTER:
			_discuter(pid)
		Act.PRECHER:
			_precher(pid)
		Act.COMPLOTER:
			_comploter(pid)
		Act.COMMERCER:
			_commercer(pid)
		Act.FESTOYER:
			p_richesse[pid] -= 3.0
			p_humeur[pid] = minf(1.0, humeur + 0.25)
			_discuter(pid)
			_discuter(pid)
		Act.VOLER:
			_voler(pid)


# ----------------------------------------------------------------------
# Actions
# ----------------------------------------------------------------------

func _discuter(pid: int) -> void:
	var m := membres(p_comm[pid])
	if m.size() < 2:
		return
	var meilleur := -1
	var mw := -1.0
	for k in 3:
		var q: int = m[rng.randi() % m.size()]
		if q == pid:
			continue
		var w := similarite(pid, q) + (0.3 if p_religion[q] == p_religion[pid] else 0.0) \
			+ (opinion(pid, q) + 100.0) / 400.0 + rng.randf() * 0.3
		if w > mw:
			mw = w
			meilleur = q
	if meilleur >= 0:
		_rencontre(pid, meilleur)


func _friction(a: int, b: int) -> float:
	## Gêne ressentie par a face à quelqu'un d'un autre culte.
	if p_religion[a] == p_religion[b]:
		return 0.0
	var h: float = HOSTILITE[religion_de(a)["preceptes"]["etrangers"]]
	return h * (0.5 + perso(a, PIE)) * 2.5


func _rencontre(a: int, b: int) -> void:
	var sim := similarite(a, b)
	var d := (sim - 0.4) * 8.0 + rng.randf_range(-3.0, 3.0)
	if p_religion[a] == p_religion[b]:
		d += 2.0
	changer_opinion(a, b, d - _friction(a, b))
	changer_opinion(b, a, d * 0.8 - _friction(b, a))
	# Dissémination culturelle (Axelrod) : plus on se ressemble, plus on s'imite.
	if sim < 1.0 and rng.randf() < (sim + 0.05) * 0.12:
		_copier_trait(a, b)
	# Rumeurs
	_transmettre(b, a)
	if rng.randf() < 0.5:
		_transmettre(a, b)
	_calomnier(b, a)
	if absf(p_avis[b]) > 10.0:
		p_avis[a] = lerpf(p_avis[a], p_avis[b], 0.03)
	if p_comm[a] == p_comm[b]:
		_union(a, b)
		Societe.rixe(self, a, b)
	p_humeur[a] = minf(1.0, p_humeur[a] + 0.02 * perso(a, SOC))


func _copier_trait(a: int, b: int) -> void:
	var diff: Array = []
	for f in N_TRAITS:
		if p_culture[a * N_TRAITS + f] != p_culture[b * N_TRAITS + f]:
			diff.append(f)
	if diff.is_empty():
		return
	var f: int = diff[rng.randi() % diff.size()]
	p_culture[a * N_TRAITS + f] = p_culture[b * N_TRAITS + f]


func _transmettre(src: int, dst: int) -> void:
	var cs: Array = p_croyances[src]
	if cs.is_empty():
		return
	var cr: Dictionary = cs[rng.randi() % cs.size()]
	var sur: int = cr["sur"]
	if sur == dst:
		# dst découvre ce qu'on raconte sur lui
		if rng.randf() < 0.5:
			changer_opinion(dst, src, -15.0)
			souvenir(dst, "accuse", {"qui": src, "crime": cr["k"]})
		return
	if not vivant(sur) or croit(dst, sur, cr["k"]):
		return
	var confiance := (opinion(dst, src) + 100.0) / 200.0
	var p := perso(dst, CRE) * confiance * 0.4 - maxf(0.0, opinion(dst, sur)) / 200.0
	if rng.randf() < p:
		ajouter_croyance(dst, sur, cr["k"], cr["vrai"], src, cr["origine"])


func _calomnier(src: int, dst: int) -> void:
	## Quelqu'un de malveillant invente une accusation contre un ennemi.
	var agr := perso(src, AGR)
	if agr < 0.55 or rng.randf() > 0.05 * agr:
		return
	var pire := -1
	var po := -40.0
	for x in p_opinion[src]:
		var o: float = p_opinion[src][x]
		if o < po and x != dst and vivant(x):
			po = o
			pire = x
	if pire < 0 or croit(src, pire, "vol"):
		return
	var k := "vol"
	if p_religion[pire] != p_religion[src] and perso(src, PIE) > 0.5:
		k = "heresie"
	elif communautes[p_comm[src]]["chef"] != pire and rng.randf() < 0.4:
		k = "complot"
	var c: Array = p_croyances[src]
	c.append({"sur": pire, "k": k, "vrai": k == "heresie", "de": src, "origine": src, "jour": jour})
	if c.size() > 12:
		c.pop_front()


func _union(a: int, b: int) -> void:
	if p_conjoint[a] >= 0 or p_conjoint[b] >= 0:
		return
	if age(a) < 17 or age(b) < 17 or absi(age(a) - age(b)) > 15:
		return
	if opinion(a, b) < 45.0 or opinion(b, a) < 45.0 or rng.randf() > 0.05:
		return
	if p_parent1[a] >= 0 and (p_parent1[a] == p_parent1[b] or p_parent2[a] == p_parent2[b]):
		return
	if p_parent1[a] == b or p_parent2[a] == b or p_parent1[b] == a or p_parent2[b] == a:
		return
	if p_religion[a] != p_religion[b]:
		var ha: String = religion_de(a)["preceptes"]["etrangers"]
		var hb: String = religion_de(b)["preceptes"]["etrangers"]
		if ha == "hostile" or hb == "hostile":
			return
	p_conjoint[a] = b
	p_conjoint[b] = a
	souvenir(a, "union", {"avec": b})
	souvenir(b, "union", {"avec": a})
	var txt := "%s et %s s'unissent à %s." % [nom(a), nom(b), communautes[p_comm[a]]["nom"]]
	# Couple mixte : le moins pieux adopte parfois la foi de l'autre.
	if p_religion[a] != p_religion[b] and rng.randf() < 0.6:
		var faible := a if perso(a, PIE) < perso(b, PIE) else b
		var fort := b if faible == a else a
		souvenir(faible, "conversion", {"de": p_religion[faible], "vers": p_religion[fort], "par": fort})
		p_religion[faible] = p_religion[fort]
		txt += " %s adopte la foi de son conjoint." % nom(faible)
	journal(0, p_comm[a], txt)


func _precher(pid: int) -> void:
	var m := membres(p_comm[pid])
	var cible := -1
	for k in 4:
		var q: int = m[rng.randi() % m.size()]
		if q != pid and p_religion[q] != p_religion[pid] and age(q) >= 12:
			cible = q
			break
	if cible < 0:
		return
	var rq: Dictionary = religion_de(cible)
	var confiance := (opinion(cible, pid) + 100.0) / 200.0
	var resistance := 0.3 if rq["preceptes"]["conversion"] == "fermée" else 1.0
	var p := 0.12 * perso(cible, CRE) * confiance * (1.0 - 0.6 * perso(cible, PIE)) * resistance
	if p_role[pid] == Role.PRETRE:
		p *= 1.5
	if rng.randf() < p:
		convertir(cible, p_religion[pid], pid)
	elif rq["preceptes"]["etrangers"] == "hostile":
		changer_opinion(cible, pid, -8.0)
		if rng.randf() < 0.3 * perso(cible, PIE):
			ajouter_croyance(cible, pid, "heresie", true, cible, cible)
	else:
		changer_opinion(cible, pid, -2.0)


func convertir(q: int, rel: int, par: int) -> void:
	var ancienne := p_religion[q]
	if ancienne == rel:
		return
	p_religion[q] = rel
	souvenir(q, "conversion", {"de": ancienne, "vers": rel, "par": par})
	var c: Dictionary = communautes[p_comm[q]]
	var imp := 0
	if p_role[q] == Role.PRETRE:
		p_role[q] = Role.VILLAGEOIS
		imp = 1
	if c["chef"] == q:
		imp = 1
	journal(imp, c["id"], "%s quitte %s pour %s, convaincu%s par %s." % [
		nom(q), religions[ancienne]["le"], religions[rel]["le"], e(q), nom(par)])
	# La famille restée fidèle le prend mal si son culte est fermé ou hostile.
	var pr: Dictionary = religions[ancienne]["preceptes"]
	if pr["conversion"] == "fermée" or pr["etrangers"] == "hostile":
		for f in proches(q):
			if p_religion[f] == ancienne:
				changer_opinion(f, q, -25.0)
				changer_opinion(f, par, -30.0)


func _comploter(pid: int) -> void:
	var c: Dictionary = communautes[p_comm[pid]]
	var consp: Dictionary = c["conspirateurs"]
	if not consp.has(pid):
		souvenir(pid, "complot", {"contre": c["chef"]})
	consp[pid] = jour
	# Recrutement d'un ami mécontent
	var amis: Array = []
	for q in p_opinion[pid]:
		if p_opinion[pid][q] > 30.0 and vivant(q) and p_comm[q] == p_comm[pid] and q != c["chef"]:
			amis.append(q)
	if not amis.is_empty() and rng.randf() < 0.3:
		var q: int = amis[rng.randi() % amis.size()]
		if not consp.has(q) and opinion(q, c["chef"]) < -10.0 and age(q) >= 16:
			consp[q] = jour
			souvenir(q, "complot", {"contre": c["chef"], "avec": pid})
	# Fuite : quelqu'un a vu ou entendu quelque chose
	if rng.randf() < 0.06:
		var m := membres(c["id"])
		var t: int = m[rng.randi() % m.size()]
		if t != pid:
			ajouter_croyance(t, pid, "complot", true, t, t)


func _commercer(pid: int) -> void:
	var c0: int = p_comm[pid]
	var best := -1
	var bw := 0.0
	for c in communautes:
		var j: int = c["id"]
		if j == c0 or communautes[c0]["guerres"].has(j) or population(j) == 0:
			continue
		var dist: float = (c["pos"] as Vector2).distance_to(communautes[c0]["pos"])
		var w := (relation(c0, j) + 110.0) / maxf(dist, 50.0) * rng.randf()
		if w > bw:
			bw = w
			best = j
	if best < 0:
		return
	var com0: Dictionary = communautes[c0]["commerce"]
	com0[best] = int(com0.get(best, 0)) + 1
	p_richesse[pid] += 0.6
	var m2 := membres(best)
	if m2.is_empty():
		return  # village lointain (résumé) : simple échange de marchandises
	var q: int = m2[rng.randi() % m2.size()]
	_rencontre(pid, q)
	Societe.union_lointaine(self, pid, q)


func _voler(pid: int) -> void:
	var m := membres(p_comm[pid])
	var victime := -1
	for k in 4:
		var q: int = m[rng.randi() % m.size()]
		if q != pid and (victime < 0 or p_richesse[q] > p_richesse[victime]):
			victime = q
	if victime < 0:
		return
	var gain := minf(p_richesse[victime], 2.0)
	p_richesse[victime] -= gain
	p_richesse[pid] += gain
	p_faim[pid] = maxf(0.0, p_faim[pid] - 0.3)
	if rng.randf() < 0.6:
		souvenir(victime, "vole", {"par": pid})
		ajouter_croyance(victime, pid, "vol", true, victime, victime)
	else:
		souvenir(victime, "vole", {"par": -1})
	for k in 2:
		var t: int = m[rng.randi() % m.size()]
		if t != pid and t != victime and rng.randf() < 0.3:
			ajouter_croyance(t, pid, "vol", true, t, t)


# ======================================================================
# Mensuel : politique, justice, religion, diplomatie, guerre, famille
# ======================================================================

func _mensuel() -> void:
	var mois: int = posmod(jour, JOURS_AN) / JOURS_MOIS
	for c in communautes:
		if not c["detail"]:
			Agregat.mensuel(self, c, mois)
			continue
		if membres(c["id"]).is_empty():
			continue
		_parts_religion(c)
		_assurer_pretres(c, true)
		_mecontentement(c)
		_legitimite(c)
		_politique_interne(c)
		_justice(c)
		_schisme(c)
		_famine(c)
		c["jours_famine"] = 0
	_diplomatie()
	_guerres()
	Societe.mensuel(self)
	_naissances_et_deces()
	for c in communautes:
		c["commerce"].clear()
		c["reputation"] = float(c["reputation"]) * 0.97
	Agregat.maj_niveaux(self)


func _parts_religion(c: Dictionary) -> void:
	var cnt := {}
	var traits: Array = []
	for f in N_TRAITS:
		traits.append({})
	for pid in membres(c["id"]):
		cnt[p_religion[pid]] = int(cnt.get(p_religion[pid], 0)) + 1
		for f in N_TRAITS:
			var v: int = p_culture[pid * N_TRAITS + f]
			traits[f][v] = int(traits[f].get(v, 0)) + 1
	c["religions"] = cnt
	var best := -1
	var bn := -1
	for r in cnt:
		if cnt[r] > bn:
			bn = cnt[r]
			best = r
	if best >= 0:
		c["religion_maj"] = best
	var dom: Array = []
	for f in N_TRAITS:
		var bv := 0
		var bc := -1
		for v in traits[f]:
			if traits[f][v] > bc:
				bc = traits[f][v]
				bv = v
		dom.append(bv)
	c["culture_dom"] = dom


func _assurer_pretres(c: Dictionary, annoncer: bool) -> void:
	var m := membres(c["id"])
	var religions_c: Dictionary = c["religions"]
	for r in religions_c:
		if religions_c[r] < 4:
			continue
		var a_pretre := false
		var best := -1
		for pid in m:
			if p_religion[pid] != r:
				continue
			if p_role[pid] == Role.PRETRE:
				a_pretre = true
				break
			if p_role[pid] == Role.VILLAGEOIS and age(pid) >= 18 and (best < 0 or perso(pid, PIE) > perso(best, PIE)):
				best = pid
		if not a_pretre and best >= 0:
			p_role[best] = Role.PRETRE
			if annoncer:
				journal(0, c["id"], "%s devient %s %s à %s." % [nom(best), "prêtresse" if p_femme[best] == 1 else "prêtre", religions[r]["du"], c["nom"]])


func _mecontentement(c: Dictionary) -> void:
	## Les mécontents finissent par rêver d'un autre régime.
	var chef: int = c["chef"]
	for pid in membres(c["id"]):
		if age(pid) < 14 or pid == chef:
			continue
		var fache := p_faim[pid] > 0.5 or (vivant(chef) and opinion(pid, chef) < -30.0)
		if fache and p_culture[pid * N_TRAITS + TRAIT_POLITIQUE] == c["regime"] and rng.randf() < 0.06:
			p_culture[pid * N_TRAITS + TRAIT_POLITIQUE] = (int(c["regime"]) + 1 + rng.randi() % 4) % 5


func _legitimite(c: Dictionary) -> void:
	var chef: int = c["chef"]
	if not vivant(chef) or p_comm[chef] != c["id"]:
		_succession(c, "vacance")
		chef = c["chef"]
		if chef < 0:
			return
	var m := membres(c["id"])
	var ideal := 0.0
	var op := 0.0
	var n := 0
	for pid in m:
		if age(pid) < 14 or pid == chef:
			continue
		n += 1
		if p_culture[pid * N_TRAITS + TRAIT_POLITIQUE] == c["regime"]:
			ideal += 1.0
		op += opinion(pid, chef)
	if n == 0:
		return
	ideal /= n
	op /= n * 100.0
	var rel_ok: bool = p_religion[chef] == c["religion_maj"]
	var famine: float = c["jours_famine"] / 30.0
	var cible: float = 0.3 + 0.35 * ideal + 0.4 * op + (0.1 if rel_ok else -0.15) - 0.35 * famine - 0.05 * c["guerres"].size()
	if c["regime"] == 2 and not rel_ok:
		cible -= 0.2
	c["legitimite"] = clampf(lerpf(c["legitimite"], cible, 0.4), 0.0, 1.0)


func _choisir_chef(c: Dictionary, exclure: int) -> int:
	var m := membres(c["id"])
	var cand: Array = []
	for pid in m:
		if pid != exclure and age(pid) >= 18:
			cand.append(pid)
	if cand.is_empty():
		return -1
	var best := -1
	var bs := -INF
	match int(c["regime"]):
		0:  # conseil des anciens : le plus âgé
			for pid in cand:
				if age(pid) > bs:
					bs = age(pid)
					best = pid
		1:  # héréditaire : l'aîné des enfants, sinon le conjoint, sinon le plus riche
			var ancien: int = c["chef"]
			if ancien >= 0:
				for pid in cand:
					if (p_parent1[pid] == ancien or p_parent2[pid] == ancien) and age(pid) > bs:
						bs = age(pid)
						best = pid
				if best < 0 and p_conjoint[ancien] in cand:
					best = p_conjoint[ancien]
			if best < 0:
				for pid in cand:
					if p_richesse[pid] > bs:
						bs = p_richesse[pid]
						best = pid
		2:  # théocratie : le plus pieux du culte majoritaire, prêtres d'abord
			for pid in cand:
				var sc := perso(pid, PIE) + (1.0 if p_role[pid] == Role.PRETRE else 0.0)
				if p_religion[pid] != c["religion_maj"]:
					sc -= 2.0
				if sc > bs:
					bs = sc
					best = pid
		3:  # assemblée : celui qui est le plus apprécié
			for pid in cand:
				var sc := 0.0
				for v in m:
					sc += opinion(v, pid)
				sc += rng.randf() * 5.0
				if sc > bs:
					bs = sc
					best = pid
		_:  # loi du plus fort
			for pid in cand:
				var sc := perso(pid, AGR) + perso(pid, AMB) + rng.randf() * 0.2 - (0.5 if age(pid) > 55 else 0.0)
				if sc > bs:
					bs = sc
					best = pid
	return best


const FACON := ["Le conseil des anciens désigne", "Le pouvoir revient par héritage à", "Le clergé désigne",
	"L'assemblée élit", "Par la force, le pouvoir revient à"]


func _succession(c: Dictionary, raison: String, exclure := -1, annoncer := true) -> void:
	var ancien: int = c["chef"]
	var nouveau := _choisir_chef(c, exclure)
	if ancien >= 0 and ancien < nb and p_role[ancien] == Role.CHEF:
		p_role[ancien] = Role.VILLAGEOIS
	c["chef"] = nouveau
	if nouveau < 0:
		return
	p_role[nouveau] = Role.CHEF
	c["conspirateurs"].erase(nouveau)
	c["legitimite"] = maxf(c["legitimite"], 0.45)
	if annoncer:
		journal(1, c["id"], "%s : %s %s comme chef de %s." % [majuscule(raison), FACON[c["regime"]].to_lower(), nom(nouveau), c["nom"]])


func _politique_interne(c: Dictionary) -> void:
	var consp: Dictionary = c["conspirateurs"]
	for k in consp.keys():
		if not vivant(k) or p_comm[k] != c["id"] or jour - int(consp[k]) > 90 or k == c["chef"]:
			consp.erase(k)
	var adultes := 0
	for pid in membres(c["id"]):
		if age(pid) >= 16:
			adultes += 1
	if consp.size() >= maxi(3, adultes / 8) and c["legitimite"] < 0.4 and rng.randf() < 0.2:
		_coup(c)
	elif c["legitimite"] < 0.15 and rng.randf() < 0.3:
		_revolution(c)


func _ideal_majoritaire(gens: Array) -> int:
	var cnt := [0, 0, 0, 0, 0]
	for pid in gens:
		cnt[p_culture[pid * N_TRAITS + TRAIT_POLITIQUE]] += 1
	var best := 0
	for i in 5:
		if cnt[i] > cnt[best]:
			best = i
	return best


func _coup(c: Dictionary) -> void:
	var consp: Array = c["conspirateurs"].keys()
	var meneur: int = consp[0]
	for pid in consp:
		if perso(pid, AMB) + perso(pid, AGR) > perso(meneur, AMB) + perso(meneur, AGR):
			meneur = pid
	var ancien: int = c["chef"]
	var regime := _ideal_majoritaire(consp)
	if p_role[ancien] == Role.CHEF:
		p_role[ancien] = Role.VILLAGEOIS
	c["chef"] = meneur
	p_role[meneur] = Role.CHEF
	var txt := "Coup de force à %s : %s et %d complices renversent %s" % [c["nom"], nom(meneur), consp.size() - 1, nom(ancien)]
	if regime != c["regime"]:
		txt += " et instaurent %s" % REGIMES_ART[regime]
		c["regime"] = regime
	for pid in membres(c["id"]):
		souvenir(pid, "coup", {"meneur": meneur, "ancien": ancien})
	for f in proches(ancien):
		changer_opinion(f, meneur, -60.0)
	if perso(meneur, AGR) > 0.65:
		txt += ". %s est mis%s à mort." % [nom(ancien), e(ancien)]
		journal(2, c["id"], txt)
		mourir(ancien, "exécuté%s après le coup de %s" % [e(ancien), nom(meneur)], -1, meneur)
	else:
		journal(2, c["id"], txt + ".")
		exiler(ancien, "a été renversé%s" % e(ancien), false, -1)
	c["conspirateurs"].clear()
	c["legitimite"] = 0.5


func _revolution(c: Dictionary) -> void:
	var m := membres(c["id"])
	var regime := _ideal_majoritaire(m)
	var ancien: int = c["chef"]
	if regime != c["regime"]:
		journal(2, c["id"], "Révolte à %s : le peuple chasse %s et instaure %s." % [c["nom"], nom(ancien), REGIMES_ART[regime]])
		c["regime"] = regime
	else:
		journal(2, c["id"], "Révolte à %s : %s est chassé%s du pouvoir." % [c["nom"], nom(ancien), e(ancien)])
	for pid in m:
		souvenir(pid, "revolte", {"ancien": ancien})
	_succession(c, "après la révolte", ancien)
	c["legitimite"] = 0.55


const CRIMES := {"vol": "vol", "heresie": "hérésie", "complot": "complot", "meurtre": "meurtre"}


func _justice(c: Dictionary) -> void:
	var chef: int = c["chef"]
	var m := membres(c["id"])
	# Le chef agit selon ce qu'IL croit, vrai ou faux.
	if vivant(chef):
		var theocrate: bool = c["regime"] == 2 or religion_de(chef)["preceptes"]["etrangers"] == "hostile"
		for cr in p_croyances[chef].duplicate():
			var x: int = cr["sur"]
			if not vivant(x) or p_comm[x] != c["id"] or jour - p_puni[x] < 2 * JOURS_AN:
				continue
			var sev := 0.0
			match cr["k"]:
				"complot":
					sev = 0.5 + perso(chef, AGR) * 0.4
				"heresie":
					sev = 0.6 if theocrate else 0.03
				"vol":
					sev = 0.12
				"meurtre":
					sev = 0.7
			if rng.randf() < sev * 0.5:
				_punir(c, x, cr, "sur ordre de %s" % nom(chef))
				break
	# La foule : quand beaucoup croient la même chose
	var compte := {}
	var hostile: bool = religions[c["religion_maj"]]["preceptes"]["etrangers"] == "hostile"
	for pid in m:
		for cr in p_croyances[pid]:
			if cr["k"] == "vol" or cr["k"] == "meurtre" or (cr["k"] == "heresie" and hostile):
				var cle := "%d|%s" % [cr["sur"], cr["k"]]
				compte[cle] = int(compte.get(cle, 0)) + 1
	for cle in compte:
		if compte[cle] > 0.5 * m.size() and m.size() >= 6:
			var morceaux: PackedStringArray = cle.split("|")
			var x := int(morceaux[0])
			if vivant(x) and p_comm[x] == c["id"] and x != chef and jour - p_puni[x] >= 2 * JOURS_AN:
				var cr := _croyance_exemple(m, x, morceaux[1])
				_punir(c, x, cr, "par la foule")
				break


func _croyance_exemple(m: Array, x: int, k: String) -> Dictionary:
	for pid in m:
		for cr in p_croyances[pid]:
			if cr["sur"] == x and cr["k"] == k:
				return cr
	return {"sur": x, "k": k, "vrai": true, "origine": -1}


func _punir(c: Dictionary, x: int, cr: Dictionary, par: String) -> void:
	p_puni[x] = jour
	var crime: String = CRIMES[cr["k"]]
	var innocent := not bool(cr["vrai"])
	var chef: int = c["chef"]
	var txt := ""
	var execute: bool = cr["k"] == "complot" and vivant(chef) and perso(chef, AGR) > 0.8 and not par.begins_with("par la foule")
	if execute:
		txt = "%s est exécuté%s pour %s, %s." % [nom(x), e(x), crime, par]
	else:
		txt = "%s est banni%s de %s pour %s, %s." % [nom(x), e(x), c["nom"], crime, par]
	if innocent:
		var o: int = cr.get("origine", -1)
		if o == VOYAGEUR:
			txt += " Innocent%s : la rumeur venait du Voyageur." % e(x)
		elif o >= 0:
			txt += " Innocent%s : la rumeur venait de %s." % [e(x), nom(o)]
		else:
			txt += " Innocent%s." % e(x)
	elif int(cr.get("origine", -1)) == VOYAGEUR:
		txt += " C'est le Voyageur qui avait vu juste."
	for f in proches(x):
		if vivant(chef):
			changer_opinion(f, chef, -40.0)
	journal(1, c["id"], txt)
	if execute:
		mourir(x, "exécuté%s pour %s" % [e(x), crime], -1, chef)
	else:
		exiler(x, "accusé%s de %s" % [e(x), crime], innocent, chef)


func exiler(x: int, raison: String, innocent: bool, par: int) -> void:
	var c0: int = p_comm[x]
	var dest := -1
	var br := -INF
	for c in communautes:
		var j: int = c["id"]
		if j == c0 or population(j) == 0:
			continue
		var r := relation(c0, j) + rng.randf() * 20.0
		if r > br:
			br = r
			dest = j
	if dest < 0:
		mourir(x, "en exil")
		return
	souvenir(x, "exil", {"de": c0, "raison": raison, "innocent": innocent, "par": par})
	if vivant(par):
		changer_opinion(x, par, -70.0)
	_demenager(x, dest)


func _demenager(x: int, dest: int) -> void:
	var c: Dictionary = communautes[p_comm[x]]
	if c["chef"] == x:
		c["chef"] = -1
	if p_role[x] != Role.VILLAGEOIS:
		p_role[x] = Role.VILLAGEOIS
	c["conspirateurs"].erase(x)
	p_comm[x] = dest
	if not communautes[dest]["detail"]:
		Agregat.ajouter(self, communautes[dest], 1, p_religion[x])  # il s'endort là-bas
	_sale = true


func _schisme(c: Dictionary) -> void:
	for pid in membres(c["id"]):
		if p_role[pid] != Role.PRETRE or perso(pid, AMB) < 0.6 or perso(pid, PIE) < 0.5:
			continue
		if religion_de(pid)["fondateur"] == pid:
			continue
		var parent := religion_de(pid)
		var chance := 0.003 if parent["preceptes"]["clerge"] == "hiérarchique" else 0.0015
		if rng.randf() < chance:
			fonder_religion(pid)
			return


func fonder_religion(pid: int) -> int:
	var ancienne := p_religion[pid]
	var parent: Dictionary = religions[ancienne]
	var pr: Dictionary = parent["preceptes"].duplicate()
	var cles: Array = PRECEPTES.keys()
	for k in rng.randi_range(1, 2):
		var cle: String = cles[rng.randi() % cles.size()]
		var opts: Array = PRECEPTES[cle]
		pr[cle] = opts[rng.randi() % opts.size()]
	var nr := nouvelle_religion(parent["deite"], pr, ancienne, "Voie " + de_nom(nom(pid)), pid)
	p_religion[pid] = nr
	souvenir(pid, "fondation", {"religion": nr})
	var fideles := 1
	for q in vivants():
		if q != pid and p_religion[q] == ancienne and opinion(q, pid) > 25.0 and (p_comm[q] == p_comm[pid] or rng.randf() < 0.3):
			p_religion[q] = nr
			souvenir(q, "conversion", {"de": ancienne, "vers": nr, "par": pid})
			fideles += 1
		elif p_religion[q] == ancienne and parent["preceptes"]["clerge"] == "hiérarchique":
			changer_opinion(q, pid, -20.0)
	journal(2, p_comm[pid], "Schisme à %s : %s rompt avec %s et fonde %s (%d fidèles)." % [
		communautes[p_comm[pid]]["nom"], nom(pid), parent["le"], religions[nr]["le"], fideles])
	return nr


func _famine(c: Dictionary) -> void:
	if c["jours_famine"] >= 10:
		if not c["en_famine"]:
			journal(1, c["id"], "La famine frappe %s." % c["nom"])
			c["en_famine"] = true
			Societe.demander_aide(self, c)
		# Certains partent chercher à manger ailleurs
		var dest := -1
		var bf := 15.0
		for o in communautes:
			var j: int = o["id"]
			if j == c["id"] or c["guerres"].has(j) or relation(c["id"], j) < -20.0:
				continue
			var n := population(j)
			if n == 0:
				continue
			var parpers: float = o["nourriture"] / n
			if parpers > bf:
				bf = parpers
				dest = j
		if dest < 0:
			return
		var partis := 0
		for pid in membres(c["id"]).duplicate():
			if p_vivant[pid] == 1 and p_comm[pid] == c["id"] and age(pid) >= 16 and p_faim[pid] > 0.5 \
					and p_role[pid] == Role.VILLAGEOIS and rng.randf() < 0.12:
				var foyer := [pid]
				if vivant(p_conjoint[pid]) and p_comm[p_conjoint[pid]] == c["id"]:
					foyer.append(p_conjoint[pid])
				for q in enfants(pid):
					if vivant(q) and age(q) < 16 and p_comm[q] == c["id"]:
						foyer.append(q)
				for q in foyer:
					if p_comm[q] == c["id"] and p_role[q] == Role.VILLAGEOIS:
						souvenir(q, "migration", {"de": c["id"], "vers": dest})
						_demenager(q, dest)
						partis += 1
		if partis > 0:
			journal(1, c["id"], "Chassés par la faim, %d habitants quittent %s pour %s." % [partis, c["nom"], communautes[dest]["nom"]], [dest])
	elif c["en_famine"]:
		c["en_famine"] = false
		journal(1, c["id"], "La famine prend fin à %s." % c["nom"])


func _relation_cible(a: Dictionary, b: Dictionary) -> float:
	var ra: Dictionary = religions[a["religion_maj"]]["preceptes"]
	var rb: Dictionary = religions[b["religion_maj"]]["preceptes"]
	var v := 0.0
	if a["religion_maj"] == b["religion_maj"]:
		v += 30.0
	else:
		v -= 10.0 * (HOSTILITE[ra["etrangers"]] + HOSTILITE[rb["etrangers"]])
	var s := 0
	for f in N_TRAITS:
		if a["culture_dom"][f] == b["culture_dom"][f]:
			s += 1
	v += (s / 5.0 - 0.4) * 50.0
	v += minf(25.0, (float(a["commerce"].get(b["id"], 0)) + float(b["commerce"].get(a["id"], 0))) * 1.5)
	v -= float(a["rancunes"].get(b["id"], 0.0)) + float(b["rancunes"].get(a["id"], 0.0))
	if a["peuple"] == b["peuple"]:
		v += 10.0
	return v


func _bellicisme(c: Dictionary) -> float:
	var chef: int = c["chef"]
	var agr := perso(chef, AGR) if vivant(chef) else 0.3
	if not c["detail"]:
		agr = float(c["chef_perso"].get("agr", 0.3))
	return agr * VIOLENCE[religions[c["religion_maj"]]["preceptes"]["violence"]]


func _diplomatie() -> void:
	var n := communautes.size()
	for i in n:
		var a: Dictionary = communautes[i]
		for k in a["rancunes"].keys():
			a["rancunes"][k] = float(a["rancunes"][k]) * 0.985
	for i in n:
		for j in range(i + 1, n):
			var a: Dictionary = communautes[i]
			var b: Dictionary = communautes[j]
			if population(i) == 0 or population(j) == 0:
				continue
			# Les villages éloignés se connaissent peu : relations plus tièdes, pas de guerre ni d'alliance.
			var dist: float = (a["pos"] as Vector2).distance_to(b["pos"])
			var proximite := clampf(1.3 - dist / 450.0, 0.15, 1.0)
			var r := clampf(lerpf(relation(i, j), _relation_cible(a, b) * proximite, 0.12) + rng.randf_range(-3.0, 3.0), -100.0, 100.0)
			fixer_relation(i, j, r)
			if a["guerres"].has(j):
				var f: int = a["fatigue"].get(j, 0)
				if f >= 3 and rng.randf() < 0.06 * f:
					faire_la_paix(i, j)
				continue
			if dist > 420.0:
				continue
			if r < -40.0 and jour >= int(a["treve"].get(j, -1)):
				var ag: Dictionary = a if _bellicisme(a) >= _bellicisme(b) else b
				var cible: Dictionary = b if ag == a else a
				if rng.randf() < 0.12 * _bellicisme(ag):
					declarer_guerre(ag["id"], cible["id"])
					continue
			if not a["allies"].has(j) and r > 55.0 and rng.randf() < 0.12:
				a["allies"][j] = true
				b["allies"][i] = true
				journal(2, i, "Alliance : %s et %s scellent un pacte d'amitié." % [a["nom"], b["nom"]], [j])
			elif a["allies"].has(j) and r < 20.0:
				a["allies"].erase(j)
				b["allies"].erase(i)
				journal(2, i, "L'alliance entre %s et %s se brise." % [a["nom"], b["nom"]], [j])


func declarer_guerre(i: int, j: int, annoncer := true) -> void:
	var a: Dictionary = communautes[i]
	var b: Dictionary = communautes[j]
	a["guerres"][j] = jour
	b["guerres"][i] = jour
	a["fatigue"][j] = 0
	b["fatigue"][i] = 0
	a["allies"].erase(j)
	b["allies"].erase(i)
	for k in b["allies"]:
		fixer_relation(k, i, relation(k, i) - 15.0)
	if annoncer:
		var pourquoi := ""
		if a["religion_maj"] != b["religion_maj"]:
			pourquoi = " Les fidèles %s ne supportent plus ceux %s." % [religions[a["religion_maj"]]["du"], religions[b["religion_maj"]]["du"]]
		elif float(a["rancunes"].get(j, 0.0)) > 20.0:
			pourquoi = " Les vieilles rancunes ont eu raison de la paix."
		journal(2, i, "Guerre : %s déclare la guerre à %s.%s" % [a["nom"], b["nom"], pourquoi], [j])


func faire_la_paix(i: int, j: int) -> void:
	var a: Dictionary = communautes[i]
	var b: Dictionary = communautes[j]
	a["guerres"].erase(j)
	b["guerres"].erase(i)
	a["treve"][j] = jour + 3 * JOURS_AN
	b["treve"][i] = jour + 3 * JOURS_AN
	fixer_relation(i, j, relation(i, j) + 25.0)
	journal(2, i, "Paix : %s et %s, épuisés, enterrent les armes.%s" % [a["nom"], b["nom"], Societe.imposer_tribut(self, i, j)], [j])


func _force(c: Dictionary) -> float:
	if not c["detail"]:
		return maxf(float(c["pop"]) * 0.45 * (0.7 + float(c["chef_perso"].get("agr", 0.3)) * 0.3), 0.1)
	var f := 0.0
	for pid in membres(c["id"]):
		var a := age(pid)
		if a >= 16 and a <= 55:
			f += 0.5 + perso(pid, AGR)
	return maxf(f, 0.1)


func _guerres() -> void:
	var n := communautes.size()
	for i in n:
		for j in range(i + 1, n):
			var a: Dictionary = communautes[i]
			var b: Dictionary = communautes[j]
			if not a["guerres"].has(j):
				continue
			if population(i) == 0 or population(j) == 0:
				faire_la_paix(i, j)
				continue
			a["fatigue"][j] = int(a["fatigue"].get(j, 0)) + 1
			b["fatigue"][i] = int(b["fatigue"].get(i, 0)) + 1
			if rng.randf() > 0.35:
				continue
			var fa := _force(a)
			var fb := _force(b)
			var gagnant: Dictionary = a if rng.randf() < fa / (fa + fb) else b
			var perdant: Dictionary = b if gagnant == a else a
			var mp := _tuer_combattants(perdant, gagnant, rng.randi_range(1, 3))
			var mg := _tuer_combattants(gagnant, perdant, rng.randi_range(0, 1))
			gagnant["victoires"][perdant["id"]] = int(gagnant["victoires"].get(perdant["id"], 0)) + 1
			var butin: float = perdant["nourriture"] * 0.15
			perdant["nourriture"] -= butin
			gagnant["nourriture"] += butin
			perdant["rancunes"][gagnant["id"]] = float(perdant["rancunes"].get(gagnant["id"], 0.0)) + 5.0 * mp
			gagnant["rancunes"][perdant["id"]] = float(gagnant["rancunes"].get(perdant["id"], 0.0)) + 3.0 * mg
			if mp + mg == 0:
				continue
			journal(1, gagnant["id"], "Combat : %s l'emporte sur %s (%s chez les vaincus, %s chez les vainqueurs)." % [
				gagnant["nom"], perdant["nom"], morts_txt(mp), morts_txt(mg)], [perdant["id"]])


func _tuer_combattants(c: Dictionary, ennemi: Dictionary, n: int) -> int:
	if not c["detail"]:
		return Agregat.retirer(self, c, n)
	var cand: Array = []
	for pid in membres(c["id"]):
		var a := age(pid)
		if a >= 16 and a <= 55 and p_role[pid] != Role.CHEF:
			cand.append(pid)
	var morts := 0
	for k in n:
		if cand.is_empty():
			break
		var meilleur := 0
		for t in 3:
			var i := rng.randi() % cand.size()
			if perso(cand[i], AGR) > perso(cand[meilleur], AGR):
				meilleur = i
		var pid: int = cand[meilleur]
		cand.remove_at(meilleur)
		mourir(pid, "tué%s au combat contre %s" % [e(pid), ennemi["nom"]], ennemi["id"])
		morts += 1
	return morts


func mourir(pid: int, cause: String, par_comm := -1, par := -1) -> void:
	if p_vivant[pid] == 0:
		return
	var c: Dictionary = communautes[p_comm[pid]]
	var lies := proches(pid)
	for q in p_opinion[pid]:
		if p_opinion[pid][q] > 60.0 and vivant(q) and not q in lies:
			lies.append(q)
	for q in lies:
		souvenir(q, "deuil", {"qui": pid, "cause": cause, "par_comm": par_comm, "par": par})
		p_humeur[q] = maxf(0.0, p_humeur[q] - 0.3)
	p_vivant[pid] = 0
	p_mort[pid] = jour
	if vivant(p_conjoint[pid]):
		p_conjoint[p_conjoint[pid]] = -1
	_sale = true
	var imp := 1 if p_role[pid] != Role.VILLAGEOIS else 0
	if par_comm < 0 and not cause.begins_with("exécuté"):
		journal(imp, c["id"], "%s meurt à %d ans (%s)." % [nom(pid), age(pid), cause])
	c["conspirateurs"].erase(pid)
	if c["chef"] == pid:
		_succession(c, "après la mort de %s" % nom(pid), pid)


func _naissances_et_deces() -> void:
	for pid in vivants().duplicate():
		if p_vivant[pid] == 0:
			continue
		var a := age(pid)
		var p := 0.004
		if a < 5:
			p = 0.03
		elif a > 45:
			p += pow((a - 45) / 30.0, 3.0) * 0.5
		p += p_faim[pid] * 0.12
		if rng.randf() < p / 12.0:
			mourir(pid, "de faim" if p_faim[pid] > 0.6 else ("de vieillesse" if a > 60 else "de maladie"))
	for pid in vivants().duplicate():
		if p_femme[pid] == 0 or p_vivant[pid] == 0:
			continue
		var a := age(pid)
		var conj := p_conjoint[pid]
		if a < 17 or a > 42 or not vivant(conj) or p_femme[conj] == 1 or p_comm[conj] != p_comm[pid]:
			continue
		var p := 0.3 * (0.4 if communautes[p_comm[pid]]["en_famine"] else 1.0)
		# Les petites communautés font plus d'enfants pour survivre.
		p *= 1.0 + maxf(0.0, (50.0 - membres(p_comm[pid]).size()) / 50.0)
		if rng.randf() < p / 12.0:
			_naissance(pid, conj)


func _naissance(mere: int, pere: int) -> void:
	var rel := p_religion[mere] if perso(mere, PIE) >= perso(pere, PIE) else p_religion[pere]
	var cult: Array = []
	for f in N_TRAITS:
		var src := mere if rng.randf() < 0.5 else pere
		cult.append(p_culture[src * N_TRAITS + f])
	var pers: Array = []
	for k in 5:
		pers.append(clampf((perso(mere, k) + perso(pere, k)) * 0.5 + rng.randf_range(-0.3, 0.3), 0.0, 1.0))
	var peuple := p_peuple[mere] if rng.randf() < 0.5 else p_peuple[pere]
	var id := ajouter_habitant(p_comm[mere], peuple, rel, rng.randf() < 0.5, jour, cult, pers)
	p_parent1[id] = mere
	p_parent2[id] = pere
	p_richesse[id] = 0.0
	for par in [mere, pere]:
		changer_opinion(par, id, 70.0)
		changer_opinion(id, par, 60.0)
		souvenir(par, "naissance", {"qui": id})
	journal(0, p_comm[mere], "Naissance de %s, enfant de %s et %s." % [nom(id), nom(mere), nom(pere)])


func _annuel() -> void:
	for pid in vivants():
		var o: Dictionary = p_opinion[pid]
		if o.size() > 50:
			var cles: Array = o.keys()
			cles.sort_custom(func(x, y): return absf(o[x]) > absf(o[y]))
			for k in range(40, cles.size()):
				o.erase(cles[k])
		var cs: Array = p_croyances[pid]
		for i in range(cs.size() - 1, -1, -1):
			if jour - int(cs[i]["jour"]) > 3 * JOURS_AN or not vivant(cs[i]["sur"]):
				cs.remove_at(i)
	var total := 0
	var habitees := 0
	for c in communautes:
		total += population(c["id"])
		if population(c["id"]) > 0:
			habitees += 1
	journal(1, -1, "Nouvel an %d : %d habitants dans %d communautés." % [jour / JOURS_AN + 1, total, habitees])


# ======================================================================
# Lecture pour l'interface
# ======================================================================

func migrer() -> void:
	## Complète une sauvegarde d'une version précédente.
	var defauts := {"victoires": {}, "tribut": {}, "treve": {}, "reputation": 0.0, "bannit_voyageur": -1, "recolte": 1.0,
		"detail": true, "pop": 0, "ideaux": [], "chef_nom": "", "chef_perso": {}}
	for c in communautes:
		for k in defauts:
			if not c.has(k):
				c[k] = defauts[k].duplicate() if defauts[k] is Dictionary else defauts[k]
	for r in religions:
		if not r.has("fete"):
			r["fete"] = int(r["id"]) * 5 % 12


static func morts_txt(n: int) -> String:
	return "aucun mort" if n == 0 else ("1 mort" if n == 1 else "%d morts" % n)


func description_preceptes(r: int) -> String:
	var pr: Dictionary = religions[r]["preceptes"]
	var parts: Array = []
	for k in PRECEPTES_NOMS:
		parts.append("%s : %s" % [PRECEPTES_NOMS[k], pr[k]])
	return ", ".join(parts)
