extends Control
## Interface : le monde vit, et le Voyageur (toi) y circule.
## Haut : date, vitesse, situation du Voyageur. Milieu : le monde en ASCII.
## Bas : onglets Chronique / Communauté / Habitant / Carnet.
## Les noms soulignés sont cliquables.

const World := preload("res://scripts/sim/world.gd")
const Histoire := preload("res://scripts/sim/history_gen.gd")
const Dialogue := preload("res://scripts/sim/dialogue.gd")
const Joueur := preload("res://scripts/sim/joueur.gd")
const Sauvegarde := preload("res://scripts/sim/sauvegarde.gd")
const MapView := preload("res://scripts/ui/map_view.gd")
const VueAscii := preload("res://scripts/ui/vue_ascii.gd")

const VITESSES := [0.0, 20.0, 180.0, 8640.0]  # minutes de jeu par seconde
const VITESSES_NOMS := ["Pause", "x1", "x4", "x12"]
const ONGLET_CHRONIQUE := 0
const ONGLET_COMM := 1
const ONGLET_PNJ := 2
const ONGLET_CARNET := 3
const ONGLET_CARTE := 4

var w
var vitesse := 1
var _acc := 0.0
var _comm_sel := 0
var _pnj_sel := -1
var _rng := RandomNumberGenerator.new()
var _minuteur := 0.0
var _chronique_sale := true
var _dernier_jour := -1
var _pop_liste := -1
var _conversation: PackedStringArray = []
var _confirmer_nouveau := 0.0
var _jour_sauvegarde := 0
var _raison_cache := "?"

var lbl_date: Label
var lbl_joueur: Label
var chk_divin: CheckButton
var btn_nouveau: Button
var carte
var vue
var onglets: TabContainer
var chronique: RichTextLabel
var chk_important: CheckButton
var opt_comm: OptionButton
var comm_actions: HBoxContainer
var comm_info: RichTextLabel
var comm_liste: VBoxContainer
var pnj_entete: RichTextLabel
var pnj_dialogue: RichTextLabel
var pnj_intentions: GridContainer
var pnj_info: RichTextLabel
var carnet_txt: RichTextLabel
var btn_vitesse: Array = []
var choix_fond: ColorRect
var choix_titre: Label
var choix_liste: VBoxContainer


func _ready() -> void:
	var th := Theme.new()
	th.default_font_size = 22
	theme = th
	_construire_ui()
	var charge = Sauvegarde.charger()
	if charge != null:
		_installer_monde(charge)
	else:
		_nouveau_monde(randi())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if w != null:
			Sauvegarde.sauver(w)


func _nouveau_monde(graine: int) -> void:
	var nw = World.new()
	Histoire.generer(nw, graine)
	nw.pas()  # une première journée, pour que chacun ait une occupation
	nw.noter("Tu arrives à %s, voyageur sans attaches. Écoute, observe… ou fais bouger les choses." % nw.communautes[nw.j_comm]["nom"])
	_installer_monde(nw)
	Sauvegarde.sauver(w)


func _installer_monde(nw) -> void:
	w = nw
	w.evenement.connect(_sur_evenement)
	carte.w = w
	vue.installer(w)
	carte.recentrer()
	_comm_sel = w.j_comm
	_pnj_sel = -1
	_conversation = []
	opt_comm.clear()
	opt_comm.add_item("Partout", 0)
	opt_comm.add_item("Autour de moi", 1)
	var tri: Array = w.communautes.duplicate()
	tri.sort_custom(func(a, b): return a["nom"] < b["nom"])
	for c in tri:
		opt_comm.add_item(c["nom"], c["id"] + 2)
	opt_comm.select(1)
	_chronique_sale = true
	_pop_liste = -1
	_jour_sauvegarde = w.jour
	_afficher_comm(_comm_sel)
	pnj_entete.text = "Touche un habitant dans l'onglet Communauté."
	pnj_dialogue.text = ""
	pnj_info.text = ""
	_vider(pnj_intentions)
	onglets.current_tab = ONGLET_COMM
	_maj_joueur()
	carte.queue_redraw()


func _sur_evenement(ev: Dictionary) -> void:
	_chronique_sale = true
	if ev["imp"] >= 2:
		vue.message(ev["texte"])


# ======================================================================
# Construction de l'interface
# ======================================================================

func _construire_ui() -> void:
	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marge.add_theme_constant_override("margin_top", 40)
	marge.add_theme_constant_override("margin_bottom", 14)
	marge.add_theme_constant_override("margin_left", 8)
	marge.add_theme_constant_override("margin_right", 8)
	add_child(marge)
	var racine := VBoxContainer.new()
	marge.add_child(racine)

	# Barre du haut : date et vitesse
	var barre := HBoxContainer.new()
	racine.add_child(barre)
	lbl_date = Label.new()
	lbl_date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_date.clip_text = true
	barre.add_child(lbl_date)
	for i in VITESSES.size():
		var b := Button.new()
		b.text = VITESSES_NOMS[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(72, 54)
		b.pressed.connect(_choisir_vitesse.bind(i))
		barre.add_child(b)
		btn_vitesse.append(b)
	_choisir_vitesse(1)

	# Deuxième ligne : le Voyageur
	var ligne2 := HBoxContainer.new()
	racine.add_child(ligne2)
	lbl_joueur = Label.new()
	lbl_joueur.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_joueur.clip_text = true
	lbl_joueur.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	ligne2.add_child(lbl_joueur)
	chk_divin = CheckButton.new()
	chk_divin.text = "Tout voir"
	chk_divin.button_pressed = true
	chk_divin.toggled.connect(func(_b):
		_afficher_comm(_comm_sel)
		if _pnj_sel >= 0:
			_afficher_pnj(_pnj_sel, false))
	ligne2.add_child(chk_divin)
	btn_nouveau = Button.new()
	btn_nouveau.text = "Nouveau"
	btn_nouveau.custom_minimum_size = Vector2(0, 50)
	btn_nouveau.pressed.connect(_appui_nouveau)
	ligne2.add_child(btn_nouveau)

	# Carte
	vue = VueAscii.new()
	vue.custom_minimum_size = Vector2(0, 420)
	vue.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vue.size_flags_stretch_ratio = 1.25
	vue.parler.connect(func(pid):
		_afficher_pnj(pid)
		onglets.current_tab = ONGLET_PNJ)
	vue.entree_village.connect(func(id):
		_afficher_comm(id)
		_chronique_sale = true
		_maj_joueur())
	vue.sortie_village.connect(func(_id): _maj_joueur())
	racine.add_child(vue)
	carte = MapView.new()
	carte.communaute_choisie.connect(func(id):
		_afficher_comm(id)
		onglets.current_tab = ONGLET_COMM)

	# Onglets
	onglets = TabContainer.new()
	onglets.size_flags_vertical = Control.SIZE_EXPAND_FILL
	onglets.tab_changed.connect(func(_t): _minuteur = 1.0)
	racine.add_child(onglets)

	# --- Chronique
	var v1 := VBoxContainer.new()
	v1.name = "Chronique"
	onglets.add_child(v1)
	var filtres := HBoxContainer.new()
	v1.add_child(filtres)
	chk_important = CheckButton.new()
	chk_important.text = "L'essentiel"
	chk_important.button_pressed = true
	chk_important.toggled.connect(func(_b): _chronique_sale = true)
	filtres.add_child(chk_important)
	opt_comm = OptionButton.new()
	opt_comm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_comm.item_selected.connect(func(_i): _chronique_sale = true)
	filtres.add_child(opt_comm)
	chronique = _texte(_defileur_dans(v1))

	# --- Communauté
	var v2 := _page("Communauté")
	comm_actions = HBoxContainer.new()
	v2.add_child(comm_actions)
	comm_info = _texte(v2)
	comm_liste = VBoxContainer.new()
	v2.add_child(comm_liste)

	# --- Habitant
	var v3 := _page("Habitant")
	pnj_entete = _texte(v3)
	pnj_dialogue = _texte(v3)
	pnj_intentions = GridContainer.new()
	pnj_intentions.columns = 2
	pnj_intentions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v3.add_child(pnj_intentions)
	pnj_info = _texte(v3)

	# --- Carnet
	var v4 := _page("Carnet")
	carnet_txt = _texte(v4)

	# --- Carte schématique
	carte.name = "Carte"
	onglets.add_child(carte)

	# Fenêtre de choix (cible d'une rumeur, accusation)
	choix_fond = ColorRect.new()
	choix_fond.color = Color(0, 0, 0, 0.7)
	choix_fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	choix_fond.visible = false
	add_child(choix_fond)
	var boite := PanelContainer.new()
	boite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boite.offset_left = 30
	boite.offset_right = -30
	boite.offset_top = 140
	boite.offset_bottom = -140
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.16, 0.17, 0.2)
	fond.set_corner_radius_all(12)
	fond.set_content_margin_all(14)
	boite.add_theme_stylebox_override("panel", fond)
	choix_fond.add_child(boite)
	var vb := VBoxContainer.new()
	boite.add_child(vb)
	choix_titre = Label.new()
	choix_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(choix_titre)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	choix_liste = VBoxContainer.new()
	choix_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(choix_liste)
	var annuler := Button.new()
	annuler.text = "Annuler"
	annuler.custom_minimum_size = Vector2(0, 60)
	annuler.pressed.connect(func(): choix_fond.visible = false)
	vb.add_child(annuler)


func _page(titre: String) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.name = titre
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	onglets.add_child(s)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return v


func _defileur_dans(parent: Control) -> Control:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return s


func _texte(parent: Control) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.selection_enabled = false
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.meta_clicked.connect(_lien)
	t.meta_underlined = true
	parent.add_child(t)
	return t


func _bouton(texte: String, action: Callable, parent: Control, hauteur := 58) -> Button:
	var b := Button.new()
	b.text = texte
	b.custom_minimum_size = Vector2(0, hauteur)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _vider(n: Node) -> void:
	for ch in n.get_children():
		n.remove_child(ch)
		ch.queue_free()


func _choisir_vitesse(i: int) -> void:
	vitesse = i
	for k in btn_vitesse.size():
		btn_vitesse[k].set_pressed_no_signal(k == i)


func _appui_nouveau() -> void:
	if _confirmer_nouveau > 0.0:
		_confirmer_nouveau = 0.0
		btn_nouveau.text = "Nouveau"
		_nouveau_monde(randi())
	else:
		_confirmer_nouveau = 3.0
		btn_nouveau.text = "Sûr ?"


# ======================================================================
# Boucle
# ======================================================================

func _process(delta: float) -> void:
	if _confirmer_nouveau > 0.0:
		_confirmer_nouveau -= delta
		if _confirmer_nouveau <= 0.0:
			btn_nouveau.text = "Nouveau"
	var v: float = VITESSES[vitesse]
	if choix_fond.visible:
		v = 0.0
	vue.actif = not choix_fond.visible
	if v > 0.0 and vue.chemin.is_empty():
		# Le temps s'écoule tout seul (la marche le fait aussi avancer).
		# Au plus quelques jours par image pour garder le téléphone fluide.
		_acc += delta * v
		var t0 := Time.get_ticks_usec()
		while _acc >= 30.0 and Time.get_ticks_usec() - t0 < 14000:
			var m := minf(_acc, 720.0)
			vue.avancer_minutes(m)
			_acc -= m
		_acc = minf(_acc, 1440.0)
	lbl_date.text = "%s · %s" % [w.date_longue(w.jour), vue.heure_texte()]
	if w.jour != _dernier_jour:
		_dernier_jour = w.jour
		_maj_joueur()
		carte.queue_redraw()
		if w.jour - _jour_sauvegarde >= 30:
			_jour_sauvegarde = w.jour
			Sauvegarde.sauver(w)
	_minuteur += delta
	if _minuteur >= 0.7:
		_minuteur = 0.0
		match onglets.current_tab:
			ONGLET_CHRONIQUE:
				if _chronique_sale:
					_construire_chronique()
			ONGLET_COMM:
				_afficher_comm(_comm_sel, false)
			ONGLET_PNJ:
				if _pnj_sel >= 0:
					_afficher_pnj(_pnj_sel, false)
			ONGLET_CARNET:
				_afficher_carnet()


func _maj_joueur() -> void:
	lbl_joueur.text = "%s · %d pièces" % [Joueur.situation(w), roundi(w.j_bourse)]


func _arrivee() -> void:
	vue.message("Tu arrives à %s." % w.communautes[w.j_comm]["nom"])
	carte.recentrer()
	_chronique_sale = true
	_choisir_vitesse(0)
	_afficher_comm(w.j_comm)
	onglets.current_tab = ONGLET_COMM


# ======================================================================
# Liens cliquables
# ======================================================================

func _lien_p(pid: int) -> String:
	if pid == World.VOYAGEUR:
		return "[color=#ffe066]toi[/color]"
	if pid < 0:
		return "personne"
	var t: String = w.nom(pid)
	if not w.vivant(pid):
		t += " †"
	return "[url=p:%d]%s[/url]" % [pid, t]


func _lien_c(c: int) -> String:
	return "[url=c:%d]%s[/url]" % [c, w.communautes[c]["nom"]]


func _lien(meta) -> void:
	var s := str(meta)
	var id := int(s.substr(2))
	if s.begins_with("p:"):
		_afficher_pnj(id)
		onglets.current_tab = ONGLET_PNJ
	elif s.begins_with("c:"):
		_afficher_comm(id)
		onglets.current_tab = ONGLET_COMM


func _rel(r: int) -> String:
	var rel: Dictionary = w.religions[r]
	return "[color=#%s]%s[/color]" % [(rel["couleur"] as Color).to_html(false), rel["nom"]]


func _jauge(v: float) -> String:
	var col := "#60d070" if v > 0.6 else ("#e0c050" if v > 0.3 else "#ff6050")
	return "[color=%s]%d %%[/color]" % [col, roundi(v * 100)]


func _avis_txt(a: float) -> String:
	var col := "#60d070" if a > 20 else ("#ff6050" if a < -20 else "#e0c050")
	var mot := "amical" if a > 40 else ("bienveillant" if a > 15 else ("hostile" if a < -40 else ("méfiant" if a < -15 else "neutre")))
	return "[color=%s]%s (%+d)[/color]" % [col, mot, roundi(a)]


# ======================================================================
# Chronique
# ======================================================================

func _construire_chronique() -> void:
	_chronique_sale = false
	var imp_min := 1 if chk_important.button_pressed else 0
	var filtre := opt_comm.get_selected_id()
	var lignes: PackedStringArray = []
	var evs: Array = w.evenements
	for i in range(evs.size() - 1, -1, -1):
		var ev: Dictionary = evs[i]
		if not _garder(ev, imp_min, filtre):
			continue
		lignes.append(_ligne(ev))
		if lignes.size() >= 160:
			break
	lignes.append("\n[b]— Avant la chronique —[/b]")
	for i in range(w.histoire.size() - 1, -1, -1):
		var ev: Dictionary = w.histoire[i]
		if _garder(ev, 0, filtre):
			lignes.append(_ligne(ev))
	chronique.text = "\n".join(lignes)


func _garder(ev: Dictionary, imp_min: int, filtre: int) -> bool:
	## filtre : 0 partout, 1 autour de moi, n ≥ 2 : la communauté n - 2.
	if ev["imp"] < imp_min:
		return false
	if filtre == 1:
		if ev["comm"] < 0 or w.communautes[ev["comm"]]["detail"]:
			return true
		for j in ev["autres"]:
			if w.communautes[j]["detail"]:
				return true
		return ev["imp"] >= 2 and (w.communautes[ev["comm"]]["pos"] as Vector2).distance_to(w.communautes[w.j_comm]["pos"]) < 450
	if filtre >= 2 and ev["comm"] != filtre - 2 and not (filtre - 2) in ev["autres"]:
		return false
	return true


func _ligne(ev: Dictionary) -> String:
	var txt: String = ev["texte"]
	if ev["imp"] >= 2:
		txt = "[b]%s[/b]" % txt
	elif ev["imp"] == 0:
		txt = "[color=#aaaaaa]%s[/color]" % txt
	return "[color=#7fa0b0]%s[/color]  %s" % [w.date_texte(ev["jour"]), txt]


# ======================================================================
# Fiche communauté
# ======================================================================

func _afficher_comm(id: int, reconstruire_liste := true) -> void:
	_comm_sel = id
	carte.selection = id
	carte.queue_redraw()
	var divin := chk_divin.button_pressed
	var c: Dictionary = w.communautes[id]
	var m: Array = w.membres(id)
	var pop: int = w.population(id)
	var detail: bool = c["detail"]
	_actions_comm(id)
	var ici: bool = id == w.j_comm and w.j_destination < 0
	var t := "[font_size=30][b]%s[/b][/font_size]%s\n" % [c["nom"], "  [color=#ffe066](tu es ici)[/color]" if ici else ""]
	t += "Peuple %s · %s%d habitants\n" % [w.peuples[c["peuple"]]["nom"], "" if detail else "environ ", pop]
	if pop == 0:
		comm_info.text = t + "Plus personne ne vit ici."
		_vider(comm_liste)
		return
	if not detail:
		t += "[color=#9ab]Village lointain : on n'en connaît que ce qu'en disent les voyageurs. Approche-toi pour rencontrer ses habitants.[/color]\n"
	var chef_txt: String = _lien_p(c["chef"]) if detail else str(c["chef_nom"])
	t += "Régime : [b]%s[/b] · chef : %s\n" % [World.REGIMES[c["regime"]], chef_txt]
	t += "Légitimité du pouvoir : %s\n" % _jauge(c["legitimite"])
	t += "Ta réputation ici : %s\n" % _avis_txt(c["reputation"])
	var reserve: float = c["nourriture"] / maxf(1.0, pop)
	t += "Réserves : %d jours de nourriture%s\n" % [int(reserve), " · [color=orange]FAMINE[/color]" if c["en_famine"] else ""]
	if divin and detail and c["conspirateurs"].size() > 0:
		t += "[color=#e08080]Intrigues : %d conspirateurs dans l'ombre[/color]\n" % c["conspirateurs"].size()
	t += "\n[b]Cultes[/b]\n"
	var religions_c: Dictionary = c["religions"]
	for r in religions_c:
		t += "• %s : %d (%d %%)\n" % [_rel(r), religions_c[r], roundi(100.0 * religions_c[r] / maxi(1, pop))]
	t += "\n[b]Idéaux politiques des habitants[/b]\n"
	var ideaux := [0.0, 0.0, 0.0, 0.0, 0.0]
	var adultes := 0
	if detail:
		for pid in m:
			if w.age(pid) >= 14:
				ideaux[w.p_culture[pid * World.N_TRAITS + World.TRAIT_POLITIQUE]] += 1
				adultes += 1
	elif (c["ideaux"] as Array).size() == 5:
		ideaux = (c["ideaux"] as Array).duplicate()
		adultes = 1
	for i in 5:
		if ideaux[i] > 0.005:
			t += "• %s : %d %%%s\n" % [World.REGIMES[i], roundi(100.0 * ideaux[i] / maxi(1, adultes)), " (en place)" if i == c["regime"] else ""]
	t += "\n[b]Voisins[/b]\n"
	var voisins: Array = w.communautes.duplicate()
	var pos_c: Vector2 = c["pos"]
	voisins.sort_custom(func(a, b): return (a["pos"] as Vector2).distance_to(pos_c) < (b["pos"] as Vector2).distance_to(pos_c))
	var nv := 0
	for o in voisins:
		var j: int = o["id"]
		if j == id:
			continue
		nv += 1
		if nv > 7 and not c["guerres"].has(j) and not c["allies"].has(j):
			continue
		var etat := "paix"
		if c["guerres"].has(j):
			etat = "[color=#ff6050]GUERRE[/color]"
		elif c["allies"].has(j):
			etat = "[color=#60d070]alliance[/color]"
		elif w.jour < int(c["treve"].get(j, -1)):
			etat = "trêve"
		var ranc: float = c["rancunes"].get(j, 0.0)
		t += "• %s : %s, relation %+d%s\n" % [_lien_c(j), etat, roundi(w.relation(id, j)), (", rancune %d" % roundi(ranc)) if ranc >= 5 else ""]
	if not c["heros"].is_empty():
		t += "\n[b]Légendes[/b]\n"
		for h in c["heros"]:
			t += "• %s %s.\n" % [h["nom"], h["exploit"]]
	t += "\n[b]Derniers événements[/b]\n"
	var n := 0
	for i in range(w.evenements.size() - 1, -1, -1):
		var ev: Dictionary = w.evenements[i]
		if ev["imp"] >= 1 and (ev["comm"] == id or id in ev["autres"]):
			t += "%s\n" % _ligne(ev)
			n += 1
			if n >= 6:
				break
	if not detail:
		comm_info.text = t
		_vider(comm_liste)
		_pop_liste = -1
		return
	t += "\n[b]Habitants[/b] (touche un nom)"
	comm_info.text = t
	if reconstruire_liste or _pop_liste != m.size():
		_remplir_liste(m)


func _actions_comm(id: int) -> void:
	_vider(comm_actions)
	if id == w.j_comm and not w.j_dehors:
		_bouton("Travailler ici 5 jours", func():
			var r: String = Joueur.travailler(w)
			if r != "":
				vue.message(r)
			else:
				vue.message("Cinq jours de travail aux champs…")
				vue.avancer_minutes(5 * 1440)
			_maj_joueur(), comm_actions)
	else:
		_bouton_y_aller(id, comm_actions)


func _bouton_y_aller(id: int, parent: Control) -> void:
	var raison: String = Joueur.peut_voyager(w, id)
	if raison == "Tu es déjà ici." and w.j_dehors:
		raison = ""
	var b := _bouton(("Y aller à pied (environ %d jours)" % Joueur.jours_de_voyage(w, id)) if raison == "" else raison, func():
		vue.aller_vers_village(id)
		_maj_joueur(), parent)
	b.disabled = raison != ""


func _remplir_liste(m: Array) -> void:
	_vider(comm_liste)
	_pop_liste = m.size()
	var tri: Array = m.duplicate()
	tri.sort_custom(func(a, b):
		if w.p_role[a] != w.p_role[b]:
			return w.p_role[a] == World.Role.CHEF or (w.p_role[a] == World.Role.PRETRE and w.p_role[b] != World.Role.CHEF)
		return w.p_nom[a] < w.p_nom[b])
	for pid in tri:
		var role := ""
		if w.p_role[pid] != World.Role.VILLAGEOIS:
			role = " · " + (World.ROLE_NOMS_F if w.p_femme[pid] == 1 else World.ROLE_NOMS)[w.p_role[pid]]
		var b := _bouton("%s, %d ans%s · %s" % [w.nom(pid), w.age(pid), role, w.religion_de(pid)["nom"]], func():
			_afficher_pnj(pid)
			onglets.current_tab = ONGLET_PNJ, comm_liste, 54)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.clip_text = true
		b.add_theme_color_override("font_color", w.religion_de(pid)["couleur"])


# ======================================================================
# Fiche habitant et conversation
# ======================================================================

func _afficher_pnj(pid: int, nouveau := true) -> void:
	if pid != _pnj_sel:
		_conversation = []
		pnj_dialogue.text = ""
	_pnj_sel = pid
	var divin := chk_divin.button_pressed
	var vivant: bool = w.vivant(pid)
	var femme: bool = w.p_femme[pid] == 1
	var sexe := ("Fille" if femme else "Garçon") if w.age(pid) < 16 else ("Femme" if femme else "Homme")
	var role: String = (World.ROLE_NOMS_F if femme else World.ROLE_NOMS)[w.p_role[pid]]
	var e := "[font_size=30][b]%s[/b][/font_size]%s\n" % [w.nom(pid), "" if vivant else "  †"]
	e += "%s, %d ans · %s · %s · %s\n" % [sexe, w.age(pid), role, _lien_c(w.p_comm[pid]), _rel(w.p_religion[pid])]
	if vivant:
		e += "Son avis sur toi : %s" % _avis_txt(Joueur.avis(w, pid))
	pnj_entete.text = e
	if nouveau or pnj_intentions.get_child_count() == 0 or _raison_cache != Joueur.peut_parler(w, pid):
		_construire_intentions(pid)
	pnj_info.text = _fiche(pid, divin)


func _construire_intentions(pid: int) -> void:
	_vider(pnj_intentions)
	var raison: String = Joueur.peut_parler(w, pid)
	_raison_cache = raison
	if raison != "":
		var l := Label.new()
		l.text = raison
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size = Vector2(300, 0)
		l.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		pnj_intentions.add_child(l)
		if w.vivant(pid) and w.p_comm[pid] != w.j_comm and w.j_destination < 0:
			_bouton_y_aller(w.p_comm[pid], pnj_intentions)
		return
	for it in Joueur.intentions(w, pid):
		var id: String = it["id"]
		if it.get("cible", false):
			_bouton(it["texte"], func(): _choisir_cible(pid, id), pnj_intentions)
		else:
			_bouton(it["texte"], func(): _intention(pid, id), pnj_intentions)


func _intention(pid: int, id: String, cible := -1, crime := "") -> void:
	var r: Dictionary = Joueur.agir(w, pid, id, _rng, cible, crime)
	if w.j_destination >= 0:
		# Chassé du village : on part à pied vers le voisin désigné.
		var dest: int = w.j_destination
		w.j_destination = -1
		vue.aller_vers_village(dest)
	if r["joueur"] != "":
		_conversation.append("[color=#ffe066]Toi :[/color] %s" % r["joueur"])
	if r["pnj"] != "":
		_conversation.append("[color=#f0e0b0][b]%s :[/b] « %s »[/color]" % [w.nom(pid), r["pnj"]])
	if r["effet"] != "":
		_conversation.append("[color=#8fb0c0][i]%s[/i][/color]" % r["effet"])
	if _conversation.size() > 12:
		_conversation = _conversation.slice(_conversation.size() - 12)
	pnj_dialogue.text = "\n".join(_conversation) + "\n"
	_maj_joueur()
	_afficher_pnj(pid, true)
	if w.j_destination >= 0:
		_choisir_vitesse(2)


func _choisir_cible(pid: int, id: String) -> void:
	choix_titre.text = "Qui veux-tu accuser auprès de %s ?" % w.nom(pid)
	_vider(choix_liste)
	var m: Array = w.membres(w.p_comm[pid]).duplicate()
	m.sort_custom(func(a, b): return w.p_nom[a] < w.p_nom[b])
	for q in m:
		if q == pid or w.age(q) < 14:
			continue
		var role := ""
		if w.p_role[q] != World.Role.VILLAGEOIS:
			role = " (%s)" % World.ROLE_NOMS[w.p_role[q]]
		var b := _bouton("%s%s · son avis : %+d" % [w.nom(q), role, roundi(w.opinion(pid, q))], func(): _choisir_crime(pid, id, q), choix_liste, 52)
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.clip_text = true
	choix_fond.visible = true


func _choisir_crime(pid: int, id: String, cible: int) -> void:
	choix_titre.text = "De quoi accuses-tu %s ?" % w.nom(cible)
	_vider(choix_liste)
	for crime in ["complot", "vol", "heresie"]:
		_bouton(World.majuscule(World.CRIMES[crime]), func():
			choix_fond.visible = false
			_intention(pid, id, cible, crime), choix_liste, 64)


func _fiche(pid: int, divin: bool) -> String:
	var vivant: bool = w.vivant(pid)
	var femme: bool = w.p_femme[pid] == 1
	var t := "\n"
	if not vivant:
		t += "[color=#aaaaaa]Mort%s en %s.[/color]\n" % [w.e(pid), w.date_texte(w.p_mort[pid])]
	t += "[color=#aaaaaa]%s[/color]\n" % w.description_preceptes(w.p_religion[pid])
	if vivant:
		t += "Humeur %s · faim %d %% · richesse %.1f\n" % [_jauge(w.p_humeur[pid]), roundi(w.p_faim[pid] * 100), w.p_richesse[pid]]
		var act: int = w.p_action[pid]
		if act == World.Act.COMPLOTER and not divin:
			act = World.Act.DISCUTER
		t += "Aujourd'hui : %s\n" % World.ACT_NOMS[act]
	t += "Idéal politique : %s\n" % World.REGIMES[w.p_culture[pid * World.N_TRAITS + World.TRAIT_POLITIQUE]]
	t += "\n[b]Personnalité[/b]\n"
	for k in 5:
		t += "%s %d %%   " % [World.PERSO_NOMS[k], roundi(w.perso(pid, k) * 100)]
	t += "\n\n[b]Famille[/b]\n"
	if w.p_conjoint[pid] >= 0:
		t += "Conjoint%s : %s\n" % ["" if w.p_femme[w.p_conjoint[pid]] == 0 else "e", _lien_p(w.p_conjoint[pid])]
	var parents: Array = []
	for par in [w.p_parent1[pid], w.p_parent2[pid]]:
		if par >= 0:
			parents.append(_lien_p(par))
	if not parents.is_empty():
		t += "Parents : %s\n" % ", ".join(parents)
	var enf: Array = []
	for q in w.enfants(pid):
		enf.append(_lien_p(q))
	if not enf.is_empty():
		t += "Enfants : %s\n" % ", ".join(enf)
	var op: Dictionary = w.p_opinion[pid]
	var cles: Array = []
	for q in op:
		if w.vivant(q):
			cles.append(q)
	cles.sort_custom(func(a, b): return op[a] > op[b])
	if not cles.is_empty():
		t += "\n[b]Apprécie[/b] : "
		var l: Array = []
		for q in cles.slice(0, 4):
			if op[q] > 10:
				l.append("%s (%+d)" % [_lien_p(q), roundi(op[q])])
		t += ", ".join(l) if not l.is_empty() else "personne en particulier"
		t += "\n[b]Déteste[/b] : "
		l = []
		for i in range(cles.size() - 1, maxi(-1, cles.size() - 5), -1):
			var q: int = cles[i]
			if op[q] < -10:
				l.append("%s (%+d)" % [_lien_p(q), roundi(op[q])])
		t += ", ".join(l) if not l.is_empty() else "personne"
		t += "\n"
	if divin:
		var crs: Array = w.p_croyances[pid]
		if not crs.is_empty():
			t += "\n[b]Ce qu'%s croit savoir[/b]\n" % ("elle" if femme else "il")
			for cr in crs:
				var verite := "[color=#60d070](vrai)[/color]" if cr["vrai"] else "[color=#ff6050](faux, inventé par %s)[/color]" % _lien_p(cr["origine"])
				var source := ""
				if int(cr["de"]) != pid:
					source = ", d'après %s" % _lien_p(cr["de"])
				t += "• %s : %s%s %s\n" % [_lien_p(cr["sur"]), World.CRIMES[cr["k"]], source, verite]
	var sv: Array = w.p_souvenirs[pid]
	if not sv.is_empty():
		t += "\n[b]Vécu[/b]\n"
		var n := 0
		for i in range(sv.size() - 1, -1, -1):
			var s: Dictionary = sv[i]
			if s["k"] == "complot" and not divin:
				continue
			var quand: String = w.date_texte(s["jour"]) if int(s["jour"]) > 0 else "autrefois"
			t += "[color=#7fa0b0]%s[/color]  %s\n" % [quand, Dialogue.souvenir_texte(w, pid, s)]
			n += 1
			if n >= 10:
				break
	if not divin:
		t += "\n[color=#888888][i]Ses secrets et ses croyances sont cachés : interroge-le, ou active « Tout voir ».[/i][/color]"
	return t


# ======================================================================
# Carnet
# ======================================================================

func _afficher_carnet() -> void:
	var lignes: PackedStringArray = ["[b]Ton carnet[/b] — ce que tu as appris et fait\n"]
	for i in range(w.carnet.size() - 1, -1, -1):
		var n: Dictionary = w.carnet[i]
		var txt: String = n["texte"]
		if txt.begins_with("COMPLOT"):
			txt = "[color=#ff8070]%s[/color]" % txt
		lignes.append("[color=#7fa0b0]%s[/color]  %s" % [w.date_texte(n["jour"]), txt])
	carnet_txt.text = "\n".join(lignes)
